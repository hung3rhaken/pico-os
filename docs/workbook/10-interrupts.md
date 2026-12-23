# 10 · Optional lab — What can interrupt your kernel?

**Starting point.** A verified single-core Pico 2 Arm build uses the Pico C SDK. In the foreground, a cooperative C dispatcher runs a periodic beat and then polls USB. Rust parses complete lines. `status` returns `period=N beats=B`. The 500 ms beat increments once per due pass and skips missed periods. Your versioned firmware is recoverable via BOOTSEL. Work on a separate branch with a known-good UF2 handy.

## The question

If the foreground stops returning to the scheduler for two seconds, what can still run? Build an independent counter incremented by a timer interrupt. Compare it with your cooperative beat. This is a measurement experiment. Your original scheduler stays cooperative.

## Set up the experiment

Use the SDK default alarm pool on core 0. Request a repeating timer with a positive 250 ms delay. A positive delay is measured from the end of one callback to the start of the next. The SDK manages the alarm hardware. The callback normally executes in interrupt context. With the timer set, it can interrupt foreground code even though you never call it from the dispatcher.

```c
#include "pico/time.h"

static repeating_timer_t timer;
static bool on_tick(repeating_timer_t *timer_handle);
```

Read [the SDK repeating timer API](https://www.raspberrypi.com/documentation/pico-sdk/high_level.html) for `add_repeating_timer_ms`. Register once, keep the timer object alive and check the returned success flag. A callback returning true requests another tick. Keep the callback short. It should increment a counter and return. No printing, memory allocation, shell calls or waiting inside it.

## Challenge · A consistent snapshot

Choose a single 32-bit unsigned tick counter with static lifetime. There is only one writer, the timer callback. On this single-core SDK exercise, use a `volatile` counter for visibility to the foreground and make a short protected copy in the foreground with `save_and_disable_interrupts()` and `restore_interrupts(saved)` from `hardware/sync.h`. Save and restore the previous state. Keep printing and all delays outside that region. The [hardware API](https://www.raspberrypi.com/documentation/pico-sdk/hardware.html) documents these primitives.

`volatile` alone does not provide synchronization. Disabling interrupts on one core does not exclude a second core. Restrict this experiment to one core. If you expand it, revisit the synchronization design first.

On your lab branch only, add the tick snapshot to `status` and label it `irq_ticks`. Rust still recognizes the same commands. Re-run the previous protocol tests after reverting the extra field or adjust the lab's expected output explicitly.

### Controlled stall

In a temporary diagnostic path, take a snapshot, use `busy_wait_ms(2000)` once in **foreground** with interrupts enabled, and take a second snapshot before dispatch runs again. Keep the snapshots in memory until after the second sample. The user-facing response will be delayed. No scheduler task can take a turn inside that wait. Avoid a stall that repeats every pass.

| Observation | Expected change |
|---|---|
| Two snapshots bracketing the foreground wait | Beat count unchanged, timer count up about eight |
| First dispatch after returning | One late beat if it was due, no catch-up burst |
| A later ordinary four-second interval at default settings | About eight beats and sixteen timer callbacks |

## Checkpoint

- [ ] Registration succeeded. Both counters normally advance. Record their deltas across the deliberate stall.
- [ ] An interrupt can occur during the stall. No application callback gets an unscheduled turn.
- [ ] The brief protected region contains only the shared-state copy. The timer storage outlives the registering function.
- [ ] Remove the stall and restore the original serial protocol. Repeat the normal `status` test.
- [ ] Explain which additional state would have to be saved to suspend a running task midway and resume another one. That is a future context-switching lab.

**If stuck.** If the timer fires just once, check the callback return value. If neither counter advances during the controlled stall, verify the interrupt state and timer registration. If the count is off by one, consider the phase of the first observation.

## Choose a follow-up

- **Timing.** Measure maximum delay between console visits and compare an idle terminal with a paste of many lines. Report the worst observation and the test conditions.
- **Memory.** Build a RAM-only file store with four fixed entries. Demonstrate that adding a fifth fails without modifying the first four, then delete one and reuse it. Keep flash writes for a later design.
- **Scheduling.** Add a third cooperative task with a different period. Prove with a fake clock that each due task runs once, even when their deadlines coincide.

> **For a tutor** — I am measuring an SDK repeating timer callback against a foreground cooperative scheduler on one core. Help me reason about interrupt context, shared object lifetime and the expected counter differences. Do not write a context switch or timer driver for me.
