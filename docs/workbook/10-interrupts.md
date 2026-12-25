# 10 · Optional lab — What can interrupt your kernel?

**Starting point.** A verified single-core Pico 2 Arm build uses the Pico C SDK. In the foreground, a cooperative C dispatcher runs a periodic beat and then polls USB. Rust parses complete lines. `status` returns `period=N beats=B`. The 500 ms beat increments once per due pass and skips missed periods. Your versioned firmware is recoverable via BOOTSEL. Before rebuilding, copy the verified UF2 outside the build directory. From a clean checkout run `git switch -c timer-lab`, then work from `minios/`.

## The question

If the foreground stops returning to the scheduler for two seconds, what can still run? Build an independent counter incremented by a timer interrupt. Compare it with your cooperative beat. This is a measurement experiment. Your original scheduler stays cooperative.

## Two ways to reach a function

In 03 the dispatcher decided to call a function. A slow task delayed **every later foreground call**. A timer interrupt takes a different route. The timer peripheral can request attention while the current code is still running. The interrupt controller records a pending request and, when priority and masking permit it, the core takes an **exception**: a transfer of control with a return route to the interrupted work. An interrupt request is often abbreviated IRQ.

```text
foreground    task ─── busy wait ───┐            ┌── wait resumes ─── return
                                     │            │
interrupt                            └─ handler ──┘
                                           └─ SDK calls your tick function
```

The rows show who has control, not parallel execution. A timer can keep measuring time while the processor is busy. An interrupt can delay the foreground even if the foreground never agreed to yield. Conversely, a pending request need not be serviced at the instant the timer reaches its target.

### What gets saved?

Compare A4's `bl`, which changes lr but doesn't save a frame. In a basic Cortex-M exception entry the hardware saves r0–r3, r12, the interrupted lr, a return PC and xPSR (status including condition flags). That's eight words, 32 bytes before any alignment padding or extended state. Think about an interrupt between a `cmp` and a conditional branch: restoring the address without restoring the flags could change the decision.

The vector table selects the handler. On entry lr carries a special exception-return value, not just an ordinary call address. The handler's compiled code preserves any additional registers it needs under the calling convention. The SDK's alarm handling services the timer source and arranges the next alarm; your function is an ordinary callback **inside** that handler. Its Boolean return goes to the SDK. Only later does exception return restore the interrupted state. This is why A2's two-word table would not suffice here and why a callback returning `true` is not an instruction to switch tasks.

A task switch would need an independent saved execution context for each suspended task, including its stack position, live stack contents and registers not covered by the basic frame (notably r4–r11), plus any additional state the configuration uses. Here the interrupted foreground gets its own state back. There is still just one cooperative dispatcher.

## Set up the experiment

In `minios.c`, put the include and declarations below above `main`. The last line only declares a callback; write its definition in the same file. Register the timer during initialization, before the dispatch loop. Use the SDK default alarm pool on core 0. Request a repeating timer with a positive 250 ms delay. A positive delay is measured from the end of one callback to the start of the next. The SDK manages the alarm hardware. The callback normally executes in interrupt context. With the timer set, it can interrupt foreground code even though you never call it from the dispatcher.

```c
#include "pico/time.h"

static repeating_timer_t timer;
static bool on_tick(repeating_timer_t *timer_handle);
```

### Read the registration contract

This is the SDK signature for reference, not a declaration to add to your file:

```c
bool add_repeating_timer_ms(int32_t delay_ms,
                            repeating_timer_callback_t callback,
                            void *user_data,
                            repeating_timer_t *out);
```

| Argument | What the SDK needs |
|---|---|
| `delay_ms` | A signed duration. Positive counts from callback completion; negative requests start-to-start spacing using its magnitude. |
| `callback` | The function pointer, not the result of calling the function. Its signature is the Boolean prototype above. |
| `user_data` | Optional caller context as in 03; `NULL` is sufficient if there is none. |
| `out` | Address of caller-owned timer storage that remains live while registered. The SDK keeps using it after registration returns. |

