# A2 · Give the bytes an address

**Starting point.** A1’s assembly tools and a relocatable object. Start fresh with `startup.s` and `layout.ld`. The probe was a microscope slide, not a dependency. This first link has exactly one object.

## What must exist before the first instruction?

On this emulated board the processor starts in Secure state with its vector table at `0x10000000`. A vector table is a list of words the core reads to find initial state and exception handlers. Each word here is four bytes. Word zero supplies the initial main stack pointer (MSP); word one supplies the reset handler address with bit zero set to signal Thumb state. These are **data**, not the first two instructions. We provide just the reset pair for a controlled lab with no interrupts enabled; a fault can lock it up. This is not a production vector table.

| Lab region | Start | End, excluded | Purpose |
|---|---|---|---|
| CODE | 0x10000000 | 0x10004000 | First 16 KiB of a secure SRAM alias, treated as a program image |
| RAM | 0x30000000 | 0x30002000 | First 8 KiB of a separate secure SRAM alias, for variables and stack |

An alias is another address for the same storage. QEMU loads our raw file at zero; on this board the secure code alias at `0x10000000` sees those same bytes. These are deliberately small slices, **not** the Pico’s memory map. The stack grows toward lower addresses. Start it at the aligned end of RAM; the first push will use space below that address.

## Worked example · A reset-only image

Type this into `startup.s`. The first section holds two words. One names a symbol the assembler cannot yet locate. The second refers to a Thumb function; let the assembler and linker handle the Thumb bit. The last branch keeps the CPU in place rather than letting it wander into arbitrary memory.

```asm
.syntax unified
.thumb
.section .vectors, "a", %progbits
.word stack_top
.word reset

.section .text.reset, "ax", %progbits
.global reset
.thumb_func
reset:
    movs r0, #7
park:
    b park
```

Assemble and inspect **before** linking. Look for an undefined `stack_top` and relocation records in `.vectors`. Undefined here is expected. A name can be meaningful before it has a numeric value.

```sh
arm-none-eabi-as -mcpu=cortex-m33 -mthumb -g startup.s -o build/startup.o
arm-none-eabi-nm build/startup.o
arm-none-eabi-readelf -r build/startup.o
```

Now type this first `layout.ld`. A linker script describes where input sections go. `MEMORY` gives regions names and bounds. `SECTIONS` collects pieces from the input objects. In `*(.text*)` the first star means any object, the second matches any suffix. `> CODE` selects the destination. `ENTRY` records a starting symbol in the ELF header; it does **not** populate the hardware reset vector.

```ld
ENTRY(reset)
MEMORY {
    CODE (rx)  : ORIGIN = 0x10000000, LENGTH = 16K
    RAM  (rwx) : ORIGIN = 0x30000000, LENGTH = 8K
}
stack_top = ORIGIN(RAM) + LENGTH(RAM);
SECTIONS {
    .vectors : { KEEP(*(.vectors)) } > CODE
    .text : { *(.text*) *(.rodata*) } > CODE
}
```

`KEEP` protects the vector section if unused-section removal is enabled later. Region flags guide the linker; they do not configure hardware permissions. Link, inspect and strip the container down to loadable bytes:

```sh
arm-none-eabi-ld -T layout.ld -Map=build/lab.map build/startup.o -o build/lab.elf
arm-none-eabi-readelf -h -l build/lab.elf
arm-none-eabi-objdump -s -j .vectors build/lab.elf
arm-none-eabi-objdump -d build/lab.elf
arm-none-eabi-objcopy -O binary build/lab.elf build/lab.bin
wc -c build/lab.bin
```

`-T` selects your script. The map attributes addresses to input sections. The ELF retains names for debugging; the raw binary has no addresses attached. Its first byte must land at the correct place. It need not contain a giant prefix of zeroes up to the address of CODE.

## Challenge · Move the stack without editing assembly

Record the two vector words as 32-bit numbers, decoding little-endian bytes. Predict which word changes if you halve only the RAM length. Relink the **same object** with that change, regenerate the binary and compare both words. Explain why the instruction address shown for reset is even while its vector value is odd. Restore 8K and rebuild before A3.

## Checkpoint

- [ ] I located the vectors at the start of CODE and decoded the restored initial MSP as 0x30002000.
- [ ] The linked ELF is executable, stack_top is resolved, and the raw image is small. I can distinguish the ELF entry field from the two reset words.

**If stuck.** A missing section usually means a spelling mismatch. Compare the input section names with the patterns in the script. Check the map before changing any addresses.

**Sources.** [QEMU board definition](https://github.com/qemu/qemu/blob/master/hw/arm/mps2-tz.c), [memory aliases](https://github.com/qemu/qemu/blob/master/hw/arm/armsse.c), [GNU linker scripts](https://sourceware.org/binutils/docs/ld/Scripts.html).

> **For a tutor** — Compare the two vector words, the link map and reset’s disassembly address. Help me isolate one mismatch without rewriting my script.
