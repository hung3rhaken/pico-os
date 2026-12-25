# A2 · Give the bytes an address

**Starting point.** A1’s assembly tools and a relocatable object. Start fresh with `startup.s` and `layout.ld`. The probe was a microscope slide, not a dependency. This first link has exactly one object.

## What must exist before the first instruction?

On this emulated board the processor starts in Secure state with its vector table at `0x10000000`. A vector table is a list of words the core reads to find initial state and exception handlers. Each word here is four bytes. Word zero supplies the initial main stack pointer (MSP); word one supplies the reset handler address with bit zero set to signal Thumb state. These are **data**, not the first two instructions. We provide just the reset pair for a controlled lab with no interrupts enabled; a fault can lock it up. This is not a production vector table.

| Lab region | Start | End, excluded | Purpose |
|---|---|---|---|
| CODE | 0x10000000 | 0x10004000 | First 16 KiB of a secure SRAM alias, treated as a program image |
| RAM | 0x30000000 | 0x30002000 | First 8 KiB of a separate secure SRAM alias, for variables and stack |

An alias is another address for the same storage. QEMU loads our raw file at zero; on this board the secure code alias at `0x10000000` sees those same bytes. These are deliberately small slices, **not** the Pico’s memory map. The stack grows toward lower addresses. Start it at the aligned end of RAM; the first push will use space below that address.

## Solve placement on paper first

Suppose two objects each report a label at offset zero in their own section. They don't collide yet: “page one” of two manuscripts is meaningful before anyone binds a book. Linking chooses a starting address for each contribution and adjusts references to it. A **relocation** is a record saying where a value needs fixing, which symbol it depends on and what kind of calculation to use. A pointer may need a full address; a branch may need a distance from the instruction. They are not interchangeable.

Take a four-byte reference to `item`. If its section lands at `0x10000020` and the label sits six bytes in, an ordinary data address is `0x10000026`. Stored little-endian, that is `26 00 00 10`. Move the section forward four bytes and the reference must change even though the source line mentioning `item` didn't. A function pointer on this core has an additional Thumb-state convention.

For reset, reason in the opposite direction. The core already knows where to look for the table. Reserve two words there, then place the code after them. Compute the first free address by adding **sizes**, not last occupied offsets. The stack is different: 8K in GNU ld is 8 × 1024 = `0x2000` bytes. The RAM interval ends just before `0x30002000`. Starting a descending stack there leaves `0x30001ffc` through `0x30001fff` for a first four-byte store. No stack bytes need to be included in the image.

## Worked example · A reset-only image

In `lab/`, create `startup.s` next to `probe.s`. Save the entire assembly block below in the new file. Run all shell commands from `lab/`; keep A1’s files but leave them out of this build. The first section holds two words. One names a symbol the assembler cannot yet locate. The second refers to a Thumb function; let the assembler and linker handle the Thumb bit. The last branch keeps the CPU in place rather than letting it wander into arbitrary memory.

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

**Assemble before linking.** As in A1, `-o` names the object to create. This time the input is `startup.s`.

```sh
arm-none-eabi-as -mcpu=cortex-m33 -mthumb -g startup.s -o build/startup.o
```

**Find the unresolved name.** `nm` lists symbols in that object. Look for `U stack_top`. `U` means undefined in this object, not an assembly error. The linker script will supply the value.

```sh
arm-none-eabi-nm build/startup.o
```

**Find the places that need values.** `readelf -r` lists relocations. In the relocation table for `.vectors`, look for the entries for `stack_top` and `reset`. Ignore the tables for debug information.

```sh
arm-none-eabi-readelf -r build/startup.o
```

### Translate the drawing into GNU ld

The script answers three questions. **What space can I use?** Each `MEMORY` entry gives a name, attributes and a start and length. `r`, `w` and `x` stand for read, write and execute; they help place otherwise unmatched sections. **What numbers do I need to name?** A symbol assignment ending in `;` computes a value. The assembly directive `.word stack_top` reserves the four bytes to hold that value; the assignment itself reserves none. **What goes in each interval?** Read a section rule from the inside out:

```text
*(.vectors)                         select input contributions
KEEP(*(.vectors))                   retain even if nothing calls them
.vectors : { KEEP(*(.vectors)) }    pack them into a named output section
                                 > CODE    choose its region
```

This is a reading aid, not four rules to type. We chose the same input and output spelling; the CPU knows neither. Hardware can consume a table that has no incoming code references, which is why removing “unused” bytes can be dangerous. Later the `.text` output also gathers `.rodata` (read-only constants). The ordering and any required alignment determine where the next contribution begins.

