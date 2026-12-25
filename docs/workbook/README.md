# Pico OS · From reset to a working shell

**Learn low-level programming by building a small kernel and its tools.** The point of the two boards is to see which ideas survive a change of machine. The Arm lab exposes work normally hidden by a runtime. The Pico gives us real I/O and timing constraints. Desktop tests let us control the inputs to C and Rust. None of the three is the definition of a kernel.

Read a lesson first as an explanation, then as a lab. Stop at a prediction before looking at its reasoning. Use the worked example to learn the notation; keep the challenge for your own design. Finish by changing one assumption and explaining what survives. If you can reproduce the transcript but can't explain the change, revisit the worked trace, not the installation steps.

| If you want to understand… | Follow this thread |
|---|---|
| What a byte means | A1 encoding → A2 addresses → A5 initialization → 04 buffers → 07 borrowed memory |
| Who has control | A3 stepping → A4 calls → 02 waiting → 03 dispatch → 10 interrupts |
| What makes two pieces fit | A2 relocation → A6 dependencies → 01 SDK → 06 archive → 07 ABI |
| How to design a small utility | 04 framing → 05 grammar → 08 effects → 09 host-side protocol verification |

Start with 00. Follow A0–A6 in order, then switch to the physical board at 01. Each chapter contains a starting point, experiments, a challenge, checks and a tutor prompt. The [offline interactive workbook](../workbook.html) contains the same lessons, search, a saved checklist and notes. Download or open it locally in a browser. External references are optional online reading.

- [00 · From the reset vector to a shell](00-start.md)

**[Annex · Where does that come from?](annex.md)** — Look up a line of assembly, a memory address, a build artifact or a shell limit. See who defines it, why it matters and how to check it.

## I · Hand-built Arm lab — no board

Keep the [QEMU and GDB quick reference](../qemu-reference.html) beside your terminals for launch commands, stepping, resets and troubleshooting.

- [A0 · Meet the machine before writing code](A0-tools.md)
- [A1 · Turn instructions into bytes](A1-objects.md)
- [A2 · Give the bytes an address](A2-link.md)
- [A3 · Catch the first instruction](A3-debug.md)
- [A4 · Cross from assembly into C](A4-call.md)
- [A5 · Make C’s initial values true](A5-memory.md)
- [A6 · Teach Make only what you know](A6-make.md)

## II · Pico 2 hardware and kernel

- [01 · Make the board prove it is running your build](01-usb.md)
- [02 · Make progress while nobody is typing](02-clock.md)
- [03 · Turn the loop into a small C kernel](03-scheduler.md)
- [04 · Teach the console where a line ends](04-lines.md)

## III · Rust, shell and verification

- [05 · Give the shell a grammar in Rust](05-rust.md)
- [06 · Link one Rust function into the C firmware](06-link.md)
- [07 · Lend a line to Rust and get one decision back](07-boundary.md)
- [08 · Let the shell control the kernel](08-shell.md)
- [09 · Earn a reproducible first release](09-verify.md)
- [10 · Optional lab — What can interrupt your kernel?](10-interrupts.md)
