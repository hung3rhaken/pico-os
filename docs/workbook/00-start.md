# 00 · A computer you can question

**Starting point.** You know how to develop software. You can be entirely new to C, Rust and microcontrollers. The reference board is a Raspberry Pi Pico 2 or 2 W using the Arm Cortex-M33, one core, one USB data cable. The lessons use the Pico C SDK for startup, USB and time. No other hardware is necessary.

## What you will build

Imagine opening a terminal and typing half a command. You leave for coffee. When you return and finish typing, did the rest of the machine keep working? By the end you can answer that question with evidence.

```text
> status
period=500 beats=12
> period 200
ok
> status
period=200 beats=17
> period 0
err range
```

This is an illustrative exchange. Counters depend on when you type. The `> ` marks input in this book. The device need only send the response lines. Your terminal can show your keystrokes by enabling local echo.

A **beat** is one execution of a periodic C task. The task only increments a counter. That makes it observable on either board, including a wireless Pico where the LED has extra driver requirements. You can add the LED later.

## Draw the boundary

```text
PC terminal ──USB──> SDK byte input → C line reader → Rust command parser
                                                           │
PC terminal <──USB── SDK output ← C command handler ← numeric result
                                        │
                           C kernel clock + task table
```

The firmware is one linked program. C owns the device, time, scheduling and persistent state. Rust borrows one complete line, validates it and returns a decision. There are no independent executables or protected processes here. A kernel is the part that decides when work runs and owns shared services. Your first version is a **cooperative, run-to-completion scheduler**. A task runs a small step, returns, and keeps any state it needs for next time in a struct. There is no separate stack per task.

## The route

| Lesson | Build | Proof you keep |
|---|---|---|
| 01 | C firmware and USB | Two different builds seen on the board |
| 02 | Time and polling | A counter advances during silence |
| 03 | C scheduler | A deterministic trace from a desktop test |
| 04 | C line reader | Exact input boundaries and error recovery |
| 05 | Rust command parser | Passing native tests, including malformed input |
| 06 | Cargo to CMake | A value from Rust appears on USB |
| 07 | Safe parser boundary | The board agrees with the desktop test cases |
| 08 | Interactive shell | A command changes real scheduling behavior |
| 09 | Rebuild and regression | Someone else can verify a clean checkout |

## How to use this book

1. Read the starting point and predict a result. Write the prediction down before you run anything.
2. Build the smallest change that would distinguish two possible outcomes. The snippets illustrate syntax, contracts or tooling. They leave the algorithms to you. Comments such as `/* your work */` identify deliberate gaps.
3. Run the checks. Record the command, expected result, actual result and one surprising observation in `notes/NN.md`. If a hardware check must wait, mark it pending.
4. Save a working commit after each gate. A later lesson assumes the **behavior** in its recap. Your private names and file choices can differ if you update the corresponding commands.
5. For help, send one lesson, your relevant fragment and the first mismatch. Each lesson ends with a coaching prompt. Ask for the smallest discriminating experiment before asking for a fix.

**No board yet?** Set up a native C compiler and Rust, then do the host parts of 03, 04 and 05. Use their specified contracts. Return to the device checks before integrating.

## Checkpoint

- [ ] Explain which machine runs the shell and which displays the characters.
- [ ] Identify the owner of the beat count and the owner of the input buffer.
- [ ] Predict what happens when one task waits indefinitely for a keypress on a single core.

> **For a tutor** — I am designing the system above. Ask me to trace one request, including where execution could stall. Give me a question or a hint, without writing my implementation.
