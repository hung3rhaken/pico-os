# 02 · Make progress while nobody is typing

**Starting point.** Your single-core Pico 2 or 2 W runs C firmware called `minios`. The Pico SDK initializes the hardware. Your `main` calls `stdio_init_all()` once. USB stdio is on, UART stdio is off, and you can rebuild, flash a UF2 and reconnect to the serial terminal. So far you print a version every second using `sleep_ms`. Replace that loop in this lesson.

## From a parked CPU to a useful loop

In A3 the backward branch deliberately did nothing. In 01 the loop spent most of its time asleep. Now each pass asks two independent questions: is work due, and is a byte available? The foreground is the code running normally between interrupts. It must return to both questions even when the answer to one is no.

## Two meanings of waiting

A server framework usually arranges for another request to run while one waits. Here the foreground control flow is yours. If it gets stuck in a blocking read, no other foreground code gets a turn. USB hardware and SDK interrupts may still be active. A working serial connection alone tells you very little about your application's progress.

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

## Challenge · A heartbeat and a probe

Remove the recurring log. Use an unsigned 64-bit beat counter initially zero. Set a first deadline 500 ms after initialization. At or after that deadline increment once and schedule the next beat 500 ms from the observed time. Never replay a backlog of missed beats. This policy allows drift and keeps the work per pass small.

When you see the single byte `?`, send one snapshot. Ignore every other byte, including Enter. A useful fragment for printing a fixed-width integer is

```c
printf("beats=%" PRIu64 "\n", beats);
```

Add the observed milliseconds to the same line. `PRIu64` expands to a compatible format string. The C compiler joins adjacent string literals. You will need storage that outlives one pass through the loop. Sketch where each variable is created and when it is reset.

## Predict before flashing

Imagine initialization at 100 ms. Treat these rows as the only times the loop runs. Mark the count yourself before reading the check column.

| Observed ms | Expected total beats | Reason |
|---|---|---|
| 100 | 0 | Just initialized |
| 599 | 0 | Early |
| 600 | 1 | Equality counts |
| 600 | 1 | Same observation twice |
| 3100 | 2 | One late execution |
| 3599 | 2 | Still early for the new deadline |
| 3600 | 3 | Due again |

## Checkpoint

- [ ] A single `?` gets a response without pressing Enter. If it takes Enter, check whether your terminal sends entire lines.
- [ ] Two probes about five seconds apart differ by about ten beats. Compare your recorded millisecond timestamps to account for typing delays.
- [ ] A rapid string of five question marks produces five responses. Neither a newline nor silence causes extra responses.
- [ ] No `sleep_ms` or blocking input remains in the loop. You can explain why a one-second sleep would spoil responsiveness.
- [ ] Explain the 3100 ms row and which timing accuracy you traded away.

**If stuck.** If the count is always zero, check whether you recreate the deadline on every pass. A rapidly growing count suggests the next deadline never moves. Print a single pair of timestamps on request instead of logging every iteration.

**Reference.** See [SDK standard I/O](https://www.raspberrypi.com/documentation/pico-sdk/runtime.html) under `stdio_getchar_timeout_us` and the [timer API](https://www.raspberrypi.com/documentation/pico-sdk/hardware.html) under `time_us_64`.

> **For a tutor** — I am polling a Pico SDK timer and one USB byte per loop in C. I want a 500 ms beat with missed periods skipped. Ask me to trace two consecutive observations around my first wrong result before showing any syntax.
