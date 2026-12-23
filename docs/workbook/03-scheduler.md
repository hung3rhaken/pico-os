# 03 · Turn the loop into a small C kernel

**Starting point.** On one Arm core of a Pico 2 or 2 W, C reads `time_us_64() / 1000u`, runs a counter once when due and polls `getchar_timeout_us(0)`. Typing `?` prints elapsed milliseconds and beats. USB uses the Pico SDK. For desktop work you need only a C11 compiler. The model below supplies all inputs without a Pico.

## Extract the decision

Right now the main loop knows what a beat is. Give it a new job. Read the clock once, then call `kernel_step(now_ms)`. Inside the kernel, visit each registered task in fixed order. A **task** here is a function, some state and a schedule. Its function should return promptly. The scheduler cannot interrupt a misbehaving task.

Use a fixed array for two tasks. Place the beat first, the console second. Both see the same millisecond snapshot. A period of zero means “once on every pass” for the console. The beat period starts at 500 ms. A periodic task runs once if due, then gets a fresh deadline measured from this observation. A late task cannot consume multiple turns.

```c
typedef void (*Step)(void *state, uint64_t now_ms);

typedef struct {
    Step run;
    void *state;
    uint64_t next_ms;
    uint32_t period_ms;
} Task;
```

Read `Step` as “pointer to a function taking state and time, returning nothing.” A function pointer stores behavior. A data pointer stores the address of an object. `void *` hides its concrete type, so you must pair each callback with the correct state type. A simpler first draft can give every callback the same typed application-state pointer.

```c
/* Within a callback that was registered with a BeatState object */
BeatState *beat = state;
beat->count += 1;
```

`->` accesses a member through a pointer. The update survives the return. The object behind the pointer must remain alive. An object in `main` before the endless loop is fine. A local object inside an initialization helper that already returned is a bug.

### A small pointer experiment

Before dispatching anything, sketch two boxes on paper. Label one `original` and the other `copy`. Draw an arrow from `alias` to the box it points at.

```c
Task original = { .period_ms = 500 };
Task copy = original;
Task *alias = &original;
alias->period_ms = 200;
```

Predict the fields of both objects. Check using `assert` in your host test. The original should now hold 200 and the copy 500. The other fields here are zero-initialized, including a null function pointer. Do not call it. If you later copy a task with a real state pointer, the two task structs will still point at the same state object. That distinction matters when changing a running task's period.

To invoke a registered callback, use function-call syntax on the field. For example, `entry.run(entry.state, now_ms)` calls the behavior for an already selected, valid entry. You still have to decide which entries are due and where updates should be stored.

## Challenge A · Write the test first

Create `kernel/scheduler.h`, `kernel/scheduler.c` and `tests/test_scheduler.c`. Keep SDK calls out of this module. Give your scheduler a way to receive the task table, its length and a time supplied by the caller. A suggested interface is

```c
void dispatch(Task *tasks, size_t count, uint64_t now_ms);
```

The header needs `<stddef.h>` and `<stdint.h>` plus include guards. In the test, implement small callbacks that append one letter to a bounded trace. Use `<assert.h>`. Clear the trace between rows while keeping task state. Start A at deadline 500 with period 500 and B with period zero. No real sleeps. Create the `kernel/` and `tests/` directories under the firmware project root if needed. After writing the test, implement dispatch so every row passes; check both the trace and the stored deadline.

| Injected time | Trace for this pass | Next A deadline | Total A calls |
|---|---|---|---|
| 0 | B | 500 | 0 |
| 499 | B | 500 | 0 |
| 500 | AB | 1000 | 1 |
| 500 | B | 1000 | 1 |
| 2400 | AB | 2900 | 2 |
| 2899 | B | 2900 | 2 |
| 2900 | AB | 3400 | 3 |

```sh
mkdir -p build-host
cc -std=c11 -Wall -Wextra -Werror -Ikernel kernel/scheduler.c tests/test_scheduler.c -o build-host/test_scheduler
./build-host/test_scheduler
```

First confirm a deliberately wrong expectation fails. Restore it. Keep assertions enabled. Failures before the implementation exists are useful evidence that the test really depends on it.

## Challenge B · Put it on the Pico

Add the source to the existing CMake target with `target_sources(minios PRIVATE kernel/scheduler.c)`. Include the header from the appropriate path. Set the first real deadline relative to startup. Move the `?` behavior into the console callback. Leave the counter state separate from the task's period and deadline. There should be one authoritative copy of each.

Trace a pass at exactly 500 ms with `?` waiting. If the beat is due and the console runs second, the console should see the increment. Preserve that order for the shell. The console will later be allowed to change the **other** task's schedule after it has run.

## Checkpoint

- [ ] All seven rows pass. Add a case with no tasks, plus two periodic tasks due together. Both run once, in registration order.
- [ ] A wrong expectation makes the host test fail. The restored test exits with status zero.
- [ ] On USB, `?` works just as before. After a long pause the count has advanced.
- [ ] You can point to the owner of the clock, the scheduling decision and the object that survives a callback.
- [ ] You can explain why an infinite loop inside A would prevent B from running. There is no context switching yet.

**If stuck.** If B runs only when A is due, inspect how you leave the loop over the table. If the host passes and the device fails, check table lifetime, which object each callback receives, and whether CMake rebuilt the new file.

> **For a tutor** — We use a single-threaded C dispatcher, a fixed array of callbacks and a supplied uint64_t clock in milliseconds. Use the first failing trace row to ask me about state before and after the callback. Let me write the dispatcher.
