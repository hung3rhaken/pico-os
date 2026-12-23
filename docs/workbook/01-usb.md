# 01 · Make the board prove it is running your build

**Starting point.** A Pico 2 or 2 W, Arm mode, USB data cable, macOS or Linux. A0–A6 are complete. No board firmware is assumed. The goal is to send a recurring build identifier through the board's USB connector. Keep one core and the SDK startup code throughout this course.

## A deliberate change of ownership

Stop using the lab linker script here. The real RP2350 starts in its built-in boot ROM, which recognizes board-specific image metadata. SDK startup prepares the C environment before calling `main`. You already know how to inspect a reset path; now borrow one designed for this hardware. USB console support replaces GDB as our everyday observation tool, not as the entry point.

| In your lab | In the board build |
|---|---|
| Hand-written startup and memory ranges | SDK startup and RP2350 linker script |
| Your Makefile records commands | CMake describes targets and generates Ninja rules; Ninja runs them |
| ELF for symbols and flat binary for QEMU | ELF for inspection and UF2 for BOOTSEL |
| Registers seen in GDB | A message observed on the host serial port |

**Already have the wizard project?** Keep it. Skip creation, open `minios/` and start at step 3. From here on, “project root” means the directory containing the firmware CMakeLists.txt, not `lab/` or the parent checkout. If using a worktree later, enter its `minios/` subdirectory before building.

## Know which machine does what

Your **host** runs the editor, compiler and tests. The **target** runs the resulting firmware. Even an Arm-based Mac needs a cross-compiler because the Pico has a different instruction set and execution environment. Host tests use `cc`. Firmware uses `arm-none-eabi-gcc`.

## Prepare a workspace

