# A1 · Turn instructions into bytes

**Starting point.** A0’s lab directory and Arm GNU tools. No boot code yet. Our question is what one source file contributes before any other code exists.

## From a number to a field of bits

A bit has two possible values. Four bits have 16 combinations, so each hexadecimal digit records exactly four bits. Write `0x2d` as `0010 1101`: the left digit contributes 2 × 16, the right adds 13. That's 45 in decimal. Two hex digits make a byte; four bytes make a 32-bit word on our target. Memory addresses count **bytes**, so a word starting at address 8 occupies 8, 9, 10 and 11. The next free address is 12.

A bit pattern doesn't say what it means. The bytes `09 20` might be two unsigned bytes, one little-endian number `0x2009`, or part of an instruction stream. Decoding as Thumb code requires knowing both the instruction set and where to start reading. In this lesson the assembler marks a section as code and the disassembler reads that description. The core itself will follow an instruction address, not a file label.

## Read three instructions

A register is a small storage location inside the processor. The general-purpose registers we use here hold 32 bits each. An immediate is a number encoded in an instruction, written with `#`. In GNU Arm syntax the destination comes first.

**Create the source file.** In your editor, create a new plain-text file named `probe.s` directly inside the `lab/` directory you created in A0 (not inside `build/`). Type or paste the code below into it and save it. The `.s` extension identifies assembly source. You supply this file; no tool generates it. This worked example is for inspection only; we will not boot it.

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

**What the assembler reads.** Lines starting with a dot are directives, not CPU instructions. `.syntax unified` selects the notation and `.thumb` selects Thumb instruction encoding.

`.section .text.probe, "ax", %progbits` puts the following bytes in a named section. `a` means the section is meant to occupy memory, `x` marks executable code and `%progbits` means the section holds actual bytes.

`.global probe` makes the name visible to other objects. `.thumb_func` marks the following label as a Thumb function. `probe:` gives a name to the current position; the label itself takes up no bytes.

`movs` writes 9 into r0. `adds` reads r0 and writes the sum to r1, leaving r0 intact. The suffix `s` also updates condition flags, including Z for a zero result. `bx lr` branches to the address in the link register, normally set by a caller. Right now there is no caller. Assembling does not execute this, and starting directly at this function would not supply a valid return.

### Work out one encoding before asking the tool

For the narrow Thumb form of `movs` used here, read the 16 bits from most significant to least significant as three fields. This is one encoding, not the template for every instruction.

```text
operation   destination   immediate
00100       000           00001001
0010 0000 0000 1001  →  0x2009  →  bytes 09 20
```

The operation bits choose the immediate move. Three register bits allow eight choices (r0–r7); eight immediate bits represent 0–255. The destination is zero for r0. The value 9 is eight plus one. Group the bits in fours to obtain hex, then store the low byte first. Try replacing **only** the destination with r2 on paper. Would the first stored byte change?

**Check your reasoning.** `010` in the register field gives `0x2209`, stored as `09 22`. A change to a register name can change a byte that looks like it contains the operation. For a value of 256 the immediate field alone cannot work; another encoding, a sequence or a diagnostic is needed. A 32-bit register does not imply room for a 32-bit literal in every instruction.

Now ignore encoding and trace **execution** on paper. After the move r0 is 9; we know nothing yet about r1. After the add r0 is still 9 and r1 is 12. Z is clear because the result is nonzero. A flag is a one-bit record of a property of a result, available to later instructions. Nothing here says what address lr contains; stop the trace before guessing a return destination.

## Ask the object what it contains

Run the commands below in your shell from `lab/`. First run `ls -d probe.s build`. You should see both names. If either is missing, check `pwd` and the file location before continuing.

### 1 · Assemble the source

```sh
arm-none-eabi-as -mcpu=cortex-m33 -mthumb -g probe.s -o build/probe.o
```

**What it does.** `arm-none-eabi-as` reads `probe.s`. `-mcpu=cortex-m33` selects the processor, `-mthumb` selects Thumb instructions and `-g` adds debugging information. `-o build/probe.o` names the output file.

**What to expect.** Success is usually silent. The result is a file, not a running program. All the remaining commands in this section read that file without changing it.

### 2 · Identify the file and find the code

```sh
arm-none-eabi-readelf -h -S build/probe.o
```

