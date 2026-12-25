# 02 · Make progress while nobody is typing

**Starting point.** Your single-core Pico 2 or 2 W runs C firmware called `minios`. The Pico SDK initializes the hardware. Your `main` calls `stdio_init_all()` once. USB stdio is on, UART stdio is off, and you can rebuild, flash a UF2 and reconnect to the serial terminal. So far you print a version every second using `sleep_ms`. Edit the same `minios.c` as in 01. Keep the one-time initialization and replace the old loop, including its delay.

## From a parked CPU to a useful loop

In A3 the backward branch deliberately did nothing. In 01 the loop spent most of its time asleep. Now each pass asks two independent questions: is work due, and is a byte available? The foreground is the code running normally between interrupts. It must return to both questions even when the answer to one is no.

## Two meanings of waiting

A server framework usually arranges for another request to run while one waits. Here the foreground control flow is yours. If it gets stuck in a blocking read, no other foreground code gets a turn. USB hardware and SDK interrupts may still be active. A working serial connection alone tells you very little about your application's progress.

### Time passes even when code does not run

A **clock reading** is a point on a timeline, a **period** is a duration, and a **deadline** is a point at which work becomes due. You can add a duration to a point, or subtract two readings from the same clock to get elapsed time. You cannot measure elapsed time by counting loop iterations unless each pass has a known duration. USB alone makes that assumption poor.

Suppose a display refresh has a period of 100 ms. Its deadline was 200 ms, but the next reading is 465 ms. Three scheduled times (200, 300, 400) have passed. There are several defensible policies:

| Policy | Work at 465 | Next deadline | Cost |
|---|---|---|---|
| Replay each missed refresh | Three refreshes | 500 | Delays other work, may repeat obsolete output |
| Skip, keep the old phase | One refresh | 500 | Next gap is only 35 ms |
| Restart the interval now | One refresh | 565 | Original rhythm shifts by 65 ms relative to the 500 slot |

This course uses the last row for beats. A display might prefer the middle row. A simulation with one state update per time step might need the first. **Due** is a condition that remains true until serviced, not an instant the loop must happen to sample. Test a deadline of 200 with readings 199 and 201: a test for exact equality alone would miss it entirely.

### Represent “nothing available”

One byte has 256 possible values. To distinguish every possible byte and “no input” you need at least 257 outcomes. A wider signed result is one C convention. For example, converting −1 to an unsigned eight-bit type gives 255 (reduction modulo 256), indistinguishable from a genuine `0xff`. A received zero is also real data. A truthiness check on the raw result would reject that byte and accept a negative timeout.

In the next sketch merge headers at the top of `minios.c`. The declarations show two operations inside a pass, not a replacement for the whole loop. `<stdint.h>` supplies fixed-width integer types, `<inttypes.h>` supplies their print formats.

Use two short operations in each pass through a forever loop. Check the clock and service a due beat. Then poll the console for one byte. When there is no byte, go around again.

```c
#include <stdint.h>
#include <inttypes.h>
#include <stdio.h>
#include "pico/stdlib.h"

/* Inside a function */
uint64_t now_ms = time_us_64() / 1000u;
int ch = getchar_timeout_us(0);
```

`time_us_64()` measures elapsed hardware time in microseconds. Integer division discards fractional milliseconds. A 64-bit time keeps this exercise clear of practical rollover. In contrast, the 32-bit microsecond timer would wrap in about 72 minutes.

The read returns a byte value from 0 to 255 or a negative timeout. Storing that directly in a `uint8_t` would turn a timeout into an apparently valid byte. Test the `int` before converting. The zero timeout means the foreground won't wait for a keystroke. USB **output** can still stall, so keep messages short and infrequent.

**Check the units by hand.** `599999 / 1000` in integer arithmetic is 599, with a discarded remainder of 999. One microsecond later it is 600. The `u` in `1000u` marks an unsigned literal; it doesn't set the units or reduce the 64-bit operand to 32 bits. A 32-bit unsigned microsecond counter has 2³² possible readings: divide by a million and then by 60 to get about 71.58 minutes per cycle. Near that boundary a small new timestamp could actually be later than a large old one. We deliberately avoid that comparison problem here.

