# 08 · Let the shell control the kernel

**Starting point.** One core of a Pico 2 runs a C kernel. Each pass samples the millisecond clock once, visits the beat task first and the USB console second. A due beat increments a 64-bit count once and schedules its next deadline from the observation time. The period starts at 500 ms. The console polls up to 16 bytes, handles at most one event per visit, and has a 63-byte line reader. CR, LF and CRLF end lines. A complete line goes to Rust via `int32_t minios_parse(const uint8_t *, size_t)`. You have already observed correct signed codes on USB. C owns all state.

## An end-to-end feature

Your temporary inspector prints a command code. Replace that print with a C handler that asks the kernel for a snapshot or requests a schedule change. The parser never receives a pointer to a task. If you later add a second interface, it can reuse the same services.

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

## Challenge A · Prove a change of period on the host

A successful request always sets the next deadline to the command's observation time plus the new interval, even if the requested interval is unchanged. Keep the existing count. Reject values outside 100–2000 in the kernel as well as in Rust. Rejection must leave both the old period and old deadline intact. The console has already given the beat its turn on that pass.

Use the same C scheduler and an injected clock. A useful host fixture starts at 0 and follows this sequence. The request belongs **after** any beat due on that row.

| Milliseconds | Request | Beats after row | Period | Next deadline |
|---|---|---|---|---|
| 0 | Initialize | 0 | 500 | 500 |
| 500 | None | 1 | 500 | 1000 |
| 750 | Set 200 | 1 | 200 | 950 |
| 949 | Set 99, rejected | 1 | 200 | 950 |
| 950 | None | 2 | 200 | 1150 |
| 1150 | Set 500 | 3 | 500 | 1650 |
| 3000 | None | 4 | 500 | 3500 |

If a test needs USB or a Rust archive just to exercise this table, separate the kernel services from their adapter. A test can call the service directly. Add a row of your own for a same-value request. Repeat with a nonzero starting clock and check uptime.

### Connecting the parts

One workable arrangement keeps `Kernel`, the beat state and the line reader alive in `main`. Give the console callback a small context struct containing a pointer to the kernel and its reader. The callback receives the scheduler timestamp as its second argument. It can ask for a snapshot using that time, even while the kernel is in the middle of a pass. Never start a second dispatch from inside a handler. Update only the beat entry's scheduling fields, leaving the table and callback identities stable.

## Challenge B · Make each result observable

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

## Checkpoint

- [ ] The fake-clock test passes, including the coincident deadline and change at 1150 ms.
- [ ] Flash, then `help`, `status` and `uptime` each produce the specified line. Uptime grows. An empty line is silent.
- [ ] Send `period 200`. Read `status`, wait approximately four seconds and read it again. Expect roughly 20 extra beats. Then try `period 1000` and expect about four in four seconds. Use the host trace for exact timing.
- [ ] Send `period 0`, `period +100` and `period 200 extra`. Expect `err range`, `err number` and `err args`. The previous period survives.
- [ ] Type `sta`, wait several seconds, then finish `tus` and Enter. Beats continued. A second command typed immediately afterward works.
- [ ] Power-cycle. The period returns to 500. The count restarts and may grow while USB reconnects.

**If stuck.** If status shows the right period but the beat rate is unchanged, inspect which task entry dispatch actually reads. If you receive two replies for one Enter, replay the CRLF test. If the device stops answering only on a particular argument, replay that line in the native Rust tests.

> **For a tutor** — My cooperative C scheduler calls the beat before the console. Rust gives a signed decision. C owns time, the task table and effects. Compare my observed state to the first failing row and ask me to identify when the change should take effect. Give me a hint without writing the handler.