**`readelf -h` → ELF Header.** ELF is a file format that can hold several kinds of files. Find `Type: REL (Relocatable file)`. That means the linker can still place the sections at their final addresses. `Machine: ARM` identifies the target, not your host.

**`readelf -S` → Section Headers.** In this second table, find the row named `.text.probe`, not `.text`. Read across to `Size`: `000006` is hexadecimal for six bytes of code. `Off` is where those bytes start inside the ELF file, not where the CPU will execute them.

### 3 · Find the name you defined

```sh
arm-none-eabi-nm build/probe.o
```

**Example output:** `00000000 T probe`

`nm` lists symbols: names associated with locations. Read this row from right to left. `probe` is the label you wrote. Uppercase `T` marks a global code symbol. `00000000` means the label is at the start of its section, not necessarily address zero on a board.

### 4 · Decode the instructions

```sh
arm-none-eabi-objdump -dr build/probe.o
```

`objdump -dr` combines two options. `-d` disassembles code: it translates machine bytes back into readable instructions. `-r` also shows any relocations in that listing, places where the linker needs to fill in a value. None are expected for these three instructions.

**Example output from `objdump`** (read this, don’t type it):

```text
0:  2009    movs r0, #9
2:  1cc1    adds r1, r0, #3
4:  4770    bx   lr
```

Read the first row as three fields. `0:` is the byte offset from the start of `.text.probe`. `2009` is the instruction encoded as a 16-bit hexadecimal number. `movs r0, #9` is its meaning in assembly. The next row starts at offset `2` because the first instruction occupies two bytes.

### 5 · See those same bytes in storage order

```sh
arm-none-eabi-objdump -s -j .text.probe build/probe.o
```

`-s` displays raw contents instead of decoding instructions. `-j .text.probe` selects just your code section. The lowercase `-s` here is different from the uppercase `-S` you gave `readelf`.

**Example output:** `0000 0920c11c 7047` (the printable characters to the right are omitted).

Skip the leading offset `0000`. Read the rest two hex digits at a time: `09 20 c1 1c 70 47`. The first pair of bytes, `09 20`, represents the instruction `0x2009` above. This is **little-endian** storage: the low byte of that 16-bit value comes first. The CPU still hasn’t executed anything.

## Challenge · Make one controlled change

Keep the same three instructions and registers. Change only the immediate in the addition so r1 would hold 15. Before rebuilding, write down r0, r1 and Z after the addition and predict which instruction bytes will differ. Save your change in `probe.s`. Do not repeat the original assembler command: that would overwrite your baseline.

**Build and check the second object.** Only the output path after `-o` changes in the assembler command. In the `readelf` output, compare `Type` with step 2.

```sh
arm-none-eabi-as -mcpu=cortex-m33 -mthumb -g probe.s -o build/changed.o
arm-none-eabi-readelf -h build/changed.o
```

**Compare bytes first.** `-s` prints one dump per file, baseline first. Ignore the filenames and compare the byte pairs at matching offsets. `-j` keeps debug information out of the comparison.

```sh
arm-none-eabi-objdump -s -j .text.probe build/probe.o build/changed.o
```

**Then compare instructions.** Here `-d` replaces `-s`. Match the changed bytes to a row using the offset on the left.

```sh
arm-none-eabi-objdump -d -j .text.probe build/probe.o build/changed.o
```

## Read a different instruction format

In this narrow three-operand `adds` encoding the fields are `0001110 | imm3 | Rn | Rd`, each of the last three fields occupying three bits. `Rn` is the source and `Rd` the destination. Split the original `0x1cc1` as `0001110 011 000 001`. The immediate straddles the way we group bits into hex digits, so don't search the dump for a literal byte `03`. Compare your two versions. Which field stayed fixed even though the arithmetic result changed?

**Take it further.** If the immediate were 8 instead, it would not fit three bits. Predict which later offsets might move if a wider encoding is used. You don't need to change your files. This is one reason the next lesson uses labels instead of counting instruction bytes by hand.

## Checkpoint

- [ ] Both files are relocatable. I can identify the changed instruction by offset and explain why the return instruction stayed the same.
- [ ] I can distinguish a prediction about r1 from an observation of r1. No target has executed yet.

**If stuck.** Check that the input path ends in .s, the output in .o, and that you used the Arm assembler, not your host’s `as`.

> **For a tutor** — Read one disassembly row with me. Ask which number is an address and which encodes the operation. Let me choose the immediate.
