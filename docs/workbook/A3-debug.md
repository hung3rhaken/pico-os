# A3 · Catch the first instruction

**Starting point.** A2’s matching `build/lab.bin` and `build/lab.elf`, restored 8K RAM, QEMU and Arm-capable GDB. Run both terminals from `lab/`. The goal is to observe a change with no display driver and no print calls.

## What does “stopped” mean?

Separate three descriptions. The **file** says which bytes should be present. The **target** has memory and live registers. The **debugger** associates addresses with names from the ELF and can cache its last view of the registers. A stopped target is not an empty target: a reset can already have supplied SP and PC without executing the instruction at PC.

Imagine a cursor pointing at the next instruction. For these stops GDB's PC is that address. The core fetches the instruction there, decodes its operation and operands, then produces a new state. Ordinary sequential execution advances to the following instruction; a taken branch selects another address. This is a useful model for stepping, not a timing diagram of the processor's internal stages.

| Stop in an illustrative trace | Next instruction | What is already true? |
|---|---|---|
| PC = `0x10000008` | `movs r2, #6` | r2 is not determined by the instruction we haven't run |
| PC = `0x1000000a` | `b here`, where `here` names this branch | r2 = 6 after the two-byte move |
| PC = `0x1000000a` after one more step | Same branch | No register in this little trace distinguishes these last two stops |

The last two snapshots could also come from inspecting a paused machine twice. The crucial evidence is **what you asked it to do between samples**. A step request that completes at the decoded branch target tests something a second memory read cannot.

### Design the observation

To check placement, read memory. To check reset, compare two registers with that memory. To check an instruction, record state on both sides of one step. If the first comparison fails, the later ones no longer isolate what you meant to test. That's why we'll use two programs and stop before running freely.

## A computer with a pause button

Open two shell terminals. In each, run `cd lab` from the checkout root, repeat A0’s PATH setup if needed, and run `ls -l build/lab.bin build/lab.elf`. Both terminals should see the same two A2 files. Leave terminal 1 running while you work in terminal 2.

In terminal 1, start the machine. `-M` selects the board, `-kernel` loads our flat image, `-nographic` keeps the session in the terminal. `-S` stops the CPU before its first instruction. `-gdb` opens a debugger connection on your own machine. No output is expected: the program never writes to a console.

```sh
qemu-system-arm -M mps2-an505 -nographic -kernel build/lab.bin -S -gdb tcp:127.0.0.1:1234
```

In terminal 2, start GDB with the **ELF**. `-q` skips the banner. Wait for `(gdb)` before entering debugger commands. GDB uses its addresses and names, not its bytes to boot the machine. QEMU already loaded the binary. Mixing builds can show convincing but incorrect source lines.

```sh
arm-none-eabi-gdb -q build/lab.elf
```

**Read GDB's shorthand.** `127.0.0.1` means this host, not a target memory address. `1234` names a listening port; both programs must agree. In `x/2wx ADDRESS` the leading `x` means examine, `2` is a count, `w` is a four-byte unit and the last `x` requests hexadecimal. Replace `w` with `b` for bytes; `i` asks for decoded instructions of their actual widths. A dollar sign in `$pc` means the current register value rather than a source label.

**Connect and inspect without running.** In terminal 2 at `(gdb)`, type one line at a time. `target remote` connects to the address QEMU is listening on. `monitor system_reset` asks QEMU to reset. `maintenance flush register-cache` discards GDB’s old register values. The last three commands only inspect state.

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

**Read the last three results in order:**

`x/2wx 0x10000000` examines two 32-bit words in hexadecimal. The address on the left is where the table starts. The two values on the right are the vector words you decoded in A2.

`info registers sp pc r0` prints the stack pointer, program counter and r0. Compare SP with the first word and PC with the second word after clearing its low bit. Don’t assume an initial value for r0.

`x/2i $pc` decodes two instructions starting at the current program counter. It does not execute them.

**Now step.** The first `stepi` runs the move. Read r0 and PC, then use `x/i $pc` to preview one instruction. Predict the next PC before the second `stepi`, then check it against the last register report.

```gdb
stepi
info registers r0 pc
x/i $pc
stepi
info registers r0 pc
```

`stepi` executes exactly one machine instruction. It need not advance by four bytes: Thumb has both 16-bit and 32-bit instructions. And a branch can change PC to an entirely different address, including its own. `continue` runs until a breakpoint or interruption; use Ctrl-C in GDB to regain control. For a fresh reset, quit GDB, confirm disconnection if asked, then exit QEMU with Ctrl-A followed by X if still running. Rebuild, restart both commands and reconnect. Do not rely on reconnecting alone to reset the CPU.

## Challenge · Prove that the loop is alive

End the example session using the quit sequence above. In `startup.s`, replace the single move in reset with a short sequence that puts 12 in r0, then adds 5 once and writes the sum back to r0. Keep the final self-branch.

In A1, the addition wrote to a different register. Here, r0 is both the source and the destination, like `r0 += 5` in C. The processor reads the old value of r0, adds 5, then replaces the contents of r0 with the sum.

Where does the 5 live? The `#` in `#5` tells the assembler to encode the number directly in the instruction. When the processor fetches and decodes that instruction, it gets the 5 from those bits. It doesn’t need a second register or a separate read from memory for the 5.

Before rebuilding, write a table with one row per step, including two executions of the branch. Columns: instruction about to run, predicted r0 afterward, actual r0 afterward, actual PC afterward. Save `startup.s`. From `lab/`, run A2’s `arm-none-eabi-as` line, then its `arm-none-eabi-ld` and `arm-none-eabi-objcopy` lines in order. Restart both terminals’ programs as above. Repeat the first GDB block, then use `x/i $pc`, `stepi` and `info registers r0 pc` for each row. Do not use GDB to set r0.

## Diagnose a convincing wrong answer

Imagine GDB shows the expected source beside `reset`, and both vector words agree, but stepping the first instruction puts a different literal into r0. What could distinguish a stale image from a source-level misunderstanding?

**Check your reasoning.** Builds that differ only in one immediate can have identical vectors. At a fresh reset, compare `x/2bx $pc` and `x/i $pc` on the target with the reset row in `arm-none-eabi-objdump -d build/lab.elf`. Decode the byte order as in A1. If they differ, trace which binary QEMU actually opened and when. If they agree, check the destination operand and whether you stopped before or after execution. This same comparison works when the debugger talks to a physical debug probe instead of an emulator.

## Checkpoint

- [ ] Before stepping, the vector words match the ELF, SP matches the first word and PC names reset.
- [ ] I observed r0 change from 12 to 17. Two more steps leave PC at the same branch address.
- [ ] I can explain why silence in terminal 1 is expected, and why unchanged PC alone would not prove the core is executing.

**If stuck.** Connection refused: check terminal 1 and the port. Wrong words: check working directories and the binary timestamp. Correct words but invalid PC after reset and refresh: inspect the Thumb marker and table position. If you see a lockup, restart from reset and find the last valid instruction rather than adding print code.

**Reference.** [QEMU’s GDB stub](https://www.qemu.org/docs/master/system/gdb.html) and [GDB memory examination](https://sourceware.org/gdb/current/onlinedocs/gdb.html/Memory.html).

> **For a tutor** — I have a stopped AN505 target. Ask for the two vector words, PC, SP and the next decoded instruction. Distinguish what I loaded from what I executed.