1. On macOS, install the command-line developer tools with `xcode-select --install` if missing. On an Arch-family Linux host, install `base-devel` and `git` through the package manager. Verify `cc --version` and `git --version`.
2. Install VS Code and the [official Raspberry Pi Pico extension](https://marketplace.visualstudio.com/items?itemName=raspberry-pi.raspberry-pi-pico). In the Command Palette, run **Raspberry Pi Pico: New Pico Project** and choose **C/C++**. That opens the C SDK wizard; there is no separate C choice in the language picker. These labels match [extension v0.23.0](https://github.com/raspberrypi/pico-vscode/releases/tag/v0.23.0).
   - **Basic Settings:** Set **Name** to `minios` and choose a parent **Location** for the new project folder. For a Pico 2 H, choose **Pico 2** (`pico2`); the H means it has headers fitted, not a different firmware target. For a Pico 2 W, choose **Pico 2 W** (`pico2_w`). Leave the **RISC-V** toggle off to use Arm.
   - **Stdio support:** Check **Console over USB (disables other USB use)** and uncheck **Console over UART**. USB sends `printf` output through the board's USB connector; UART sends it through serial pins instead. The **UART** checkbox under **Features** adds example code and is not the console setting.
   - **Code generation options:** Leave **Generate C++ code** unchecked to get a `.c` file. Leave **Run the program from RAM rather than flash** unchecked and skip the example features. Click **Create** and let the extension install its SDK and tools. Keep the generated startup and CMake configuration.
3. Open just the generated project folder. Check the USB and UART settings in the generated build file against the lines below, even if your wizard uses different labels. Run **Raspberry Pi Pico: Compile Pico Project** once. Check its output for the compiler path, SDK version, selected board and build directory. Write those down. Use **one** generated source file with `main`. Keep the generated name or update `add_executable` if you rename it.
4. Use a serial monitor that sends bytes as you type. One cross-platform choice is [tio](https://github.com/tio/tio), available via `brew install tio` on macOS and as `tio` where packaged on Linux. A GUI terminal that can disable local line buffering also works. Only one program should have the serial port open.

For a command-line workflow, use the [SDK setup instructions](https://github.com/raspberrypi/pico-sdk#quick-start-your-own-project) with Git, CMake, Ninja, Arm GNU Toolchain and a local SDK with its submodules initialized. Point `PICO_SDK_PATH` at the SDK root. The extension's private tools may be absent from a normal terminal's PATH. Use the paths in the build log to select the same tools. You can stay in VS Code for builds until lesson 06.

## Read the generated build file

Find the target name in `add_executable`. The following lines assume `minios`. Edit existing settings instead of adding contradictory duplicates.

```cmake
pico_enable_stdio_usb(minios 1)
pico_enable_stdio_uart(minios 0)
target_link_libraries(minios pico_stdlib)
pico_add_extra_outputs(minios)
```

The SDK import precedes `project(...)`. Then `pico_sdk_init()` sets up libraries before your targets use them. The ELF is the linked executable with information for inspection. UF2 packages it for the board's bootloader. If you have configured the command-line environment, these are equivalent build steps in a separate folder. Use `pico2` for the plain board and `pico2_w` for wireless.

```sh
cmake -S . -B build-arm -G Ninja -DPICO_BOARD=pico2 -DCMAKE_EXPORT_COMPILE_COMMANDS=ON
cmake --build build-arm
```

Keep the same build folder for later steps. If using the extension's folder, substitute that path for `build-arm` throughout. A new board or toolchain deserves a fresh build directory.

## Challenge · Account for one build

Find your C file in `build/compile_commands.json`. Identify the compiler, CPU flag and output object. Find `<main>:` in `build/minios.dis` and follow a call into SDK code. Inspect `build/minios.elf.map` to see where one linked function came from. Record one tool that runs on the host and one function that runs on the target. For another build directory substitute its name.

The generated `pico/config_autogen.h` brings board definitions into preprocessing; edit the board selection, not that header. The `.dis` file is a text listing, not additional flash contents. A C++ link driver can appear because the SDK includes C++ support even if your own source compiled as C. A large ELF can contain debug information absent from the device image.

## Read your first few lines of C

A declaration introduces a name and a type. A function call uses parentheses. A block in braces creates a scope. In the fragment below, predict which value the second print would show if the declaration moved inside the loop.

```c
unsigned int visits = 0;
for (;;) {
    /* inspect visits here */
    visits += 1;
    /* What work should happen before this pass ends? */
}
```

All three clauses of this `for` loop are empty, so it continues indefinitely. Initializing a variable inside the loop would recreate it every time. Try the experiment with a delay and just a few lines of output. This distinction between temporary values and state that survives each pass will return in the scheduler.

A header such as `<stdio.h>` tells the compiler how a function is called. The linker still needs a definition. If you see “implicit declaration,” look for a missing declaration first. If you see “undefined reference,” check which source files and libraries the target actually links.

## Challenge · A signal you can recognize

In the generated C file, locate the definition of `main` (the wizard may write `int main()` rather than `int main(void)`). The SDK reaches it after startup. Include `<stdio.h>` and `"pico/stdlib.h"`. Initialize standard I/O once. Arrange for one short line containing a version token and a changing count to be sent roughly once per second forever.

```c
stdio_init_all();                 // once, before the loop
/* ... */
printf("boot-A %u\n", count);     // count is unsigned int
/* ... */
sleep_ms(1000);                   // temporary, for this lesson only
```

C checks the types of ordinary arguments, but a format string is a separate contract. `%u` expects an unsigned int. Initialize your counter explicitly. Decide whether the first line should use zero or one. Repetition solves a real problem here. The PC may open the port after early startup messages have already gone by.

## Flash and listen

Hold **BOOTSEL** while plugging the board in. Release it once the boot volume appears. On a Pico 2 the volume is usually `RP2350`. Copy the project's UF2 there. The volume disappearing is expected. Your firmware now has to provide the USB serial device.

Compare the ports before and after connecting. Select the new device and substitute its real path.

```sh
# macOS
ls /dev/cu.usbmodem*
tio /dev/cu.usbmodem1234

# Linux
ls /dev/ttyACM*
tio /dev/ttyACM0
```

For `tio`, use Ctrl-T then Q to quit. A virtual USB serial port commonly works with the default 115200 setting. On Linux, denied access warrants checking `ls -l` on the device and `id` for your login's group membership. Follow your distribution's device access policy.

## Checkpoint

- [ ] The output directory contains both `minios.elf` and `minios.uf2`. The build log names the right board.
- [ ] Five consecutive lines increase by one. Closing and reopening the terminal still gives output.
- [ ] Change A to B, rebuild, flash and reconnect. Only B appears in new lines. Power-cycle without BOOTSEL and confirm B returns.
- [ ] Create or initialize a Git repository. Ignore `build/`, `build-*/`, `**/target/` and local paths. Inspect `git status` and commit the source, SDK import file and build settings. Keep a known-good UF2 locally.

**If stuck.** No boot volume points first to the cable or BOOTSEL sequence. A working boot volume but no serial port points to the firmware, board selection or USB configuration. A port with no output suggests the wrong port, a one-shot print or stale firmware. Use the SDK's [hello_usb example](https://github.com/raspberrypi/pico-examples/tree/master/hello_world/usb) as an independent control if necessary.

> **For a tutor** — My first milestone is recurring USB output from a C SDK project. Ask for the board ID, first error and which of build, BOOTSEL, enumeration or output failed. Suggest one check at that layer. Leave the loop to me.
