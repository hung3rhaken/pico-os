# A5 · Make C’s initial values true

**Starting point.** A4’s two-object image. Keep the same arguments and park label. Do not let an ELF loader initialize variables for you: boot the raw binary as in A3.

## Who writes the five?

In A4 the arguments arrived in registers. Imagine adding a file-scope `unsigned bias = 5;` and later changing it to 9. On the next fresh start you want 5 again. Where could that 5 come from? A function that assigned 5 every time it read the variable would destroy the change to 9. An address chosen in RAM would tell you **where** to look, not **what** you would find.

C gives a file-scope object **static storage duration**: it exists for the whole run and has its initial value before ordinary application code uses it. For an unsigned object without an explicit initializer that value is zero. Contrast a local `unsigned x;` inside a function: it normally has automatic storage duration, and you must give it a value before reading it. Neither the name `.bss` nor a particular copy algorithm is part of the C rule. Our freestanding environment must make the rule true.

### Read the old map before changing anything

Open `build/lab.map` in `lab/`. Here is an abridged A4 link from this project, with spacing shortened. Keep the left edge: indentation distinguishes a total from a contribution.

```text
.text         0x10000008   0x12
 *(.text*)
 .text.reset  0x10000008    0xa  build/startup.o
              0x10000008         reset
 .text        0x10000012    0x8  build/kernel.o
              0x10000012         combine
.data         0x1000001a    0x0
.bss          0x1000001a    0x0
```

Read across: output name, first address, **size in bytes**. Under the wildcard, startup contributes ten bytes and C contributes eight. Hex `0xa + 0x8 = 0x12`, so the first unoccupied byte is `0x10000008 + 0x12 = 0x1000001a`. A symbol row names a position; don't add its address to the size. With the earlier eight vector bytes, this particular raw image is 26 bytes. Your compiler may choose different instructions.

**Pause.** Are two variables sharing that last address? Did the script put them in the wrong memory?

**Check your reasoning.** Both sizes are zero. Neither row claims a single byte. GNU ld can place input sections you didn't explicitly match (called **orphans**), including empty ones. Their names alone prove neither useful storage nor initialization. We need an explicit policy before real writable bytes arrive. Rows such as `.debug_info` at address zero are information for tools, not variables fighting the vectors for space.

## Design two views of one image

Assume the program image survives resets but working memory can contain anything. This models flash plus RAM, even though the lab uses SRAM for both. Lay out a template for the nonzero initial value near the instructions. Give the variable a separate, writable home. A thousand bytes initially zero need no thousand-byte template: knowing the extent and the rule “zero” is enough.

```text
Image, by load address:    [vectors][instructions][possible gap][05 00 00 00]
                                                               template
Working RAM at reset:      [63 00 00 00][4d 00 00 00]   example dirt: 99, 77
Working RAM at C entry:    [05 00 00 00][00 00 00 00]   wanted: 5, 0
                            bias         visits
```

The **VMA** (virtual memory address) is the address used when running. Here there is no virtual-memory translation. The **LMA** (load memory address) tells us where the section's initial bytes go in the load image. C's `&bias` points only to the working object. The template is not a second C variable. For code executed in place the two addresses coincide. For a section without payload there is nothing to fetch, even if a tool prints an LMA.

| Section | Contents | Startup responsibility |
|---|---|---|
| .text | Instructions | Execute in place |
| .rodata | Read-only constants, if emitted | Read in place, folded into .text by our script |
| .data | Initialized writable objects | Copy from image to working RAM |
| .bss | Zero-initialized writable objects | Clear working RAM; no initial payload in the file |

### Give the compiler something to place

Stop the A4 session. Work from `lab/`. In `kernel.c`, insert these declarations above `combine`, outside any function. Keep `startup.s` unchanged for the first test. `volatile` makes the accesses observable to the compiler, useful for this inspection; it is not a lock. Change combine so it adds both globals to its previous result, without modifying them.

```c
volatile unsigned bias = 5;
volatile unsigned visits;
```

## Describe the ranges, not their current sizes

### Derive the script from the job at reset

Imagine writing startup without knowing the variable names. To copy a strip of bytes you need a source, a destination and a length. To clear a strip you need only a destination and a length. Let the linker report **boundaries**, because only it sees every object's contribution and the padding between them. We can subtract the start from the first address past the strip to get its length. This is the same convention as a slice such as `[start, end)`: start included, end excluded.

Read these fragments as design choices before typing the assembled block:

