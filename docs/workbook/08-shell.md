# 08 · Let the shell control the kernel

**Starting point.** One core of a Pico 2 runs a C kernel. Each pass samples the millisecond clock once, visits the beat task first and the USB console second. A due beat increments a 64-bit count once and schedules its next deadline from the observation time. The period starts at 500 ms. The console polls up to 16 bytes, handles at most one event per visit, and has a 63-byte line reader. CR, LF and CRLF end lines. A complete line goes to Rust via `int32_t minios_parse(const uint8_t *, size_t)`. You have already observed correct signed codes on USB. C owns all state.

## An end-to-end feature

Your temporary inspector prints a command code. Replace that print with a C handler that asks the kernel for a snapshot or requests a schedule change. The parser never receives a pointer to a task. If you later add a second interface, it can reuse the same services.

### Separate a request from an effect

Suppose `period 300` produces the integer 300 and the console prints `ok`. Has the timer changed? There may be no hardware timer to reprogram at all. The periodic behavior comes from comparing a clock reading with a deadline in a particular struct. Changing a string, a temporary variable or even a **copy** of that struct can produce a convincing reply without changing future work.

Trace one pass as nested calls. The dispatcher calls the console, which calls the Rust wrapper, which returns a number. The console then calls a C service on the live kernel and formats a reply. Returning walks back to the dispatcher. No new task starts just because a command arrived. The time argument still names the beginning of that pass, even if a USB operation took time.

There are two useful kinds of service. A **query** returns a value representing what was true at one instant. A **command** requests a change and reports whether it was accepted. For a query, copying fields is desirable: the result shouldn't change under the formatter. For a command, updating a copy is precisely the bug.

### Derive a small C interface

If a service returned a pointer to a local snapshot, the object would be gone on return. C lets a function return a struct **by value**. The caller gets its own fields even if the compiler implements that with hidden storage. `const Kernel *` prevents direct edits through that view, but is not a lock or a deep freeze of objects reached through pointer members. The consistency here comes from our single foreground writer and a single timestamp. For a change use a writable pointer and a Boolean result. Include the kernel type declaration before using the name in a prototype.

Try giving the kernel a tiny public surface. These names are suggestions.

```c
typedef struct {
    uint64_t beats;
    uint64_t uptime_ms;
    uint32_t period_ms;
} Snapshot;

Snapshot kernel_snapshot(const Kernel *k, uint64_t now_ms);
bool kernel_set_period(Kernel *k, uint32_t ms, uint64_t now_ms);
```

Define `Kernel` in your own project. Use `<stdbool.h>` in C11. `const Kernel *` expresses read-only access through that pointer. Returning a small snapshot by value lets formatting code use a consistent view. Define uptime as milliseconds since kernel initialization, saving the initial clock reading once. Store the beat period and deadline on its actual task entry.

## What should happen to an old deadline?

Work an unrelated example. A logger has period 400, next deadline 1200 and count 2. At time 1100 a client asks for a period of 250. Consider three designs:

| Design | Next deadline | Observable effect |
|---|---|---|
| Keep the pending deadline | 1200 | One more event on the old plan |
| Restart the interval at the request | 1350 | A full new interval before the next event |
| Recompute from the last run at 800 | 1050 | Already late on the next visit |

None follows from the integer 250. The service must specify a policy. Choose the middle row for this shell. Its invariant is that after any **successful** request, the remaining time at that observation is one whole new interval. On failure, both schedule fields and the count must match their values immediately before the request. That makes validation in the kernel useful even with a correct Rust parser: the next caller might be a button or a native test.

**Predict.** At exactly 1200, if no earlier change occurred, an event and a request coincide. Compare handling the request first with running the logger first.

**Check your reasoning.** A request first could replace the due deadline before anyone saw it. With our task order the logger gets its turn and increments the count, then the service can replace the freshly computed deadline. Rejecting a request must not undo the legitimate increment either.

## Challenge A · Prove a change of period on the host

A successful request always sets the next deadline to the command's observation time plus the new interval, even if the requested interval is unchanged. Keep the existing count. Reject values outside 100–2000 in the kernel as well as in Rust. Rejection must leave both the old period and old deadline intact. The console has already given the beat its turn on that pass.

From `minios/`, create `kernel/kernel.h` for your service declarations, `kernel/kernel.c` for their definitions and `tests/test_kernel.c` for a desktop `main` with assertions. If these services already have a home, reuse it and adjust the command below. Use the same C scheduler and an injected clock. A useful host fixture starts at 0 and follows this sequence. The request belongs **after** any beat due on that row.

| Milliseconds | Request | Beats after row | Period | Next deadline |
|---|---|---|---|---|
| 0 | Initialize | 0 | 500 | 500 |
| 500 | None | 1 | 500 | 1000 |
| 750 | Set 200 | 1 | 200 | 950 |
| 949 | Set 99, rejected | 1 | 200 | 950 |
| 950 | None | 2 | 200 | 1150 |
| 1150 | Set 500 | 3 | 500 | 1650 |
| 3000 | None | 4 | 500 | 3500 |

