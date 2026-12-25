# A0 · Meet the machine before writing code

**Starting point.** A Mac or Linux host and a terminal. No Pico, SDK project or prior assembly required. By the end you can tell which tools run on the host and which bytes will run on the target.

## Two computers, one desk

The **host** is the computer running your editor. The **target** is the computer you write instructions for. QEMU is a host program modelling a complete target board: a processor, memory and devices. Choose `mps2-an505`, an Arm development board with a Cortex-M33. It shares the Pico 2’s core architecture, not its boot ROM, memory map or USB controller. There is no guest operating system. We supply the first program.

A cross-compiler runs on one machine and produces instructions for another. In `arm-none-eabi-gcc`, Arm is the target architecture, there is no target OS, and EABI names a set of binary conventions. Even an Apple Silicon Mac normally produces a different instruction set and executable format. Never launch the target ELF as a Mac program.

## Why so many separate programs?

Start with a change you can describe without tools: “put 9 into a register.” The processor accepts bits, not that sentence. An **instruction set** is the vocabulary of operations and their encodings. An assembler translates a spelling into those bits. It can do that without knowing where the whole program will live. A second question, “which address should a call use?”, may depend on several files. That is why the linker gets a separate turn.

| Question you have | Tool to ask | Evidence it gives |
|---|---|---|
| What did my source contribute? | `as` for assembly, `gcc -c` for C | An object: bytes plus information for later tools |
| Which names and places are still open? | `nm` and `readelf` | A symbol list and file structure |
| Where did the pieces land? | `ld` | A linked program and optionally a text map |
| What do those bytes mean? | `objdump` | Raw bytes or decoded instructions, without execution |
| What bytes should I load? | `objcopy` | A different packaging of the linked contents |
| What actually changed? | QEMU and GDB | A model that runs and a debugger that can stop and inspect it |
| Which work needs repeating? | Make | A plan based on dependencies you supply |

A program can be correct at one boundary and wrong at the next. For example, the right Arm instructions placed at an address the board never visits are perfectly good assembler output. Reinstalling the assembler won't make them run.

### Read a shell line as data flow

For `tool -o build/result input`, the shell finds a program named `tool` and hands it three arguments. The **program** gives `-o` its meaning. A relative path begins at this shell's current directory. `.` means here, `..` the parent, `/` separates directories. A path containing a slash selects a particular program rather than searching `PATH`. Quoting `"$HOME"` expands a variable and keeps the result together even if it contains spaces.

A terminal is just a place to type. The shell, GDB and later a serial monitor interpret the same keystrokes differently. A new shell inherits its launching environment, not edits made in another open terminal. Standard output carries normal results, standard error carries diagnostics, and a separate exit status reports success (normally zero) or failure. A pipe connects the first program's standard output to the second program's input; it doesn't send anything to a board.

## Set up a small workbench

**Create the workbench.** From the checkout root, run these three lines. `mkdir -p` creates `lab/` and its `build/` subdirectory if needed. `cd` moves this shell into `lab/`. Only `pwd` normally prints anything: the path should end in `/lab`.

```sh
mkdir -p lab/build
cd lab
pwd
```

Create or open `.gitignore` in `lab/` and add `/build/` on its own line. Keep source files next to `build/`, not inside it. In each new terminal, run `cd lab` from the checkout root before following the A-series commands.

**If you already installed the Pico extension’s tools on macOS**, list the installed versions first. This borrows executables, not SDK code.

```sh
ls "$HOME/.pico-sdk/toolchain"
```

**Set this shell’s search path.** Replace `15_2_Rel1` below with a directory name printed by `ls`. The colon separates the new directory from the previous search path.

```sh
export PATH="$HOME/.pico-sdk/toolchain/15_2_Rel1/bin:$PATH"
```

Repeat the export in each shell that needs it. VS Code and Terminal can search different paths even in the same directory. Compare `command -v arm-none-eabi-gdb` in both.

Otherwise install the [Arm GNU Toolchain](https://developer.arm.com/downloads/-/arm-gnu-toolchain-downloads) for your **host**, selecting the bare-metal `arm-none-eabi` target, and put its extracted `bin` directory on PATH. Use a package including GDB, the debugger. On macOS install Apple Command Line Tools if missing (`xcode-select --install`) for Make and later host tests. With [Homebrew](https://brew.sh/) use `brew install qemu`. On Debian/Ubuntu an alternative is `sudo apt install gcc-arm-none-eabi binutils-arm-none-eabi gdb-multiarch qemu-system-arm make`. Substitute `gdb-multiarch` throughout if that is your debugger.

**Locate the compiler and check its target.** `command -v` prints the path your shell found. `-dumpmachine` asks each compiler which target it builds for. Compare the Arm compiler’s `arm-none-eabi` with the host compiler’s answer.

```sh
command -v arm-none-eabi-gcc
arm-none-eabi-gcc -dumpmachine
cc -dumpmachine
```

**Check that each tool starts.** Each `--version` prints a version and exits. In order: assembler, linker, disassembler, ELF inspector, symbol lister, file converter, debugger and Make.

```sh
arm-none-eabi-as --version
arm-none-eabi-ld --version
arm-none-eabi-objdump --version
arm-none-eabi-readelf --version
arm-none-eabi-nm --version
arm-none-eabi-objcopy --version
arm-none-eabi-gdb --version
make --version
```

If a binary exists but won’t launch, read the first diagnostic: a missing runtime library is different from a missing PATH entry.

**Check QEMU’s board list.** `-machine help` lists board models without starting one. The pipe `|` sends that list to `grep`, which keeps only matching lines. Look for a line containing `mps2-an505`; an empty result is not a match.

```sh
qemu-system-arm -machine help | grep mps2-an505
```

**Open the debugger without a target.** The version check exits immediately. In the shell, run `arm-none-eabi-gdb -q` instead. When you see `(gdb)`, type `help`, then `quit` to return to the shell. GDB runs on your computer. In A3 it will connect to QEMU’s debugging interface; neither QEMU nor a program file is needed for this check.

## Challenge · Audit your tools

Record the path and target triple for the cross-compiler and the output of `cc -dumpmachine` for the host. Run `command -v arm-none-eabi-as`, `command -v arm-none-eabi-ld` and `command -v arm-none-eabi-gdb` to record their paths. Record the matching QEMU line and explain why a version number alone would not prove board support. Do not start a VM yet.

## Change the host

A teammate has an x86 Linux computer, the same source and the same model of target. Which download changes? Which compiler answer should agree with yours? Could the two hosts read the same object?

**Check your reasoning.** The executable tools must run on each host. The cross-compiler's target should still be `arm-none-eabi`. Both sets of inspection tools can read the same target object; neither host needs to execute its instructions to do so. Conversely, two tools that print the same target can still use different CPU options. We'll choose those explicitly in A1.

## Checkpoint

- [ ] The Arm target is arm-none-eabi and QEMU lists mps2-an505.
- [ ] I can start the debugger and explain why it runs on my host.
- [ ] My lab has an empty build directory and no generated sources.

**Reference.** [QEMU Arm boards](https://www.qemu.org/docs/master/system/arm/mps2.html). If QEMU or GDB is still pending, you can inspect objects and link through A2 before you need them.

> **For a tutor** — Check my host and target triples and the first missing command. Explain tool roles without installing a project template.