| Need | GNU ld spelling | Consequence |
|---|---|---|
| Collect inputs rather than list variables | `.data : { *(.data*) }` | Left name creates one output section; inside, any object's `.data` and suffix variants such as `.data.bias` contribute bytes. |
| Put the working copy where stores belong | `> RAM` | Select the next suitable running address in RAM. References in the compiled function resolve here. |
| Keep the template next to the program | `AT> CODE` | Allocate the load image in CODE instead. Without a separate load placement, a far-away RAM load address can make a raw file span the gap between the regions. |
| Remember the source | `data_image = LOADADDR(.data);` | Ask for the output section's load address. Taking the current RAM position instead would copy the working bytes onto themselves. |
| Reserve a zero-filled destination | `.bss (NOLOAD)` and `> RAM` | Count space after the previous RAM allocation but supply no initial payload. Nothing in this directive runs a store. |
| Include older C object conventions | `*(COMMON)` | Collect tentative definitions left for the linker to allocate, if present. Modern GCC often emits ordinary `.bss` instead. |

### Walk the location counter

Inside an output section, `.` tracks the current position. Recording it as a symbol here makes a name for the corresponding address in the linked image. Assignment to a name doesn't move the position or allocate a word. Collecting bytes advances it. `ALIGN(4)` computes the next multiple of four, including the current position if already aligned. Only assigning the result back to `.` moves it.

Try a separate example: a section begins at `0x30000000`, collects three single-byte objects, then rounds up. The next free address went from `…00` to `…03` to `…04`. The last byte is padding, not a fourth object. The range includes it. If there are no inputs and the start is aligned, rounding twice still gives equal bounds. A store at the end could hit the first byte of a different object.

### Work a complete miniature link

Close the table above for a moment. Imagine a calibration block instead of C globals. Its four writable bytes must live in RAM. The image contains their factory settings. Invent three names for the working start, working end and template. Which name can you define **before** collecting the input? Which depends on how much the input contributes? Which cannot be obtained from the running position in RAM?

**Compare your design.** Here is one possible rule, for reading only. The output name is deliberately different from the input name. The start is recorded before the contribution, the end after it, and the load address belongs to the output section as a whole.

```ld
.settings : {
    first = .;
    *(.factory)
    limit = .;
} > RAM AT> CODE
template = LOADADDR(.settings);
```

Assume the next aligned free addresses are `0x30000010` in RAM and `0x10000040` in CODE, and the four bytes in `.factory` are `34 12 00 00`. Read it like a ledger:

| Moment in the link | Working position | What we learned |
|---|---|---|
| Enter `.settings` | `0x30000010` | `first` gets this value; no bytes allocated by the assignment |
| Collect four bytes | `0x30000014` | `limit` gets this value; `limit - first` is 4 |
| Inspect load placement | RAM range unchanged | `template` is `0x10000040`; next free image byte is `0x10000044` |

Now switch from **link time** to **execution time**. With the raw image loaded as in A3, an address expression for `template` yields `0x10000040`. Reading a little-endian word **at** that address yields `0x00001234`. Reading a word at `first` could yield something entirely different until startup runs. The script describes the two places; it never transfers control to the CPU.

Change the example on paper: append another four-byte contribution to `.factory` with the same alignment. Both first addresses stay put, the end moves by four and the next free image byte moves by four. A later section using RAM must now start later. That dependency is the reason to use linker symbols rather than copying constants from a successful map into assembly.

**Now edit** `layout.ld`. Insert this block **inside** `SECTIONS`, after the `.text` rule. Keep A2's regions and other rules. Read each group as “mark, collect, round, mark.” The leading alignment starts each range on a word boundary in this layout. We rely on aligned RAM origin and an aligned preceding end so `data_start` is the very start of `.data`.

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

## Test the layout before testing the code

Save the files. Predict which output row will have contents in the file but a different address in RAM, and which row should occupy RAM without contents. Don't predict the template address from A4: even the code that reads the globals takes space.

Use this build card from `lab/` for **each** version. The first run keeps A4 startup as a negative control: a version expected to fail the new requirement. Only C and the script changed, so the old assembly object would suffice; we regenerate both to keep the inputs unambiguous. Stop if a command fails.

**Assemble startup.s into startup.o.** In the second run, this is where instructions that refer to the new names become bytes and relocation records. The assembler still doesn't know where RAM is.

```sh
arm-none-eabi-as -mcpu=cortex-m33 -mthumb -g startup.s -o build/startup.o
```

**Compile kernel.c into kernel.o without linking.** The compiler can now request storage as well as generate instructions.