Keep a clock sample for **one** pass, but keep the deadline and counter **between** passes. If you rebuilt the deadline as “now plus one interval” on every visit before checking it, each observation would move the goal further away.

### Read a decision in C

Imagine a host utility that counts occurrences of the letter x. Inside a loop, `if (ch == 'x') { hits += 1; }` asks whether the integer value equals the character code, then changes a stored counter only on a match. Single quotes name one character; double quotes denote a string. `==` compares, while `=` assigns. `&&` means both tests must pass and skips the right side if the left fails. In `if (ch >= 0 && ch <= 255)` we compare the original signed value. A cast such as `(uint8_t)ch` converts a value, it doesn't check that it fits. A later `else` would run on failure; two separate `if` statements can both run on one pass. Decide which relationship your two sources of work have.

## Challenge · A heartbeat and a probe

Remove the recurring log. Use an unsigned 64-bit beat counter initially zero. Set a first deadline 500 ms after initialization. At or after that deadline increment once and schedule the next beat 500 ms from the observed time. Never replay a backlog of missed beats. This policy allows drift and keeps the work per pass small.

When you see the single byte `?`, send one snapshot. Ignore every other byte, including Enter. A useful fragment for printing a fixed-width integer is

```c
printf("beats=%" PRIu64 "\n", beats);
```

Add the observed milliseconds to the same line. `PRIu64` expands to a compatible format string. The C compiler joins adjacent string literals. You will need storage that outlives one pass through the loop. Sketch where each variable is created and when it is reset.

## Predict before flashing

Imagine initialization at 100 ms. Treat these rows as the only times the loop runs. Mark the count yourself before reading the check column. After the paper trace, save, rebuild, flash the new UF2 and reconnect as in 01. Run the checkpoint probes in the serial monitor.

| Observed ms | Expected total beats | Reason |
|---|---|---|
| 100 | 0 | Just initialized |
| 599 | 0 | Early |
| 600 | 1 | Equality counts |
| 600 | 1 | Same observation twice |
| 3100 | 2 | One late execution |
| 3599 | 2 | Still early for the new deadline |
| 3600 | 3 | Due again |

## Can two snapshots prove progress?

Imagine a bad loop that waits for a key, then replays all missed beats. After five seconds it might also report ten more beats. What observation would distinguish it from a loop doing work throughout?

**Check your reasoning.** The endpoint count alone is ambiguous. With our no-replay rule a single late visit can account for only one increment. For stronger evidence, temporarily save several **actual clock readings at increment time** in a bounded array, and report them after the pause. Spaced readings differ from a cluster at the end. Saving scheduled deadlines instead would hide the very delay you're testing. This distinction matters for any polling loop, even a desktop event processor.

## Checkpoint

- [ ] A single `?` gets a response without pressing Enter. If it takes Enter, check whether your terminal sends entire lines.
- [ ] Two probes about five seconds apart differ by about ten beats. Compare your recorded millisecond timestamps to account for typing delays.
- [ ] A rapid string of five question marks produces five responses. Neither a newline nor silence causes extra responses.
- [ ] No `sleep_ms` or blocking input remains in the loop. You can explain why a one-second sleep would spoil responsiveness.
- [ ] Explain the 3100 ms row and which timing accuracy you traded away.

**If stuck.** If the count is always zero, check whether you recreate the deadline on every pass. A rapidly growing count suggests the next deadline never moves. Print a single pair of timestamps on request instead of logging every iteration.

**Reference.** See [SDK standard I/O](https://www.raspberrypi.com/documentation/pico-sdk/runtime.html) under `stdio_getchar_timeout_us` and the [timer API](https://www.raspberrypi.com/documentation/pico-sdk/hardware.html) under `time_us_64`.

> **For a tutor** — I am polling a Pico SDK timer and one USB byte per loop in C. I want a 500 ms beat with missed periods skipped. Ask me to trace two consecutive observations around my first wrong result before showing any syntax.