Suppose the first callback starts at 250 ms and lasts 3 ms. With a positive 250 ms delay, the next nominal start is 503, not 500. Interrupt latency can delay it further. Keep the body short even when a test seems tolerant of drift.

Register once, keep the timer object alive and check the returned success flag. A false result means no timer was registered; report that from the foreground rather than interpreting a stationary counter. A callback returning true requests another tick. Keep the callback short. It should increment a counter and return. No printing, memory allocation, shell calls or waiting inside it.

## Find the race on paper

An increment is conceptually read, add, write. Suppose the count is 7. A foreground writer reads 7, an interrupt increments it to 8, then the foreground writes its computed 8. Two increments produced one change. Making each read and write visible with `volatile` wouldn't fix the lost update. Our experiment avoids that second writer entirely.

Even a reader can get a mixed snapshot of several related fields. If the interrupt changes a pair from (7, 70) to (8, 80) between two foreground reads, the foreground could report (7, 80). Calling each field volatile doesn't make those reads one operation. For the single counter we'll practise a small **critical section**: an interval where the relevant local interrupt writer cannot run. This illustrates a technique that extends to a short multi-field copy; it doesn't mean every aligned 32-bit load needs a lock.

Read the SDK operations as a pair. The first returns the prior interrupt mask as a `uint32_t` and blocks ordinary maskable interrupts on this core. The second takes the saved value. If your caller already had interrupts disabled, blindly enabling them would violate its assumption. A pending timer may run as soon as the mask allows, so compute deltas and format replies using the **saved local copy**, not a fresh read of the shared object.

## Challenge · A consistent snapshot

Choose a single 32-bit unsigned tick counter with static lifetime. There is only one writer, the timer callback. On this single-core SDK exercise, use a `volatile` counter for visibility to the foreground and make a short protected copy in the foreground with `save_and_disable_interrupts()` and `restore_interrupts(saved)` from `hardware/sync.h`. Save and restore the previous state. Keep printing and all delays outside that region. Include `"hardware/sync.h"` for the mask operations and `"pico/stdlib.h"` for the foreground delay. The [hardware API](https://www.raspberrypi.com/documentation/pico-sdk/hardware.html) and [timer API](https://www.raspberrypi.com/documentation/pico-sdk/high_level.html) are optional references.

`volatile` alone does not provide synchronization. Disabling interrupts on one core does not exclude a second core. Restrict this experiment to one core. If you expand it, revisit the synchronization design first.

On your lab branch only, add the tick snapshot to `status` and label it `irq_ticks`. Rust still recognizes the same commands. Re-run the previous protocol tests after reverting the extra field or adjust the lab's expected output explicitly.

### Controlled stall

In a temporary diagnostic path, take a snapshot, use `busy_wait_ms(2000)` once in **foreground** with interrupts enabled, and take a second snapshot before dispatch runs again. Keep the snapshots in memory until after the second sample. The user-facing response will be delayed. No scheduler task can take a turn inside that wait. Avoid a stall that repeats every pass. Rebuild, flash and reconnect as in 01. Trigger your diagnostic once and report the two saved samples over USB after the wait. For the last row, take two ordinary `status` readings four seconds apart.

| Observation | Expected change |
|---|---|
| Two snapshots bracketing the foreground wait | Beat count unchanged, timer count up about eight |
| First dispatch after returning | One late beat if it was due, no catch-up burst |
| A later ordinary four-second interval at default settings | About eight beats and sixteen timer callbacks |

## Transfer · Tell delay from exclusion

What if the experimenter put the entire two-second wait inside the protected region? Would a zero tick difference show that a busy foreground normally blocks timer callbacks?

**Check your reasoning.** No. You changed the writer's permission to run as well as foreground progress. A hardware deadline may have passed while servicing was masked; don't assume one pending request per elapsed period. Restore the short copy-only region and repeat. If a second core or a direct-memory-access engine could also write the buffer, local interrupt masking would no longer establish exclusive access. Revisit who can write before reusing this technique.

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
