# 04 · Teach the console where a line ends

**Starting point.** A single-core C kernel runs a periodic beat, then a console callback on every pass. The console uses Pico SDK USB stdio, polls `getchar_timeout_us(0)` as an `int` and currently recognizes `?` instantly. The scheduler uses a shared millisecond snapshot and skips missed beats. You can run ordinary C tests on a desktop. This lesson retires the single-byte probe and replaces it with a temporary line inspector.

## A byte stream has no command boundaries

A terminal might send `help` in one burst, four independent bytes, or two chunks split in the middle. It can send carriage return (CR, 13), line feed (LF, 10) or both for Enter. Two bytes might arrive in different callbacks. A line reader must remember what happened on the previous pass.

### Separate storage from meaning

Consider a three-slot scratchpad. It held `cat`. The user deletes the last letter. The bytes may still read `63 61 74` in hex. The **capacity** is three, all three bytes have been written, but the **length** is now two. Only `63 61` belongs to the line. A new character goes at index two. No shifting or clearing is needed for deleting at the end.

| After input | Storage (a dot means never written) | Length | Next free index, if any |
|---|---|---|---|
| Start | `. . .` | 0 | 0 |
| `c` then `a` | `c a .` | 2 | 2 |
| `t` | `c a t` | 3 | None |
| Delete | `c a t` | 2 | 2 |
| `r` | `c a r` | 3 | None |

A **C string** ends with a zero byte, which needs its own slot. A length-delimited view stops after the count instead. Asking a string function to discover the end of `car` in this array could read outside the object. That is undefined behavior in C, even if a nearby byte happens to be zero. A valid length for a full buffer is **not** a valid index for another store.

### Discover the state you need

A state machine maps **previous state + one event** to **new state + any output**. To find missing state, try to construct two histories with the same visible buffer that require different responses to the next byte.

- An empty reader and a reader that just delivered a line on CR both have zero active bytes. Feed LF. One should report an empty line; the other should stay quiet. A length alone cannot distinguish them.
- A full valid line and a line that has already overflowed might contain exactly the same prefix. Feed Enter. Executing the prefix in both cases would allow an overlong command to have an unintended effect.
- A pause after CR and a pause in the middle of a word have something in common: no new byte. A timeout is not a transition in this protocol. The next actual byte must see the same history.

This is why line recognition belongs outside the scheduler. Scheduling determines **when** you get a byte. Its meaning must not depend on how many other tasks ran between bytes.

## Design the reader interface

From `minios/`, run `mkdir -p console tests`. Create `console/line.h` for the reader type and declarations below, `console/line.c` for the implementation and `tests/test_line.c` for a desktop `main` with assertions. Include `<stdint.h>` and `<stddef.h>` in the header and `"line.h"` in both C files. Keep SDK imports out of all three. One persistent reader owns 63 bytes of payload, a length, and the state needed to handle rejected lines and CRLF. Use `uint8_t` for bytes and `size_t` for lengths. A length-delimited line needs no trailing zero. Keep it away from `strlen` and `printf("%s", ...)`.

```c
typedef enum { MORE, LINE, TOO_LONG, BAD_BYTE } LineEvent;
LineEvent feed(LineReader *reader, uint8_t byte);
```

`enum` gives names to alternatives. `MORE` is a perfectly normal outcome: no completed event yet. The return value describes **what happened**; the reader object stores **what survives**. Define its type before the declaration that uses it and guard the header as in 03. Choose an explicit initial state, including length and any remembered history; `LineReader reader = {0};` is appropriate only if all-zero fields mean ready for your design. A field declared `uint8_t bytes[63];` inside a struct owns the storage; a field declared `uint8_t *bytes;` would require someone else to provide it.

Define `LineReader` yourself. A `LINE` event exposes the completed bytes and length until the caller consumes them, before the next feed. Decide whether to use separate completed and active lengths, or a `consume` operation after the caller reads the line. In either design remember a preceding CR across consumption. The caller must handle events immediately.

## Challenge · A reader with a small memory budget

Implement these rules. Write down what each input does when the reader is empty, collecting, or discarding.

- CR or LF finishes the current line. An LF immediately following CR is swallowed, even across callback boundaries. Two consecutive CRs are two line endings.
- Accept printable ASCII bytes 32 through 126, including space. Backspace (8) and Delete (127) remove one buffered byte if there is one. They do nothing on an empty line.
- The 64th buffered printable byte invalidates the entire line. A forbidden byte such as NUL also invalidates it. Remember the first error. Discard through the terminator, then report exactly one error. Backspace cannot rescue a rejected line.
- A valid empty line produces a `LINE` of length zero. The final shell will ignore it. A timeout is no input at all.

Before storing, ask whether the intended index is less than the capacity. An unsigned length decremented at zero wraps to a large value. A guard must precede that operation too.

