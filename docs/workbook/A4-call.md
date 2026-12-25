# A4 · Cross from assembly into C

**Starting point.** A3’s working reset and park loop. Keep the vector pair. This time add one file, `kernel.c`, and exactly one object to the link. No standard library or global state yet.

## Which value belongs to the caller?

Look at A3's arithmetic instruction. A destination operand tells you **where this instruction writes**. It does not tell a separately compiled caller where to look for an answer. If your version used `adds r1, r0, #5`, r0 still held 12 and r1 held 17. A3's r0-only inspection wouldn't show the sum. You can inspect both with `info registers r0 r1`. The A3 exercise asked for an in-place update; neither version returned to anyone.

Now imagine changing the compiler while keeping the assembly caller. It would be unreasonable to inspect every temporary chosen by the new compiler and rewrite the caller. Instead we agree on the machine state at two instants: entry and return. What happens between them can vary.

## What a function call promises

An application binary interface (ABI) is the agreement separately compiled code uses to cooperate. For our simple 32-bit integer call, r0 and r1 carry the first two arguments and r0 carries the result. `bl name` branches and writes the return address into lr. A leaf function (one that calls no other function) can return with `bx lr`. If it calls again, that call overwrites lr, so the caller may need to save its own return address first.

The stack is scratch memory shared by this chain of calls. On entry from assembly keep SP aligned to 8 bytes. As an example, `push {r4, lr}` reduces SP by eight and saves two registers; `pop {r4, pc}` restores r4 and branches to the saved return address. Let the compiler choose its own sequence. A function may use no stack at all. Don’t trust r0–r3 to retain old values across a call.

### Follow a call through memory

Here is an invented call to a function that doubles 9. Treat the addresses as a worked trace, not offsets to put in source.

| Moment | PC | r0 | lr | SP |
|---|---|---|---|---|
| About to execute a four-byte `bl twice` | `0x10000020` | 9 | Old value | `0x30002000` |
| First instruction of `twice` | `0x10000040` | 9 | `0x10000025` | `0x30002000` |
| Just before `bx lr` in this leaf | Address of return instruction | 18 | `0x10000025` | `0x30002000` |
| Back at caller | `0x10000024` | 18 | Not needed by caller here | `0x30002000` |

Add four to the call site for the next instruction, then set the low bit for a Thumb return address. The branch back consumes that bit as state information. The branch with link did **not** push anything. Suppose instead that the callee needs r4 as scratch and calls a helper. r4 belongs to the group it must preserve for its caller. With `push {r4, lr}`, SP becomes `0x30001ff8`, old r4 goes there and saved lr goes at `0x30001ffc`. Now a second `bl` can overwrite lr safely. Restoring those words into r4 and PC returns to the original caller and moves SP back. Saving two words also maintains eight-byte alignment before the nested call.

**What if you used `b twice` instead?** It transfers control without setting lr. That can be intentional when forwarding an existing return address, but reset has no ordinary caller. The callee would have no reason to return to the instruction after the branch.

### What the C source promises

Read `unsigned twice(unsigned value)` from the name outward. One argument is passed **by value**: changing the parameter does not change the caller's original C object. The first `unsigned` names the result type. `return` supplies a value and ends this call. The compiler must implement the observable result, not a literal transcription of the expression. On this target unsigned arithmetic wraps modulo 2³²; doubling `0x80000000` gives zero. Don't generalize this to overflowing a signed C integer, which has undefined behavior.

## Worked example · Inspect without calling

Stop GDB and QEMU as in A3. Create `kernel.c` beside `startup.s` in `lab/`. Save the C block below in it, then run the shell block from `lab/`. It creates and inspects `build/kernel.o` without changing the boot image. `unsigned` here is a 32-bit unsigned integer. The function needs no headers, OS or heap.

```c
unsigned twice(unsigned value) {
    return value + value;
}
```

**Compile only.** Run GCC from `lab/`. `-c` produces an object without linking. `-o` names it.

```sh
arm-none-eabi-gcc -mcpu=cortex-m33 -mthumb -mfloat-abi=soft -ffreestanding -fno-stack-protector -Og -g -c kernel.c -o build/kernel.o
```

**Target options.** `-mcpu=cortex-m33 -mthumb` selects the same processor and instruction set as the assembler. `-mfloat-abi=soft` selects the software floating-point convention for this lab, not necessarily the later Pico build.

**Runtime and debugging options.** `-ffreestanding` tells GCC not to assume a hosted application starting at `main`. It does not supply runtime helpers. `-fno-stack-protector` avoids a stack-checking runtime dependency. `-Og` optimizes for debugging and `-g` records debug information.

