# Pico OS · From reset to a working shell

Start with 00. Follow A0–A6 in order, then switch to the physical board at 01. Each chapter contains a starting point, experiments, a challenge, checks and a tutor prompt. The [offline interactive workbook](../workbook.html) contains the same lessons, search, a saved checklist and notes. Download or open it locally in a browser. External references are optional online reading.

- [00 · From the reset vector to a shell](00-start.md)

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
