# A5 · Make C’s initial values true

**Starting point.** A4’s two-object image. Keep the same arguments and park label. Do not let an ELF loader initialize variables for you: boot the raw binary as in A3.

## A variable can have two addresses

Imagine a saved game on disk and a working copy in memory. An initialized writable global needs initial bytes in the image and a home where the CPU can modify it. The linker calls these the **load memory address** (LMA) and **virtual memory address** (VMA, the address used while running). Here virtual does not imply an MMU. We model a read-only image in QEMU SRAM so we can learn the same copy operation later used with flash.

| Section | Contents | Startup responsibility |
|---|---|---|
| .text | Instructions | Execute in place |
| .rodata | Read-only constants, if emitted | Read in place, folded into .text by our script |
| .data | Initialized writable objects | Copy from image to working RAM |
| .bss | Zero-initialized writable objects | Clear working RAM; no initial payload in the file |

Add these file-scope objects to `kernel.c`. `volatile` makes the accesses observable to the compiler, useful for this inspection; it is not a lock. Change combine so it adds both globals to its previous result, without modifying them.

```c
volatile unsigned bias = 5;
volatile unsigned visits;
```

## Describe the ranges, not their current sizes

Insert these output sections inside `SECTIONS` after the existing text rule. The dot is the linker’s current address. These assignments export **addresses**, not variables containing the addresses. `AT> CODE` keeps the initial bytes near the code in the flat binary, while references to bias use RAM. `NOLOAD` reserves space without asking for initial file bytes.

```ld
.data : {
    . = ALIGN(4);
    data_start = .;
    *(.data*)
    . = ALIGN(4);
    data_end = .;
} > RAM AT> CODE
data_image = LOADADDR(.data);
.bss (NOLOAD) : {
    . = ALIGN(4);
    bss_start = .;
    *(.bss*) *(COMMON)
    . = ALIGN(4);
    bss_end = .;
} > RAM
```

Rebuild both objects, link and convert as before. Use `arm-none-eabi-objdump -h build/lab.elf` to compare VMA and LMA and `arm-none-eabi-nm -n build/lab.elf` to sort names by address. Confirm the variables sit well below stack_top. The script does not reserve a guard against a growing stack.

## Learn the operations on a smaller example

```asm
    ldr r2, =bias
    ldr r3, [r2]
    adds r3, r3, #1
    str r3, [r2]
```

This illustration increments a **single** variable; don't paste it into startup. `=bias` asks the assembler to materialize an address. Brackets mean access memory at that address. The second line reads one 32-bit word and the fourth writes one. `ldrb` and `strb` transfer one byte instead. Match the pointer increment to the transfer width. For an address comparison `cmp r2, r3` sets flags like a subtraction without keeping the result; `blo label` branches if the first unsigned value was lower. `bhs` is the complementary unsigned condition. `b label` always branches.

## Challenge · Implement the missing runtime

Before preparing the C arguments in reset, initialize both ranges using assembly. Treat each end label as **exclusive**. Handle empty sections and arbitrary lengths, not just these two objects. Do not hard-code addresses or initial values. A byte-at-a-time implementation is fine. If using words, verify alignment of the source as well as both destinations. Keep the original argument values 6 and 4.

Test the previous startup first, then your new one. On each fresh connection, run A3’s first GDB block including reset and register refresh. Stop **before any startup instruction** and deliberately dirty the variables. These are GDB commands, not firmware:

```gdb
x/wx &data_image
set variable bias = 99
set variable visits = 77
break *combine
continue
print bias
print visits
x/wx &data_image
```

If GDB lacks type information for a linker symbol, use its numeric address from nm with `x/wx`. The two test writes target working RAM only. Fresh emulator memory may happen to be zero; without the deliberate writes a missing clear loop could appear correct.

## Checkpoint

- [ ] With initialization omitted I saw the injected values. With startup in place I saw 5 and 0 at C entry, and 27 in r0 at park.
- [ ] I changed the initializer to 11, rebuilt, and observed the new value without editing assembly. I restored 5.
- [ ] I tested an empty range by temporarily removing that global and its use, skipping its GDB commands. The other range still initialized. I restored the fixture.

**If stuck.** If the binary becomes enormous, inspect the load address of .data before launching it. If the last word changes unexpectedly, inspect the address of the last store versus the exclusive end. A fault before C is evidence about startup, not about the arithmetic.

> **For a tutor** — Ask for section addresses, one load/store trace and the first unexpected value. Help me reason about a range without providing either loop.