**Inspect the generated instructions.** `objdump -dr` shows disassembly and any associated relocations. Find `twice`: an addition or a shift can both implement doubling.

```sh
arm-none-eabi-objdump -dr build/kernel.o
```

**Check for missing definitions.** `nm -u` lists only undefined symbols. No output is normal for this example.

```sh
arm-none-eabi-nm -u build/kernel.o
```

### Read a two-argument C expression

Compare `unsigned area(unsigned width, unsigned height)` with the one-parameter example. Each parameter has its own type. Inside the braces, `return width * height;` multiplies the two values. In an expression `*` binds more tightly than `+`; `2 * (width + height)` deliberately adds first. Parentheses are useful documentation even where precedence is enough. An ordinary call is spelled `area(3, 5)` in C. The assembly caller instead has to do what a C compiler normally does: arrange those values according to the ABI and select an instruction that leaves a return route.

The assembler can emit a branch to a function in another file with just its name. It cannot infer the parameter list from the name or check it against the C definition. Keep the C signature beside the register sketch. To tell which side is wrong, check inputs **before any instructions in the callee** can reuse the argument registers.

## Challenge · Make a real call

In `kernel.c`, replace `twice` with `unsigned combine(unsigned a, unsigned b)` returning three times a plus b. In `startup.s`, replace A3’s arithmetic between `reset:` and `park:`. From reset, pass 6 and 4, call the C function once and park immediately on return. Do not put the expected result in assembly. Keep both inputs small. Do not add a C main, library, startup files or a C wrapper.

Save both files. Run A2’s assembler command for `startup.s` and the GCC command above for `kernel.c`. Use the two-object link below instead of A2’s one-object link. Compare `arm-none-eabi-nm build/startup.o build/kernel.o` before linking. Look for an undefined name in one object and a definition in the other.

**Link both objects.** Check that both filenames appear before `-o`. The ELF and map replace the single-object versions from A3.

```sh
arm-none-eabi-ld -T layout.ld -Map=build/lab.map build/startup.o build/kernel.o -o build/lab.elf
```

**Refresh the boot image.** `objcopy` converts the new ELF to raw bytes. Skipping this step leaves QEMU with the old program.

```sh
arm-none-eabi-objcopy -O binary build/lab.elf build/lab.bin
```

**Check the linked instructions.** In the `objdump -d` listing find the call, the first instruction of `combine` and the instruction at `park`.

```sh
arm-none-eabi-objdump -d build/lab.elf
```

Start a fresh A3 session. After the A3 reset and register refresh, check SP and PC, then set instruction-address breakpoints so GDB does not skip a compiler prologue. A breakpoint stops **before** the instruction executes.

**At C entry.** Each `break *` sets a stop at an exact address. The first `continue` runs to `combine`. Record the arguments, return address and stack pointer. `x/i $pc` shows the first C-generated instruction before it runs.

```gdb
break *combine
break *park
continue
info registers r0 r1 lr sp pc
x/i $pc
```

**After the return.** The second `continue` runs to `park`. Compare r0 and SP with your predictions.

```gdb
continue
info registers r0 sp pc
```

**Repeat.** After the first run, repeat with only the second argument changed in `startup.s`. Reassemble, link, convert and restart for each run. Restore the argument to 4 and rebuild before A5.

## Port the call, not the instruction list

Suppose a new optimization level eliminates all stack traffic and replaces a multiply with shifts and adds. Which observations should remain in your test? What if the implementation instead calls a helper?

**Check your reasoning.** At the public boundary check the input registers, a usable return address, aligned SP, the specified result and restored SP and preserved registers. Don't require a particular temporary, a particular instruction count or the same numerical code addresses across builds. A helper makes saving the return route important, but the caller still gets the same contract. This is also why lesson 06 can change the language on one side of a call.

## Checkpoint

- [ ] At C entry I observed both arguments and a return address pointing back into startup after accounting for the Thumb bit.
- [ ] At park I observed 22 in r0 and the same SP as at call entry. I can point to the instruction that returned.
- [ ] Changing only the second argument changes the observation by the same amount. Both objects have a purpose.

**If stuck.** Undefined reference: compare names and link inputs. Unexpected result: check registers at function entry before blaming the C expression. `break *park` requires your assembly label to still be named park.

**Reference.** [Arm procedure call standard, AAPCS32](https://github.com/ARM-software/abi-aa/blob/main/aapcs32/aapcs32.rst), especially core registers and stack constraints.

> **For a tutor** — Help me trace r0, r1, lr and sp on either side of one call. Explain the ABI separately from the instructions my compiler selected.
