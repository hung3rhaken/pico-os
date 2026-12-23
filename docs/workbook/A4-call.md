# A4 · Cross from assembly into C

**Starting point.** A3’s working reset and park loop. Keep the vector pair. This time add one file, `kernel.c`, and exactly one object to the link. No standard library or global state yet.

## What a function call promises

An application binary interface (ABI) is the agreement separately compiled code uses to cooperate. For our simple 32-bit integer call, r0 and r1 carry the first two arguments and r0 carries the result. `bl name` branches and writes the return address into lr. A leaf function (one that calls no other function) can return with `bx lr`. If it calls again, that call overwrites lr, so the caller may need to save its own return address first.

The stack is scratch memory shared by this chain of calls. On entry from assembly keep SP aligned to 8 bytes. As an example, `push {r4, lr}` reduces SP by eight and saves two registers; `pop {r4, pc}` restores r4 and branches to the saved return address. Let the compiler choose its own sequence. A function may use no stack at all. Don’t trust r0–r3 to retain old values across a call.

## Worked example · Inspect without calling

Type this temporary example in `kernel.c`. `unsigned` here is a 32-bit unsigned integer. The function needs no headers, OS or heap.

```c
unsigned twice(unsigned value) {
    return value + value;
}
```

```sh
arm-none-eabi-gcc -mcpu=cortex-m33 -mthumb -mfloat-abi=soft -ffreestanding -fno-stack-protector -Og -g -c kernel.c -o build/kernel.o
arm-none-eabi-objdump -dr build/kernel.o
arm-none-eabi-nm -u build/kernel.o
```

`-c` stops before linking. `-ffreestanding` tells GCC not to assume a hosted application starting at main. It does not magically supply runtime helpers. `-fno-stack-protector` avoids a dependency on a stack-checking runtime in this small lab. `-Og` optimizes with debugging in mind. We use a software floating-point ABI consistently here; the later Pico build selects its own. `nm -u` lists unresolved names. Read the disassembly: an add or a shift can both implement doubling.

## Challenge · Make a real call

Replace the example with `unsigned combine(unsigned a, unsigned b)` returning three times a plus b. From reset, pass 6 and 4, call the C function once and park immediately on return. Do not put the expected result in assembly. Keep both inputs small. Do not add a C main, library, startup files or a C wrapper.

Reassemble startup as in A2 and compile the changed C file with the command above. Compare `arm-none-eabi-nm build/startup.o build/kernel.o` before linking. Look for an undefined name in one object and a definition in the other.

```sh
arm-none-eabi-ld -T layout.ld -Map=build/lab.map build/startup.o build/kernel.o -o build/lab.elf
arm-none-eabi-objcopy -O binary build/lab.elf build/lab.bin
arm-none-eabi-objdump -d build/lab.elf
```

Start a fresh A3 session. After the A3 reset and register refresh, check SP and PC, then set instruction-address breakpoints so GDB does not skip a compiler prologue. A breakpoint stops **before** the instruction executes.

```gdb
break *combine
break *park
continue
info registers r0 r1 lr sp pc
x/i $pc
continue
info registers r0 sp pc
```

## Checkpoint

- [ ] At C entry I observed both arguments and a return address pointing back into startup after accounting for the Thumb bit.
- [ ] At park I observed 22 in r0 and the same SP as at call entry. I can point to the instruction that returned.
- [ ] Changing only the second argument changes the observation by the same amount. Both objects have a purpose.

**If stuck.** Undefined reference: compare names and link inputs. Unexpected result: check registers at function entry before blaming the C expression. `break *park` requires your assembly label to still be named park.

**Reference.** [Arm procedure call standard, AAPCS32](https://github.com/ARM-software/abi-aa/blob/main/aapcs32/aapcs32.rst), especially core registers and stack constraints.

> **For a tutor** — Help me trace r0, r1, lr and sp on either side of one call. Explain the ABI separately from the instructions my compiler selected.
