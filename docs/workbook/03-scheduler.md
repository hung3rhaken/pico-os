# 03 · Turn the loop into a small C kernel

**Starting point.** On one Arm core of a Pico 2 or 2 W, C reads `time_us_64() / 1000u`, runs a counter once when due and polls `getchar_timeout_us(0)`. Typing `?` prints elapsed milliseconds and beats. USB uses the Pico SDK. For desktop work you need only a C11 compiler. The model below supplies all inputs without a Pico.

## Turn a loop into a reusable service

Take two activities: sample a sensor and service a console. You could write two separate deadline checks. Adding a third would copy the same timing policy a third time. Separate the changing parts (which work, which state, when next) from the common decision (is this entry due?). The resulting table is a small explicit version of what an event loop remembers for you.

A call uses the current stack. When the function returns, ordinary local variables expire and control resumes after the call. A cooperative task therefore leaves progress in an object someone still owns. For example, a sampler can record “next channel: 2” and return. It does **not** pause halfway through a loop and magically resume with its local variables next time.

### A function and an object make a callback

In a language with closures, a callback might capture a counter. C passes the two pieces separately. Here's a small example for reading, unrelated to choosing deadlines:

```c
typedef struct { unsigned samples; } Meter;

static void observe(void *context, uint64_t time_ms) {
    Meter *m = context;
    m->samples += 1;
    (void)time_ms;
}
```

`typedef` gives a type a name. The braces group fields into one object. File-scope `static` on this function keeps its name private to this translation unit. `void` before the function means no return value. `(void)time_ms;` deliberately ignores an unused parameter while keeping the agreed signature. The argument `context` is a **copy of an address**; converting it back to `Meter *` doesn't copy the meter. `m->samples` is shorthand for `(*m).samples`: follow the pointer, then select the member.

Suppose `Meter left = {0}, right = {0};` live in the caller. Trace `observe(&left, 10); observe(&right, 10); observe(&left, 20);`. The same instructions run three times, but the addresses select different storage. Left ends at 2, right at 1. Passing the address of an unrelated object could still compile: `void *` carries no runtime type tag. The registration site must make that pairing true.

## Extract the decision

From `minios/`, run `mkdir -p kernel tests`. Create `kernel/scheduler.h`, `kernel/scheduler.c` and `tests/test_scheduler.c`. Leave the Pico entry file alone until Challenge B. The next block suggests types for the header. The callback fragment illustrates pointer syntax, not a definition of `BeatState` supplied by the SDK.

Right now the main loop knows what a beat is. Give it a new job. Read the clock once, then perform one kernel step (directly via `dispatch` below or via your own `kernel_step` wrapper). Inside the kernel, visit each registered task in fixed order. A **task** here is a function, some state and a schedule. Its function should return promptly. The scheduler cannot interrupt a misbehaving task.

Use a fixed array for two tasks. Place the beat first, the console second. Both see the same millisecond snapshot. A period of zero means “once on every pass” for the console. The beat period starts at 500 ms. A periodic task runs once if due, then gets a fresh deadline measured from this observation. A late task cannot consume multiple turns.

**Derive the record.** The function needs a common signature so one call site can invoke different behavior. The caller must remember the object address separately. The schedule needs a duration and a timestamp, not a delay function. In `(*Step)` the parentheses bind the star to the name: a pointer to a function. Without that grouping, a declaration such as `void *f(void)` means a function **returning** a pointer. A function name like `observe` supplies a function pointer here; `observe(...)` would call it now.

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

### Read a registration

Using the meter example, `Meter sensor = {0};` creates one zero-initialized object. `Task sample = { .run = observe, .state = &sensor, .period_ms = 25 };` names fields explicitly, so the omitted deadline starts at zero. This is a **designated initializer**, not a sequence of assignments to some preexisting task. The address operator `&` names the object; `sample.state` stores that address, not the integer in the object's first field. The pointer type is erased in the table and recovered by the callback. A spelling such as `Task *slot = &sample;` declares a pointer; in an expression `*slot` instead means the object it designates. Try identifying which two different objects `slot` and `sample.state` point to.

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

### Build a test without a board

A header is a shared contract. Prevent double inclusion by putting `#ifndef MINIOS_SCHEDULER_H`, then `#define MINIOS_SCHEDULER_H` on separate lines at its top and `#endif` at the bottom. Use a distinct guard per header. The first inclusion defines a preprocessor name; a later inclusion in the same translation unit skips the body. Put types and function declarations inside the guard; put ordinary function definitions in one C file. `<stddef.h>` supplies `size_t`, the unsigned type for object sizes and counts.

An array such as `Task table[2]` contains adjacent objects. `table[1]` refers to the second; the address advances by one **whole Task**, not one byte. The compiler accounts for any padding between fields. At the declaration site `sizeof table / sizeof table[0]` counts entries. Passed to a function as `Task *`, the address contains no count. This is why the proposed interface has three arguments.