```sh
arm-none-eabi-gcc -mcpu=cortex-m33 -mthumb -mfloat-abi=soft -ffreestanding -fno-stack-protector -Og -g -c kernel.c -o build/kernel.o
```

**Pause at the object.** Ask `objdump -h` for section headers. Look for nonempty input sections for the globals and compare their sizes with the A4 map. No script has told the linker where these new bytes belong yet.

```sh
arm-none-eabi-objdump -h build/kernel.o
```

An initialized section should have a `CONTENTS` flag. A nonzero size without `CONTENTS` is useful too: the object asks for space but doesn't supply literal bytes. This is how a four-byte `visits` can require no four-byte string of zeroes in the file.

**Link both objects using layout.ld; write the ELF and map.** This is the first step that can match the C contributions with your placement rules and supply addresses to assembly.

```sh
arm-none-eabi-ld -T layout.ld -Map=build/lab.map build/startup.o build/kernel.o -o build/lab.elf
```

**Convert that ELF into the raw boot image.** This discards the symbol names and lays out payload by load address. QEMU won't read `layout.ld` to discover missing work.

```sh
arm-none-eabi-objcopy -O binary build/lab.elf build/lab.bin
```

**Check where the bytes live.** Repeat `objdump -h` on the linked ELF, not the object. Unlike `readelf -h`, which shows the file header, this lists sections. Compare the `.data` row’s VMA in RAM with its LMA in CODE.

```sh
arm-none-eabi-objdump -h build/lab.elf
```

**Check the boundaries.** `nm -n` sorts symbols by numeric address. Locate the start and end of each range and confirm the variables sit well below `stack_top`. The script does not reserve a guard against a growing stack.

```sh
arm-none-eabi-nm -n build/lab.elf
```

**Read one possible result** (illustration, not an expected fixed address). The important columns of `objdump -h` might look like this:

```text
Name    Size      VMA       LMA
.data   00000004  30000000  10000034
.bss    00000004  30000004  30000004
```

In this example `data_image` is `0x10000034`. Subtract the lowest load address `0x10000000`: the template begins at **file offset** `0x34`, not ELF file offset 0x34 and not RAM address 0x34. Use A2's `objdump -s` with `-j .data` on `build/lab.elf` to check for `05 00 00 00`. Its left column labels the **VMA**. For the raw file, `od -A x -t x1 build/lab.bin` prints hex offsets and individual bytes. Locate the same sequence by the **LMA difference**, not by searching for a five. In the actual map check `bias` against `data_start` and `visits` against `bss_start`; only this tiny fixture has one variable per range.

Reconcile three facts before booting: `data_end - data_start` equals the payload size here, the load range fits CODE, and the two working ranges fit RAM without overlapping. If `.data` ever has leading padding before `data_start`, its template would need the same offset from `LOADADDR(.data)`. If an end coincides with the next start, the ranges touch but share no bytes.

**What could still be broken?** All those checks can pass without a single byte being copied. Even the right sum could hide two wrong inputs. At C entry we will inspect the variables separately, then the return value.

## Learn the operations on a smaller example

```asm
    ldr r2, =bias
    ldr r3, [r2]
    adds r3, r3, #1
    str r3, [r2]
```

This illustration increments a **single** variable; don't paste it into startup. `=bias` asks the assembler to materialize an address. Brackets mean access memory at that address. The second line reads one 32-bit word and the fourth writes one. `ldrb` and `strb` transfer one byte instead. Match the pointer increment to the transfer width. For an address comparison `cmp r2, r3` sets flags like a subtraction without keeping the result; `blo label` branches if the first unsigned value was lower. `bhs` is the complementary unsigned condition. `b label` always branches.

### Trace one address and one value

Suppose `bias` lives at `0x30000000` and the word there is 5. After line one r2 holds `0x30000000`, not 5. The assembler might emit a load from a nearby constant table to obtain that address; `=` is shorthand, not a promise about the instruction encoding. Line two follows the address and makes r3 equal 5. Line three changes r3 to 6 while memory still contains 5. Only line four changes memory, to `06 00 00 00`. Neither bracketed instruction advances r2. A second store through the same address would overwrite the first.

**Practise a decision without moving data.** Suppose a cursor is `0x20` and a limit is `0x24`. After `cmp cursor, limit` (substitute register names), subtraction would borrow: the carry flag C is clear and `blo` would branch. At equality there is no borrow, C is set and Z is set. At `0x28` there is again no borrow but Z is clear. `bhs` takes both of the latter cases. Flags belong to the latest instruction that wrote them: an intervening `adds` can change the decision. For example, `adds r2, r2, #4` changes an address by four **bytes** and updates flags.

