# A3 · Catch the first instruction

**Starting point.** A2’s matching `build/lab.bin` and `build/lab.elf`, restored 8K RAM, QEMU and Arm-capable GDB. Run both terminals from `lab/`. The goal is to observe a change with no display driver and no print calls.

## A computer with a pause button

In terminal 1, start the machine. `-M` selects the board, `-kernel` loads our flat image, `-nographic` keeps the session in the terminal. `-S` stops the CPU before its first instruction. `-gdb` opens a debugger connection on your own machine. No output is expected: the program never writes to a console.

```sh
qemu-system-arm -M mps2-an505 -nographic -kernel build/lab.bin -S -gdb tcp:127.0.0.1:1234
```

In terminal 2, open the **ELF**. GDB uses its addresses and names, not its bytes to boot the machine. QEMU already loaded the binary. Mixing builds can show convincing but incorrect source lines.

```sh
arm-none-eabi-gdb -q build/lab.elf
```

At the GDB prompt, enter one command at a time. Pause after this block. Compare the vector words with your A2 predictions before running any instruction.

```gdb
target remote 127.0.0.1:1234
monitor system_reset
maintenance flush register-cache
x/2wx 0x10000000
info registers sp pc r0
x/2i $pc
```

Why reset a stopped machine? In a test with QEMU 11.2.0 on AN505, the raw image was visible in memory but SP and PC were both zero on first connection. `monitor system_reset` asks QEMU to reset with the image in place. GDB can still display its old register snapshot, so `maintenance flush register-cache` tells it to read the registers again. Neither command writes your predicted values into the registers. Use this connection sequence in A4–A6 too.

**Before stepping:** SP should be 0x30002000 and PC should point to reset (0x10000008 in the unmodified A2 example). If either is zero, stop here and repeat the reset and refresh. Stepping from an invalid PC can lock up this minimal image.

`x` examines memory. `2wx` requests two words in hexadecimal; `2i` decodes two instructions. `$pc` is the program counter, the address of the next instruction here. `sp` points to the current stack top. Compare **the contents** of address `0x10000004` with PC after masking off bit zero. Don't assume any particular starting value for r0.

```gdb
stepi
info registers r0 pc
x/i $pc
stepi
info registers r0 pc
```

`stepi` executes exactly one machine instruction. It need not advance by four bytes: Thumb has both 16-bit and 32-bit instructions. And a branch can change PC to an entirely different address, including its own. `continue` runs until a breakpoint or interruption; use Ctrl-C in GDB to regain control. For a fresh reset, quit GDB, confirm disconnection if asked, then exit QEMU with Ctrl-A followed by X if still running. Rebuild, restart both commands and reconnect. Do not rely on reconnecting alone to reset the CPU.

## Challenge · Prove that the loop is alive

Replace the single move in reset with a short sequence that puts 12 in r0, then adds 5 to it once. Keep the final self-branch. Before rebuilding, write a table with one row per step, including two executions of the branch. Columns: instruction about to run, predicted r0 afterward, actual r0 afterward, actual PC afterward. Reassemble, relink, regenerate the binary and start a fresh machine. Do not use GDB to set r0.

## Checkpoint

- [ ] Before stepping, the vector words match the ELF, SP matches the first word and PC names reset.
- [ ] I observed the intermediate value and then 17. Two more steps leave PC at the same branch address.
- [ ] I can explain why silence in terminal 1 is expected, and why unchanged PC alone would not prove the core is executing.

**If stuck.** Connection refused: check terminal 1 and the port. Wrong words: check working directories and the binary timestamp. Correct words but invalid PC after reset and refresh: inspect the Thumb marker and table position. If you see a lockup, restart from reset and find the last valid instruction rather than adding print code.

**Reference.** [QEMU’s GDB stub](https://www.qemu.org/docs/master/system/gdb.html) and [GDB memory examination](https://sourceware.org/gdb/current/onlinedocs/gdb.html/Memory.html).

> **For a tutor** — I have a stopped AN505 target. Ask for the two vector words, PC, SP and the next decoded instruction. Distinguish what I loaded from what I executed.
