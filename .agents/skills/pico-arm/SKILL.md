---
name: pico-arm
description: Explain or inspect RP2350 Cortex-M33 assembly, startup, interrupts, registers, and memory-mapped hardware.
---

# Trace Arm execution

Locate the boundary in question: reset to startup, C to assembly, main loop to
interrupt, or a load/store to a peripheral. Confirm the selected core, build
flags, and relevant manual before interpreting an instruction or address.

Start with a short instruction sequence. Track only the registers, flags, stack
slots, or peripheral bits it touches. Separate an address from the value stored
there. For calls, distinguish what the calling convention promises from what
this compiler happened to emit. For interrupts, separate hardware stacking
from the handler's own prologue and identify what clears the interrupt source.

Check register width, read side effects, and write semantics before suggesting
a probe or read-modify-write. Explain why volatile alone doesn't provide
atomicity. Prefer actual disassembly; label illustrative sequences as such.

For the AN505 raw binary lab (QEMU 11.2.0, -kernel and -S), valid vector
words at 0x10000000 can coexist with zero SP and PC at attach. Before
stepping, issue `monitor system_reset` then `maintenance flush register-cache`
in GDB. Compare SP and PC with the two words, clearing the Thumb bit for
the PC comparison. This is an emulator check, not a Pico boot procedure.

## Self-improvement

After each use, follow the [project improvement rule](../../../AGENTS.md).
Update this skill with confirmed target-specific corrections and their manual
section or build conditions. Don't generalize a single disassembly.