Create `layout.ld` next to `startup.s` and save the entire linker script below in it. The linker reads this file directly; do not assemble it. A linker script describes where input sections go. `MEMORY` gives regions names and bounds. `SECTIONS` collects pieces from the input objects. In `*(.text*)` the first star means any object, the second matches any suffix. `> CODE` selects the destination. `ENTRY` records a starting symbol in the ELF header; it does **not** populate the hardware reset vector.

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

`KEEP` protects the vector section if unused-section removal is enabled later. Region flags guide the linker; they do not configure hardware permissions.

### 1 · Link the object

```sh
arm-none-eabi-ld -T layout.ld -Map=build/lab.map build/startup.o -o build/lab.elf
```

`ld` reads `build/startup.o` and uses the script named by `-T`. `-o` names the linked ELF. `-Map` also writes a text report: open `build/lab.map` and search for `stack_top` and `.vectors` to see the addresses assigned by the linker.

**Decode the report.** Read the first unindented `.vectors` row as start and length. Beneath it the wildcard is a rule and an indented row with an object path is evidence that the rule matched. Look for `.text.reset` inside the `.text` total. If the total already includes the input, adding both would count the bytes twice. Compare the first instruction address with table start plus table size. If there is a gap, check for alignment padding before assuming a missing instruction.

### 2 · Inspect the linked ELF

```sh
arm-none-eabi-readelf -h -l build/lab.elf
```

`readelf -h` shows the ELF header. Compare `Type` with A1 and find `Entry point address`. `-l` (lowercase L) adds program headers: look for `LOAD` rows describing which parts of the file belong in memory.

```sh
arm-none-eabi-objdump -s -j .vectors build/lab.elf
```

`objdump -s` shows stored bytes. `-j .vectors` limits the dump to the reset pair. Skip the address on the left. Read the next eight bytes as two groups of four, low byte first within each group.

```sh
arm-none-eabi-objdump -d build/lab.elf
```

`objdump -d` decodes the executable code. Locate `<reset>:` and record the address on its left. Compare that address with the second vector word, not with the address of the vector table.

### 3 · Produce the file QEMU will load

```sh
arm-none-eabi-objcopy -O binary build/lab.elf build/lab.bin
```

`objcopy -O binary` (capital O) selects raw binary output. The first path is the input ELF; the second is the new image. Keep both: the ELF contains addresses and names for GDB, while QEMU needs to place the raw bytes at the right address.

```sh
wc -c build/lab.bin
```

`wc -c` prints the file size in bytes followed by its name. Expect a small image, not a prefix of zeroes extending to the address of CODE.

## Challenge · Move the stack without editing assembly

Record the two vector words as 32-bit numbers, decoding little-endian bytes. Predict which word changes if you halve only the RAM length. Edit only the RAM `LENGTH` in `layout.ld` and save. Repeat steps 1–3 above, starting at `arm-none-eabi-ld`, not the assembler. This reuses the **same object** and replaces the map, ELF and binary. Compare the new `.vectors` dump with your recorded words. Explain why the instruction address shown for reset is even while its vector value is odd. Restore `8K`, save and repeat steps 1–3. Check that the original vector words are back before A3.

## Change the boot contract

A different board reserves the first 256 bytes of its image for a header. Would changing just `ENTRY(reset)` move the vector table past the header?

**Check your reasoning.** No. An ELF-aware tool may read the entry field, but a flat file doesn't carry it. You need to know where the loader puts the bytes and where the core or earlier boot code expects the table. Only then can you choose section placement. Even moving a linked address does not automatically add a prefix to a flat file: `objcopy` starts at the lowest copied load address.

## Checkpoint

- [ ] I located the vectors at the start of CODE and decoded the restored initial MSP as 0x30002000.
- [ ] The linked ELF is executable, stack_top is resolved, and the raw image is small. I can distinguish the ELF entry field from the two reset words.

**If stuck.** A missing section usually means a spelling mismatch. Compare the input section names with the patterns in the script. Check the map before changing any addresses.

**Sources.** [QEMU board definition](https://github.com/qemu/qemu/blob/master/hw/arm/mps2-tz.c), [memory aliases](https://github.com/qemu/qemu/blob/master/hw/arm/armsse.c), [GNU linker scripts](https://sourceware.org/binutils/docs/ld/Scripts.html).

> **For a tutor** — Compare the two vector words, the link map and reset’s disassembly address. Help me isolate one mismatch without rewriting my script.
