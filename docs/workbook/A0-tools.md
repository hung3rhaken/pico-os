# A0 · Meet the machine before writing code

**Starting point.** A Mac or Linux host and a terminal. No Pico, SDK project or prior assembly required. By the end you can tell which tools run on the host and which bytes will run on the target.

## Two computers, one desk

The **host** is the computer running your editor. The **target** is the computer you write instructions for. QEMU is a host program modelling a complete target board: a processor, memory and devices. Choose `mps2-an505`, an Arm development board with a Cortex-M33. It shares the Pico 2’s core architecture, not its boot ROM, memory map or USB controller. There is no guest operating system. We supply the first program.

A cross-compiler runs on one machine and produces instructions for another. In `arm-none-eabi-gcc`, Arm is the target architecture, there is no target OS, and EABI names a set of binary conventions. Even an Apple Silicon Mac normally produces a different instruction set and executable format. Never launch the target ELF as a Mac program.

## Set up a small workbench

Create a sibling of `minios/`, not a subdirectory of it. Run this once from the checkout root. All A-series shell examples after this assume the new directory as the working directory. Reopen it with `cd lab` from the root in each terminal. Keep generated files under `build/` and ignore that directory in Git.

```sh
mkdir -p lab/build
cd lab
pwd
```

On macOS, if you already have the Pico extension’s Arm tools, temporarily put their directory on the shell’s search path. This borrows executables, not SDK code. Replace the version with the one listed on your machine. Repeat the export in new shells. The colon separates directories; the old PATH remains available.

```sh
ls "$HOME/.pico-sdk/toolchain"
export PATH="$HOME/.pico-sdk/toolchain/15_2_Rel1/bin:$PATH"
```

Otherwise install the [Arm GNU Toolchain](https://developer.arm.com/downloads/-/arm-gnu-toolchain-downloads) for your **host**, selecting the bare-metal `arm-none-eabi` target, and put its extracted `bin` directory on PATH. Use a package including GDB, the debugger. On macOS install Apple Command Line Tools if missing (`xcode-select --install`) for Make and later host tests. With [Homebrew](https://brew.sh/) use `brew install qemu`. On Debian/Ubuntu an alternative is `sudo apt install gcc-arm-none-eabi binutils-arm-none-eabi gdb-multiarch qemu-system-arm make`. Substitute `gdb-multiarch` throughout if that is your debugger.

```sh
command -v arm-none-eabi-gcc
arm-none-eabi-gcc -dumpmachine
arm-none-eabi-as --version
arm-none-eabi-ld --version
arm-none-eabi-objdump --version
arm-none-eabi-gdb --version
make --version
qemu-system-arm -machine help | grep mps2-an505
```

`command -v` locates the executable; `-dumpmachine` asks GCC what it builds for. A pipe sends the machine list to `grep`, which prints matching lines. An empty match is not a successful board check. If a binary exists but won’t launch, read the first diagnostic: a missing runtime library is different from a missing PATH entry.

## Challenge · Audit your tools

Record the path and target triple for the cross-compiler and the output of `cc -dumpmachine` for the host. Find the assembler, linker and debugger you will invoke. Identify the one command above that checks the board model, not just tool presence. Do not start a VM yet.

## Checkpoint

- [ ] The Arm target is arm-none-eabi and QEMU lists mps2-an505.
- [ ] I can start the debugger and explain why it runs on my host.
- [ ] My lab has an empty build directory and no generated sources.

**Reference.** [QEMU Arm boards](https://www.qemu.org/docs/master/system/arm/mps2.html). If QEMU or GDB is still pending, you can inspect objects and link through A2 before you need them.

> **For a tutor** — Check my host and target triples and the first missing command. Explain tool roles without installing a project template.