Before coding, draw the live registers for one transfer. Which hold addresses, which hold contents, and which values must still be available after the store? For a copy, the number of bytes consumed from the template must equal the number produced in RAM. For a clear, where does the stored value come from instead? Compare with the single-variable example; incrementing a value is different from advancing a cursor.

## Challenge · Implement the missing runtime

First run the baseline test below with A4’s startup and the new C and linker files. Predict `22 + 99 + 77 = 198` if neither range was repaired. Record the results and quit GDB and QEMU. Then edit `startup.s` at `reset:`, before the C arguments are prepared. Your task is to initialize both ranges using assembly. Treat each end label as **exclusive**. Handle empty sections and arbitrary lengths, not just these two objects. Do not hard-code addresses or initial values. A byte-at-a-time implementation is fine. `ldrb` reads one byte and zero-extends it into the register; `strb` writes just its low eight bits. If using words, verify alignment of the source as well as both destinations. Keep the original argument values 6 and 4.

Save your assembly and repeat the build card before the second run. Re-read the map: a longer reset path can move the template.

**Test procedure for both runs.** After each build, launch QEMU and GDB as in A3. On each fresh connection, run A3’s first GDB block including reset and register refresh. Stop **before any startup instruction** and deliberately dirty the variables. These are GDB commands, not firmware:

**Before startup.** In GDB's C expression syntax, `&` asks for an address. `x/wx` reads one 32-bit word in hexadecimal at the image address. Record it. The two `set variable` commands write test values to working RAM, not the image.

```gdb
x/wx &data_image
set variable bias = 99
set variable visits = 77
```

**At C entry.** Set a breakpoint and run to it. The two `print` commands show the working values. Compare the final `x/wx` with your first image reading.

```gdb
break *combine
continue
print bias
print visits
x/wx &data_image
```

**After the return.** Run to `park` and read r0. From the A4 signature you can also check `info registers r0 r1` at C entry first: startup scratch work must not leak into the arguments. This is the function result, not a reading of either variable.

```gdb
break *park
continue
info registers r0
```

Quit both programs before editing or rebuilding. Restore the files and rebuild after each checkpoint variation.

If GDB lacks type information for a linker symbol, use its numeric address from nm with `x/wx`. The two test writes target working RAM only. Fresh emulator memory may happen to be zero; without the deliberate writes a missing clear loop could appear correct.

### Interpret a failure before editing again

If the template reads 5 and RAM reads 99, inspect the first write to the destination. Restart, inject dirt and use A3's `x/i $pc`, `stepi` and `info registers` around one load and store. Use `x/4bx &bias` to see **four individual bytes** rather than one combined word. A write to the template suggests reversed roles. Correct first bytes but damage to the next range suggests a width or stopping error. Check both memory and the argument registers before blaming C.

For the empty-range trial, keep the script symbols. Remove one declaration and its use in C, rebuild and verify equal bounds with `nm`. Skip references to that variable, including the image read if `.data` is empty. A passing result alone might hide a stray store immediately overwritten by the next loop. Step across the empty-range decision and check that it issues **no store**. Restore both variables and rebuild for A6.

## Beyond this board · Change the loader

Suppose a different loader already installs the initial bytes directly at the working addresses and zeros the rest before handing over control. Would the same startup be necessary? What if a reset bypasses that loader?

**Check your reasoning.** C requires the same initial state in both cases. The first path can delegate the work; copying from a template the new loader never installed could even corrupt good state. The second path needs its own way to establish the values. On an unfamiliar target, draw the memory **at handoff**, then compare it with what the first C instruction is entitled to assume.

## Checkpoint

- [ ] With initialization omitted I saw the injected values. With startup in place I saw 5 and 0 at C entry, and 27 in r0 at park.
- [ ] I changed the initializer to 11, rebuilt, and observed the new value without editing assembly. I restored 5.
- [ ] I tested an empty range by temporarily removing that global and its use, skipping its GDB commands. The other range still initialized. I restored the fixture.

**If stuck.** If the binary becomes enormous, inspect the load address of .data before launching it. If the last word changes unexpectedly, inspect the address of the last store versus the exclusive end. A fault before C is evidence about startup, not about the arithmetic.

> **For a tutor** — Ask for section addresses, one load/store trace and the first unexpected value. Help me reason about a range without providing either loop.
