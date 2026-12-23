# A1 · Turn instructions into bytes

**Starting point.** A0’s lab directory and Arm GNU tools. No boot code yet. Our question is what one source file contributes before any other code exists.

## Read three instructions

A register is a small storage location inside the processor. The general-purpose registers we use here hold 32 bits each. An immediate is a number encoded in an instruction, written with `#`. In GNU Arm syntax the destination comes first. This worked example is a specimen to type into `probe.s`, not the program we will boot.

```asm
.syntax unified
.thumb
.section .text.probe, "ax", %progbits
.global probe
.thumb_func
probe:
    movs r0, #9
    adds r1, r0, #3
    bx lr
```

Lines beginning with a dot are assembler directives, not CPU instructions. Unified selects syntax; Thumb selects the instruction encoding used by Cortex-M. The section groups code bytes; `a` means allocated in memory and `x` means executable. The colon defines a label at the current position. Global makes the name visible to other objects. `.thumb_func` marks the next label as a Thumb function.

`movs` writes 9 into r0. `adds` reads r0 and writes the sum to r1, leaving r0 intact. The suffix `s` also updates condition flags, including Z for a zero result. `bx lr` branches to the address in the link register, normally set by a caller. Right now there is no caller. Assembling does not execute this, and starting directly at this function would not supply a valid return.

## Ask the object what it contains

```sh
arm-none-eabi-as -mcpu=cortex-m33 -mthumb -g probe.s -o build/probe.o
arm-none-eabi-readelf -h -S build/probe.o
arm-none-eabi-nm build/probe.o
arm-none-eabi-objdump -dr build/probe.o
```

`-o` names the output; `-g` adds debugging information. ELF is a container format, not a promise that the file can run. Read the **Type** field: REL means relocatable. Section headers give sizes and offsets. `nm` lists symbols (names associated with locations); `T` marks a global code definition. `objdump` decodes executable bytes and shows relocations, requests for the linker to fill in addresses later.

In a listing like `0: 2009 movs r0, #9`, the first number is an offset in this input section, the second is an encoded instruction, and the rest is a human reading of it. Offset zero does not mean the chip will execute this at address zero. Compare `arm-none-eabi-objdump -s -j .text.probe build/probe.o`: little-endian storage places the low byte of a halfword first.

## Challenge · Make one controlled change

Keep the same three instructions and registers. Change only the immediate in the addition so r1 would hold 15. Before rebuilding, write down r0, r1 and Z after the addition and predict which instruction bytes will differ. Assemble to `build/changed.o` instead of overwriting your baseline. Compare only the two code sections, not the debug information.

## Checkpoint

- [ ] Both files are relocatable. I can identify the changed instruction by offset and explain why the return instruction stayed the same.
- [ ] I can distinguish a prediction about r1 from an observation of r1. No target has executed yet.

**If stuck.** Check that the input path ends in .s, the output in .o, and that you used the Arm assembler, not your host’s `as`.

> **For a tutor** — Read one disassembly row with me. Ask which number is an address and which encodes the operation. Let me choose the immediate.
