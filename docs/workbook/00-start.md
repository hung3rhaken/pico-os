# 00 · From the reset vector to a shell

**Starting point.** You write software but may never have watched a CPU start. Begin on a Mac or Linux machine. No hardware is needed for A0–A6. Later use a Pico 2 H (or Pico 2 W), one Arm core and a USB data cable.

## Learn to move between levels

Here is a small systems problem. A program reports “three messages received.” Where is the three? It might be a number in a register, four bytes in RAM, a character in a terminal, or a constant a compiler worked out in advance. Each possibility suggests a different experiment. Looking at the text alone won't tell you which instruction ran.

Take an unsigned count of 9 and increment it once. These are three descriptions of the **same result**, at different boundaries:

| Observer | Representation of ten | What you must know |
|---|---|---|
| C expression | `10` | Type and arithmetic rules |
| Four-byte object on our little-endian target | `0a 00 00 00` | Width, byte order and location |
| Terminal showing decimal digits | `31 30` in hexadecimal | Text encoding: ASCII assigns 49 to the character 1 and 48 to 0 |

Hexadecimal uses digits 0–9 then a–f for ten through fifteen. `0x31` means three sixteens plus one. A byte is eight bits and fits in two hex digits. Little-endian means the least significant byte of a multibyte number comes first. Text is already a **sequence** of characters; don't reverse it as though it were a single number.

**Try it.** A monitor shows `12`. Do you expect to find `31 32` in the counter's storage?

**Check your reasoning.** Those are the two formatted characters. A four-byte unsigned object holding decimal twelve here contains `0c 00 00 00`. A compiler might keep the value in a register instead. To distinguish these, examine where the program obtains its value before formatting. This is the habit we will practise: name the representation, the operation that changes it and an observation that could prove you wrong.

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

A **worked example** is for typing and inspecting. Use your editor for source files. Run `sh` blocks one line at a time in your host terminal; stop at the first unexpected error. Enter `gdb` blocks only at the `(gdb)` prompt. A listing of expected output is for comparison, not for typing. A **challenge** states what must change, what must stay fixed and how to test it. Try it before reading the checkpoint. Expected values are predictions, never a record of what ran on your machine. Keep a small log: input → prediction → observation → explanation. If they differ, keep that row; it makes a useful debugging question.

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
3. Run the checks. Use the workbook’s notes box, or create a `notes/` folder at the checkout root and a file named for the lesson, such as `notes/A1.md`. Record the command, expected result, actual result and one surprising observation. If a hardware check must wait, mark it pending.
4. Save a working commit after each gate. A later lesson assumes the **behavior** in its recap. Your private names and file choices can differ if you update the corresponding commands.
5. For help, send one lesson, your relevant fragment and the first mismatch. Each lesson ends with a coaching prompt. Ask for the smallest discriminating experiment before asking for a fix.

**Still waiting for the board after A6?** Cross-build 01, then use a native C compiler for 03 challenge A and the host stream tests in 04. Do 05 with native Rust. Return to 01–02 for physical checks before integrating.

## Return to an idea from another angle

You don't need to memorize the whole toolchain in one pass. Each route below revisits the same question at a different layer. Use the [annex](annex.md) as a lookup table while working, then try the route again without it.

| Question to keep asking | Where to revisit it |
|---|---|
| What gives these bytes meaning? | [A1 instruction fields](A1-objects.md) → [A5 memory](A5-memory.md) → [04 buffers](04-lines.md) → [07 borrowing](07-boundary.md) |
| Who gets control next? | [A3 stepping](A3-debug.md) → [A4 calls](A4-call.md) → [03 dispatch](03-scheduler.md) → [10 interrupts](10-interrupts.md) |
| How do pieces built separately agree? | [A2 relocation](A2-link.md) → [A6 dependencies](A6-make.md) → [01 SDK](01-usb.md) → [06 Rust archive](06-link.md) |
| How do I turn a stream into a useful tool? | [04 framing](04-lines.md) → [05 grammar](05-rust.md) → [08 effects](08-shell.md) → [09 host probes](09-verify.md) |

## What should transfer?

Imagine moving the shell to a desktop utility reading a file. There is no Pico boot volume, USB polling may become file reads, and the OS starts the program. But a short read still might not contain a whole command. A parser that takes bytes and returns a decision can remain unchanged. A clock policy can still be tested with invented timestamps. The useful unit to carry away is a **contract**: what must be true before a component runs, what it guarantees afterward, and who owns the state between calls.

At the end of each lesson, close the worked example. Draw or explain one mechanism from memory, then change an assumption. If you get stuck, mark the first arrow you can't explain. That's a good question for a tutor. The linked manuals are for deeper investigation or version differences; the explanations, examples and checks here are the course. Installing tools still requires the appropriate packages.

## Challenge · Draw the two routes

Draw one path from assembly source to a register observation and another from a terminal keypress to a command response. Mark the machine responsible for each step. Leave unknown steps as questions to revisit after A6 and 08.

## Checkpoint

- [ ] Identify what you will inspect before a terminal exists and why the lab image is not Pico firmware.
- [ ] Explain which machine runs the shell and which displays the characters.
- [ ] Identify the owner of the beat count and the owner of the input buffer.
- [ ] Predict what happens when one task waits indefinitely for a keypress on a single core.

> **For a tutor** — I am starting with a hand-built Cortex-M33 image before the Pico shell. Check which phase I am in. Ask me to trace one request, including where execution could stall. Give me a question or a hint, without writing my implementation.