**A loop over a bounded collection.** Read `for (size_t i = 0; i < count; ++i)` as initialize once, test **before** each visit, increment after each visit. With count two the valid indices are zero and one; with count zero the body never runs. Inside a loop, `continue;` advances to the next iteration, `break;` exits the loop, and `return;` exits the whole void function. None of those operations is the same as a callback returning **to** the loop.

For a tiny test recorder imagine `char trace[3] = {0};` and `size_t used = 0;` in a test. Before appending a letter, `assert(used < sizeof trace);` checks there is space. Write at index `used`, then advance the count. Test the count as well as each letter: `AB` and `ABA` share a prefix. A failed `assert` stops a normal debug test; defining `NDEBUG` disables assertions, so never put the call you're testing only inside one. A harness can reset just the recorder between passes. Resetting the task table too would test seven first visits, not one history.

## Challenge A · Write the test first

Put the public types and declaration in the header. Include `"scheduler.h"` in both C files. Write a separate `int main(void)` in the test file to run the pointer experiment and the table below. Put the implementation in `kernel/scheduler.c`. Keep SDK calls out of this module. Give your scheduler a way to receive the task table, its length and a time supplied by the caller. A suggested interface is

```c
void dispatch(Task *tasks, size_t count, uint64_t now_ms);
```

The header needs `<stddef.h>` and `<stdint.h>` plus include guards. In the test, implement small callbacks that append one letter to a bounded trace. Use `<assert.h>`. Clear the trace between rows while keeping task state. Start A at deadline 500 with period 500 and B with period zero. No real sleeps. After writing the test, implement dispatch so every row passes; check both the trace and the stored deadline.

| Injected time | Trace for this pass | Next A deadline | Total A calls |
|---|---|---|---|
| 0 | B | 500 | 0 |
| 499 | B | 500 | 0 |
| 500 | AB | 1000 | 1 |
| 500 | B | 1000 | 1 |
| 2400 | AB | 2900 | 2 |
| 2899 | B | 2900 | 2 |
| 2900 | AB | 3400 | 3 |

**Build the scheduler test on your computer.** `mkdir -p` ensures the output directory exists. `cc` compiles and links the listed C sources. `-Ikernel` adds `kernel/` to the header search path. `-o` names the test executable.

```sh
mkdir -p build-host
cc -std=c11 -Wall -Wextra -Werror -Ikernel kernel/scheduler.c tests/test_scheduler.c -o build-host/test_scheduler
```

`-std=c11` selects the C language version. `-Wall -Wextra` enable warning groups; `-Werror` makes warnings fail the build.

**Run only after the build succeeds.** `./` starts the local test program. A passing assertion-only test can be silent. Run `echo $?` immediately afterward to check for exit status `0`.

```sh
./build-host/test_scheduler
```

First confirm a deliberately wrong expectation fails. Restore it. Keep assertions enabled. Failures before the implementation exists are useful evidence that the test really depends on it.

## Challenge B · Put it on the Pico

In `CMakeLists.txt`, after `add_executable`, add the source to the existing CMake target with `target_sources(minios PRIVATE kernel/scheduler.c)`. In `minios.c`, include `"kernel/scheduler.h"`. Keep the test’s `main` out of the firmware. After integrating the callbacks, rebuild, flash and repeat 02’s serial probes. Set the first real deadline relative to startup. Move the `?` behavior into the console callback. Leave the counter state separate from the task's period and deadline. There should be one authoritative copy of each.

Trace a pass at exactly 500 ms with `?` waiting. If the beat is due and the console runs second, the console should see the increment. Preserve that order for the shell. The console will later be allowed to change the **other** task's schedule after it has run.

## Transfer · An always-ready task in the middle

On paper use three entries: a late periodic sampler, an always-ready recorder and a periodic display not due until tomorrow. Trace one visit, then another at exactly the same timestamp. Which part depends on array order and which on time?

**Check your reasoning.** The first visit calls the sampler then recorder. The second calls only the recorder, assuming a positive sampler period. Swapping the first two changes which sample the recorder can see, even though the due decisions agree. A shared time snapshot makes decisions reproducible; it doesn't make the callbacks simultaneous or bound how long one can monopolize the CPU.

## Checkpoint

- [ ] All seven rows pass. Add a case with no tasks, plus two periodic tasks due together. Both run once, in registration order.
- [ ] A wrong expectation makes the host test fail. The restored test exits with status zero.
- [ ] On USB, `?` works just as before. After a long pause the count has advanced.
- [ ] You can point to the owner of the clock, the scheduling decision and the object that survives a callback.
- [ ] You can explain why an infinite loop inside A would prevent B from running. There is no context switching yet.

**If stuck.** If B runs only when A is due, inspect how you leave the loop over the table. If the host passes and the device fails, check table lifetime, which object each callback receives, and whether CMake rebuilt the new file.

> **For a tutor** — We use a single-threaded C dispatcher, a fixed array of callbacks and a supplied uint64_t clock in milliseconds. Use the first failing trace row to ask me about state before and after the callback. Let me write the dispatcher.
