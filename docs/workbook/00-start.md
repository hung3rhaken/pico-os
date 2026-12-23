# 00 · From the reset vector to a shell

**Starting point.** You write software but may never have watched a CPU start. Begin on a Mac or Linux machine. No hardware is needed for A0–A6. Later use a Pico 2 H (or Pico 2 W), one Arm core and a USB data cable.

## Start with a machine that says nothing

Your first running program will change a register and loop. That sounds less ambitious than Hello World. It lets us account for every byte before we depend on a console, clock or runtime. First build an object you cannot run. Then give it addresses, boot it in QEMU, and use GDB to observe the machine directly. Introduce C only after you know who calls it. Automate only the commands you can explain.

| Stage | You own | Evidence |
|---|---|---|
| A0–A1 · Tools and bytes | One assembly file | A predicted byte changes in an object |
| A2–A3 · Reset | Vector words, layout and reset code | SP, PC and a register trace in QEMU |
| A4–A5 · C runtime | A call and memory initialization | Two objects, a return value and repaired RAM |
| A6 · Automation | One Makefile | Changing one input schedules only necessary work |
| 01–02 · Physical board | The foreground loop | A new build and elapsed time observed over USB |
| 03–10 · Kernel | Policy, buffers and language boundaries | Repeatable tests and a live shell |

Keep two sibling projects: `lab/` for experiments, `minios/` for the SDK firmware. Keep the workbook in `docs/` and your solutions outside it. The lab is a learning model, not firmware to flash. A desktop test is a third context: it runs natively on your computer, not on QEMU or the Pico.

## How to read a lab

A **worked example** is for typing and inspecting. A **challenge** states what must change, what must stay fixed and how to test it. Try it before reading the checkpoint. Expected values are predictions, never a record of what ran on your machine. Keep a small log: input → prediction → observation → explanation. If they differ, keep that row; it makes a useful debugging question.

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

## The board route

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

**Still waiting for the board after A6?** Cross-build 01, then use a native C compiler for 03 challenge A and the host stream tests in 04. Do 05 with native Rust. Return to 01–02 for physical checks before integrating.

## Challenge · Draw the two routes

Draw one path from assembly source to a register observation and another from a terminal keypress to a command response. Mark the machine responsible for each step. Leave unknown steps as questions to revisit after A6 and 08.

## Checkpoint

- [ ] Identify what you will inspect before a terminal exists and why the lab image is not Pico firmware.
- [ ] Explain which machine runs the shell and which displays the characters.
- [ ] Identify the owner of the beat count and the owner of the input buffer.
- [ ] Predict what happens when one task waits indefinitely for a keypress on a single core.

> **For a tutor** — I am starting with a hand-built Cortex-M33 image before the Pico shell. Check which phase I am in. Ask me to trace one request, including where execution could stall. Give me a question or a hint, without writing my implementation.
