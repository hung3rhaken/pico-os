# 04 · Teach the console where a line ends

**Starting point.** A single-core C kernel runs a periodic beat, then a console callback on every pass. The console uses Pico SDK USB stdio, polls `getchar_timeout_us(0)` as an `int` and currently recognizes `?` instantly. The scheduler uses a shared millisecond snapshot and skips missed beats. You can run ordinary C tests on a desktop. This lesson retires the single-byte probe and replaces it with a temporary line inspector.

## A byte stream has no command boundaries

A terminal might send `help` in one burst, four independent bytes, or two chunks split in the middle. It can send carriage return (CR, 13), line feed (LF, 10) or both for Enter. Two bytes might arrive in different callbacks. A line reader must remember what happened on the previous pass.

Use `console/line.h` and `console/line.c` with no SDK imports. One persistent reader owns 63 bytes of payload, a length, and the state needed to handle rejected lines and CRLF. Use `uint8_t` for bytes and `size_t` for lengths. A length-delimited line needs no trailing zero. Keep it away from `strlen` and `printf("%s", ...)`.

```c
typedef enum { MORE, LINE, TOO_LONG, BAD_BYTE } LineEvent;
LineEvent feed(LineReader *reader, uint8_t byte);
```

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

```sh
mkdir -p build-host
cc -std=c11 -Wall -Wextra -Werror -Iconsole console/line.c tests/test_line.c -o build-host/test_line
./build-host/test_line
```

### Put a budget on input

Add `console/line.c` to `minios`. Each visit to the console may read at most 16 bytes. Stop early at timeout. Pass valid bytes to the reader. On `LINE`, temporarily print the length and current beat count, even for an empty line. Print `err long` or `err byte` on the respective error. Stop after one completed event per visit. A 63-byte line now necessarily spans several visits. This budget limits input work. It cannot guarantee a maximum USB write time.

## Checkpoint

- [ ] Every host row passes, even with one byte per simulated visit. Try compiling again with `-fsanitize=address,undefined -g` if your host compiler supports it.
- [ ] On the Pico, send `he`, wait five seconds, then `lp` and Enter. Get one length of 4. Compare the beat count to a snapshot taken before the pause.
- [ ] Enter a line of 64 printable characters and then a short one. Exactly one error precedes the valid result.
- [ ] `?` alone no longer triggers output. A completed line is the new unit of input.

**If stuck.** An extra empty line after CRLF usually means the CR flag was cleared too early. If errors leak a suffix into the next command, check what ends discard mode. With no visible typing, enable terminal local echo or use a monitor that displays sent text.

> **For a tutor** — I am writing a bounded C state machine that owns a 63-byte length-delimited line, preserves CRLF state across calls, and discards malformed lines until Enter. Ask for the shortest byte sequence that breaks it. Help me trace state rather than supplying the switch statement.