If a test needs USB or a Rust archive just to exercise this table, separate the kernel services from their adapter. A test can call the service directly. Add a row of your own for a same-value request. Repeat with a nonzero starting clock and check uptime. Save the files and run this host test from `minios/`:

**Build the kernel services test on your computer.** `mkdir -p` ensures the output directory exists. `cc` compiles and links the listed C sources. `-Ikernel` adds `kernel/` to the header search path. `-o` names the test executable.

```sh
mkdir -p build-host
cc -std=c11 -Wall -Wextra -Werror -Ikernel kernel/scheduler.c kernel/kernel.c tests/test_kernel.c -o build-host/test_kernel
```

Use the same C11 and warning settings as in 03.

**Run only after the build succeeds.** `./` starts the local test program. A passing assertion-only test can be silent. Run `echo $?` immediately afterward to check for exit status `0`.

```sh
./build-host/test_kernel
```

### Connecting the parts

One workable arrangement keeps `Kernel`, the beat state and the line reader alive in `main`. Give the console callback a small context struct containing a pointer to the kernel and its reader. The callback receives the scheduler timestamp as its second argument. It can ask for a snapshot using that time, even while the kernel is in the middle of a pass. Never start a second dispatch from inside a handler. Update only the beat entry's scheduling fields, leaving the table and callback identities stable.

### Keep protocol values signed until you know their role

On this target, converting −1 to `uint32_t` produces 4294967295. Even a comparison with an unsigned constant can silently convert a signed operand first. Classify the signed decision against signed codes and bounds; only a validated interval belongs in an unsigned period field. For a snapshot, pair `PRIu32` with the 32-bit period and `PRIu64` with 64-bit counts or elapsed milliseconds. The service should never need to know those format strings.

For an uptime test, initialize at 8000 and sample at 8250. A display of 8250 would be reporting the underlying clock, not the age of this kernel. Subtracting timestamps only has meaning when both readings come from the same clock in the same units.

## Challenge B · Make each result observable

For the layout above, add `target_sources(minios PRIVATE kernel/kernel.c)` to `CMakeLists.txt` after `add_executable`. Include `"kernel/kernel.h"` from `minios.c`. Replace 07’s code print in the console callback, then rebuild, flash and reconnect as in 01. Send the test lines in the serial monitor.

Keep the serial protocol simple. There is no boot banner, periodic print, device echo or prompt. Enable local echo for interactive use if desired. Send one newline-terminated response per nonempty line, with no debug prefixes. CRLF and LF output are equivalent for these checks.

| Result | Response or action |
|---|---|
| 0, Empty | No response |
| 1, Help | `help status uptime period <100..2000>` |
| 2, Status | `period=500 beats=12` with current decimal numbers |
| 3, Uptime | `uptime_ms=6381` with the current elapsed value |
| 100 through 2000 | Apply through the kernel service, then `ok` on success |
| −1, −2, −3, −4, −5 | `err unknown`, `err args`, `err number`, `err range`, `err byte` respectively |
| −6, reserved codes or unexpected service failure | `err internal`, leave schedule unchanged on failure |
| C reader overflow or invalid byte | `err long` or `err byte`, bypass Rust |

For C formatting, use the macros from `<inttypes.h>`. Compare a signed result with both bounds before converting it to unsigned. With a long chain of branches, make a checklist of every code including the fallback. Keep printing out of the scheduler.

## Transfer · Add a second control surface on paper

Imagine a button whose only action is to restore the default interval. Sketch which calls you would reuse, then design a test where the shell can detect whether the button touched the right schedule.

**Check your reasoning.** The button needs neither text parsing nor a fabricated command line. It needs the same kernel service, the same time convention and an ordering rule if two requests arrive on one pass. Start at a nondefault period, inject the button request, then check the next actual dispatch as well as a status snapshot. A status-only test could pass if both the button and the formatter referred to the same unused copy.

## Checkpoint

- [ ] The fake-clock test passes, including the coincident deadline and change at 1150 ms.
- [ ] Flash, then `help`, `status` and `uptime` each produce the specified line. Uptime grows. An empty line is silent.
- [ ] Send `period 200`. Read `status`, wait approximately four seconds and read it again. Expect roughly 20 extra beats. Then try `period 1000` and expect about four in four seconds. Use the host trace for exact timing.
- [ ] Send `period 0`, `period +100` and `period 200 extra`. Expect `err range`, `err number` and `err args`. The previous period survives.
- [ ] Type `sta`, wait several seconds, then finish `tus` and Enter. Beats continued. A second command typed immediately afterward works.
- [ ] Power-cycle. The period returns to 500. The count restarts and may grow while USB reconnects.

**If stuck.** If status shows the right period but the beat rate is unchanged, inspect which task entry dispatch actually reads. If you receive two replies for one Enter, replay the CRLF test. If the device stops answering only on a particular argument, replay that line in the native Rust tests.

> **For a tutor** — My cooperative C scheduler calls the beat before the console. Rust gives a signed decision. C owns time, the task table and effects. Compare my observed state to the first failing row and ask me to identify when the change should take effect. Give me a hint without writing the handler.