### Test the stream on the host

Start each row with a fresh reader. Escapes denote actual byte values. `A×63` means 63 ASCII A bytes. Do not send the multiplication sign. Split the pairs at `|` across separate calls to your driver without resetting the reader. The separator is not an input byte.

| Input bytes | Events, excluding MORE |
|---|---|
| `he\|lp\r\|\n` | LINE with `help` once |
| `\r\r\n` | Two empty lines |
| `\x08ab\x7fc\n` | LINE with `ac` |
| `A×63` then `\n` | LINE of length 63 |
| `A×64` then `\x08help\r\nok\n` | TOO_LONG, then LINE with `ok` |
| `a\x00b\nhelp\n` | BAD_BYTE, then LINE with `help` |
| `unfinished` | No complete event |

In C, `\x` consumes subsequent hex digits. Use an explicit array such as `{ 'a', 0, 'b', '\n' }` for embedded NUL. For a string literal stored in an array, `sizeof array - 1` excludes the implicit final zero. It still counts an embedded zero. Passing an array to a function usually loses the size information, so pass the length too.

### Test the boundary, not the leftovers

In your test driver a loop such as `for (size_t i = 0; i < n; ++i)` visits indices zero up to but excluding `n`. At each event check the returned kind, then the length, then just those bytes **before** feeding more. For nonempty expected bytes, `memcmp(actual, expected, n) == 0` from `<string.h>` compares exactly `n` bytes for equality; first establish that both arrays really hold that many. Comparing pointers would ask whether they have the same address.

Replay a row with every possible split point. If one split fails, write just four columns: byte, state before, state after, event. The smallest useful failure may be two bytes separated by a return to the scheduler. If you add `-fsanitize=address,undefined -g` to the compile-and-link line, the compiler instruments accesses and selected operations and records source locations. Run the new executable; a diagnostic can locate a bad access. A quiet run says nothing about untested paths or a logically wrong but in-bounds length.

**Build the line reader test on your computer.** `mkdir -p` ensures the output directory exists. `cc` compiles and links the listed C sources. `-Iconsole` adds `console/` to the header search path. `-o` names the test executable.

```sh
mkdir -p build-host
cc -std=c11 -Wall -Wextra -Werror -Iconsole console/line.c tests/test_line.c -o build-host/test_line
```

Use the same C11 and warning settings as in 03.

**Run only after the build succeeds.** `./` starts the local test program. A passing assertion-only test can be silent. Run `echo $?` immediately afterward to check for exit status `0`.

```sh
./build-host/test_line
```

### Put a budget on input

After the host tests pass, add `target_sources(minios PRIVATE console/line.c)` after `add_executable` in `CMakeLists.txt`. Include `"console/line.h"` from `minios.c` and replace the console callback’s `?` handling. Leave the test out of the firmware. Each visit to the console may read at most 16 bytes. Stop early at timeout. Pass valid bytes to the reader. On `LINE`, temporarily print the length and current beat count, even for an empty line. Print `err long` or `err byte` on the respective error. Stop after one completed event per visit. A 63-byte line now necessarily spans several visits. This budget limits input work. It cannot guarantee a maximum USB write time. Rebuild, flash and reconnect as in 01. Press Enter on an empty line to get a baseline count before the split-input check.

## Transfer · How much input is fair?

At a budget of 16 reads per visit, how many visits are needed for 63 payload bytes followed by a single LF if every byte is ready? What if the payload budget doubles but Enter is already the first byte?

**Check your reasoning.** Four full visits carry 64 bytes. With an immediate terminator, the one-event rule ends the visit after one byte regardless of the budget. A budget limits work **per turn**, not how many bytes the transport can queue or how long a slow write can take. The same trade-off appears when draining a network socket. A reader that waits until the source is empty can starve its neighbors even though each individual read is nonblocking.

## Checkpoint

- [ ] Every host row passes, even with one byte per simulated visit. Try compiling again with `-fsanitize=address,undefined -g` if your host compiler supports it.
- [ ] On the Pico, send `he`, wait five seconds, then `lp` and Enter. Get one length of 4. Compare the beat count to a snapshot taken before the pause.
- [ ] Enter a line of 64 printable characters and then a short one. Exactly one error precedes the valid result.
- [ ] `?` alone no longer triggers output. A completed line is the new unit of input.

**If stuck.** An extra empty line after CRLF usually means the CR flag was cleared too early. If errors leak a suffix into the next command, check what ends discard mode. With no visible typing, enable terminal local echo or use a monitor that displays sent text.

> **For a tutor** — I am writing a bounded C state machine that owns a 63-byte length-delimited line, preserves CRLF state across calls, and discards malformed lines until Enter. Ask for the shortest byte sequence that breaks it. Help me trace state rather than supplying the switch statement.
