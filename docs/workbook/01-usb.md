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

## Follow one line all the way to the screen

Imagine you changed a string in C but still see the old message. “It compiled” only tells us about an early step. To locate the first mismatch, distinguish the two paths below.

```text
host:   C + headers → object → linked ELF → UF2 file
                                          ↓ bootloader writes flash
board:  reset → ROM → SDK startup → main → stdio → USB device
host:                                     USB driver → port → monitor
```

**Flash** is storage that retains the program without power. **RAM** holds changing state while the program runs. BOOTSEL asks the bootloader to accept an image instead of running your application. UF2 divides image data into blocks with destination information, so dropping a file on the apparent drive is a programming operation. Your program doesn't later open that file. On a normal boot, ROM hands control to the installed image and startup establishes the C environment you built by hand in A5.

**Enumeration** means the host detects a USB device, asks what interfaces it provides and sets up a driver. The bootloader presents a drive; your application can present a serial interface. They share a cable, not a running program. Standard I/O is a C interface, not a physical output pin. The SDK can route formatted characters to USB or a UART (a serial peripheral using pins). Building in a driver, initializing it at runtime and having an open host reader are three different conditions.

**Predict.** The drive accepted a file, disappeared and a serial port appeared. Which of those observations tells you that the new counter loop has run?

**Check your reasoning.** None uniquely identifies the loop. A prior build could also provide a port; initialization could succeed and the loop then stall. A new message identifies the version, and a changing value distinguishes repeat execution from a single startup print. We'll change the message twice.

## Prepare a workspace

1. Work from the checkout root. If `minios/CMakeLists.txt` and `minios/minios.c` already exist, reuse the project: skip the wizard in step 2 and open `minios/` in step 3. Otherwise use the checkout root as the wizard’s parent location. On macOS, install the command-line developer tools with `xcode-select --install` if missing. On an Arch-family Linux host, install `base-devel` and `git` through the package manager. Verify `cc --version` and `git --version`.
2. Install VS Code and the [official Raspberry Pi Pico extension](https://marketplace.visualstudio.com/items?itemName=raspberry-pi.raspberry-pi-pico). In the Command Palette, run **Raspberry Pi Pico: New Pico Project** and choose **C/C++**. That opens the C SDK wizard; there is no separate C choice in the language picker. These labels match [extension v0.23.0](https://github.com/raspberrypi/pico-vscode/releases/tag/v0.23.0).
   - **Basic Settings:** Set **Name** to `minios` and choose a parent **Location** for the new project folder. For a Pico 2 H, choose **Pico 2** (`pico2`); the H means it has headers fitted, not a different firmware target. For a Pico 2 W, choose **Pico 2 W** (`pico2_w`). Leave the **RISC-V** toggle off to use Arm.
   - **Stdio support:** Check **Console over USB (disables other USB use)** and uncheck **Console over UART**. USB sends `printf` output through the board's USB connector; UART sends it through serial pins instead. The **UART** checkbox under **Features** adds example code and is not the console setting.
   - **Code generation options:** Leave **Generate C++ code** unchecked to get a `.c` file. Leave **Run the program from RAM rather than flash** unchecked and skip the example features. Click **Create** and let the extension install its SDK and tools. Keep the generated startup and CMake configuration.
3. Open just the generated project folder. Check the USB and UART settings in the generated build file against the lines below, even if your wizard uses different labels. Run **Raspberry Pi Pico: Compile Pico Project** once. Check its output for the compiler path, SDK version, selected board and build directory. Write those down. Use **one** generated source file with `main`. Keep the generated name or update `add_executable` if you rename it.
4. Use a serial monitor that sends bytes as you type. One cross-platform choice is [tio](https://github.com/tio/tio), available via `brew install tio` on macOS and as `tio` where packaged on Linux. A GUI terminal that can disable local line buffering also works. Only one program should have the serial port open.

### Move from the extension to a shell

You can stay in VS Code for now. Before 06 and 09 you'll need the same tools in a terminal. Open the extension build's `CMakeCache.txt` as text. Look for `PICO_SDK_PATH` (the SDK root), `CMAKE_COMMAND` (CMake), `CMAKE_MAKE_PROGRAM` (Ninja) and `CMAKE_C_COMPILER` (Arm GCC). Cache lines read `name:type=value`. If a path is missing, use the configure log or the compile line for your C file. Don't edit generated files. The SDK is a tree of sources and headers; its path is not a directory of executables.

In the following shell template replace **each** example path first. For PATH use the containing directories, not the executable filenames. Leave the old `$PATH` at the end so existing tools still work. `export` passes a setting to programs this shell starts.

```sh
export PICO_SDK_PATH="/path/to/sdk"
export PATH="/path/to/cmake/bin:/path/to/ninja-dir:/path/to/arm/bin:$PATH"
```

Check the SDK import file and each tool separately. `ls` should show an existing file; the following lines should print versions and the Arm target. Repeat setup for a new shell if needed.

```sh
ls "$PICO_SDK_PATH/external/pico_sdk_import.cmake"
cmake --version
ninja --version
arm-none-eabi-gcc -dumpmachine
```

If supplying your own SDK instead, a **submodule** is another repository pinned inside the SDK checkout. From an existing SDK Git checkout, `git submodule update --init --recursive` fetches its pinned dependencies, including the USB stack. Use this only for your own SDK checkout, not a managed installation. Return to `minios/` afterward. The [SDK setup notes](https://github.com/raspberrypi/pico-sdk#quick-start-your-own-project) cover alternative installations.

## Read the generated build file

### Three programs can read the same name

In `add_executable(minios minios.c)` the first argument is a **target** in CMake's graph. The second is a source path. Later calls naming `minios` attach settings to that target. CMake runs on the host when you **configure**: it chooses tools, reads the SDK's definitions, remembers settings in a cache and writes rules. Ninja runs those rules when you **build**. Only after deployment can the target CPU call functions in the resulting program. A CMake command with parentheses is not a C function call in your firmware.

The SDK import must come early because compiler selection happens when CMake enables the project's languages. Linking an SDK library can supply both object code and **usage requirements** such as include paths and definitions. Compare A6: a source file needs headers to compile, while a call needs a matching definition to link. CMake can describe both with a target relationship. Cached settings explain why a stale build folder can keep an old board choice.

Open `minios/CMakeLists.txt` in the editor. From here through lesson 08, run shell commands in `minios/` (use `cd minios` from the checkout root). Check with `pwd` and `ls CMakeLists.txt`. Find the target name in `add_executable`. The following lines assume `minios`. Edit existing settings instead of adding contradictory duplicates.

```cmake
pico_enable_stdio_usb(minios 1)
pico_enable_stdio_uart(minios 0)
target_link_libraries(minios pico_stdlib)
pico_add_extra_outputs(minios)
```

**Read the settings in pairs.** The two `pico_enable_stdio_…` calls turn USB on (`1`) and UART off (`0`). `target_link_libraries` brings in `pico_stdlib`. `pico_add_extra_outputs` asks the build to produce additional files such as the UF2. These are CMake statements, not terminal commands.

The SDK import precedes `project(...)`. Then `pico_sdk_init()` sets up libraries before your targets use them. The ELF is the linked executable with information for inspection. UF2 packages it for the board's bootloader. If you have configured the command-line environment, these are equivalent build steps in a separate folder. Use `pico2` for the plain board and `pico2_w` for wireless.

**Configure once.** `-S .` selects the current source directory. `-B build-arm` names the build directory. `-G Ninja` chooses the build tool. The two `-D` settings select the board and request `compile_commands.json` for inspection.

```sh
cmake -S . -B build-arm -G Ninja -DPICO_BOARD=pico2 -DCMAKE_EXPORT_COMPILE_COMMANDS=ON
```

**Build after configuring or editing.** `--build` runs the configured build in that directory. Check for `minios.elf` and `minios.uf2` there. A successful configuration alone does not produce them.

```sh
cmake --build build-arm
```

Keep the same build folder for later steps. If using the extension's folder, substitute that path for `build-arm` throughout. A new board or toolchain deserves a fresh build directory.

### Read a real build backwards

Here is a shortened example from this project's generated Pico 2 greeting build. Use the names to find the corresponding evidence in yours, not the numerical addresses as requirements.

```text
compile command:  -mcpu=cortex-m33 -mthumb -mfloat-abi=softfp … -o CMakeFiles/minios.dir/minios.c.o -c …/minios.c
disassembly:      100001e2:  f001 fb13  bl 1000180c <stdio_init_all>
link map:         .text.stdio_init_all
                  0x1000180c  0x4  …/pico_stdio/stdio.c.o
Ninja POST_BUILD: … picotool uf2 convert … minios.elf minios.uf2 …
```

Start at the call: `bl` goes to `0x1000180c`. The map attributes those four bytes to an SDK object, not your C file. The compile line identifies your object but cannot show that the SDK definition made it into the link. Look in `build.ninja` for `POST_BUILD` and `uf2 convert` to see who consumes the ELF. The same number beginning `0x1000…` appeared in the lab: that coincidence does not establish the same memory hardware.

## Challenge · Account for one build

Find your C file in `build/compile_commands.json`. Identify the compiler, CPU flag and output object. Find `<main>:` in `build/minios.dis` and follow a call into SDK code. Inspect `build/minios.elf.map` to see where one linked function came from. Record one tool that runs on the host and one function that runs on the target. For another build directory substitute its name.

The generated `pico/config_autogen.h` brings board definitions into preprocessing; edit the board selection, not that header. The `.dis` file is a text listing, not additional flash contents. A C++ link driver can appear because the SDK includes C++ support even if your own source compiled as C. A large ELF can contain debug information absent from the device image.

## Read your first few lines of C

A declaration introduces a name and a type. A function call uses parentheses. A block in braces creates a scope. Read the fragment below as a sketch, not a second loop to paste. Imagine printing `visits` at the first comment. Predict the second printed value if the declaration moved inside the loop.

```c
unsigned int visits = 0;
for (;;) {
    /* inspect visits here */
    visits += 1;
    /* What work should happen before this pass ends? */
}
```

All three clauses of this `for` loop are empty, so it continues indefinitely. Initializing a variable inside the loop would recreate it every time. Try both placements when you build the counter below, watching a few lines each time. This distinction between temporary values and state that survives each pass will return in the scheduler.

A header such as `<stdio.h>` tells the compiler how a function is called. The linker still needs a definition. If you see “implicit declaration,” look for a missing declaration first. If you see “undefined reference,” check which source files and libraries the target actually links.

### A variable has a lifetime, an expression has a type

Trace two visits through the example. With the declaration outside, creation happens once; the first pass reads 0 and leaves 1, the next reads 1 and leaves 2. Inside, each new object starts at 0 even if the compiler reuses the same physical storage. **Scope** tells you where you can name something. **Lifetime** tells you when the object exists. A function-local `static` object would keep its value across calls while keeping its name local. Here a normal object in a still-running `main` already lasts long enough.

The C preprocessor handles `#include` before compiling a source file. Each resulting source plus its included text is a **translation unit**. `printf` accepts a variable number of arguments: the format tells it what to fetch. `%u` renders an unsigned int as decimal characters; `\n` adds a newline, not two printable characters. Supplying the wrong type can produce undefined behavior, not a guaranteed conversion. Later we'll use format macros for types whose underlying C spelling varies by platform.

## Challenge · A signal you can recognize

In the generated C file, locate the definition of `main` (the wizard may write `int main()` rather than `int main(void)`). The SDK reaches it after startup. Include `<stdio.h>` and `"pico/stdlib.h"`. Replace the generated example loop inside `main`; keep only one call to initialize standard I/O. The snippets below show individual calls, not a complete replacement for the file. Arrange for one short line containing a version token and a changing count to be sent roughly once per second forever.

```c
stdio_init_all();                 // once, before the loop
/* ... */
printf("boot-A %u\n", count);     // count is unsigned int
/* ... */
sleep_ms(1000);                   // temporary, for this lesson only
```

C checks the types of ordinary arguments, but a format string is a separate contract. `%u` expects an unsigned int. Initialize your counter explicitly. Decide whether the first line should use zero or one. Repetition solves a real problem here. The PC may open the port after early startup messages have already gone by.

## Flash and listen

**Repeat this after each firmware edit.** Save your files and compile again using the same build method as above. Check that the build succeeded and locate the new `minios.uf2` in `build/` or `build-arm/`. Close the serial monitor, unplug the board and run just the `ls` line for your OS below to get a baseline. No matches is normal with the board unplugged.

Hold **BOOTSEL** while plugging the board in. Release it once the boot volume appears. On a Pico 2 the volume is usually `RP2350`. Copy the project's UF2 there. The volume disappearing is expected. Your firmware now has to provide the USB serial device.

After the boot volume disappears, repeat the same `ls` command. Run only your OS’s `tio` line, replacing the example path with the new device. Type test input in that monitor, not at a shell prompt.

**macOS — list ports.** Run before connecting and again after flashing.

```sh
ls /dev/cu.usbmodem*
```

**macOS — connect.** Replace the example device with the new name from `ls`.

```sh
tio /dev/cu.usbmodem1234
```

**Linux — list ports.** Run before connecting and again after flashing.

```sh
ls /dev/ttyACM*
```

**Linux — connect.** Replace the example device with the new name from `ls`.

```sh
tio /dev/ttyACM0
```

For `tio`, use Ctrl-T then Q to quit. A virtual USB serial port commonly works with the default 115200 setting. On Linux, denied access warrants checking `ls -l` on the device and `id` for your login's group membership. Follow your distribution's device access policy.

## Transfer · Replace USB with a serial cable

A different board has a separate USB-to-UART adapter that stays plugged into the host. Would the presence of its port prove the board even has power?

**Check your reasoning.** The adapter can enumerate independently. Keep the two-version counter test, but now check the selected UART, pin connections, shared ground and matching serial settings rather than waiting for firmware USB enumeration. The test of application identity survives; the meaning of the port changed.

## Checkpoint

- [ ] The output directory contains both `minios.elf` and `minios.uf2`. The build log names the right board.
- [ ] Five consecutive lines increase by one. Closing and reopening the terminal still gives output.
- [ ] Change A to B, rebuild, flash and reconnect. Only B appears in new lines. Power-cycle without BOOTSEL and confirm B returns.
- [ ] Use the existing checkout; do not create a nested repository. If starting outside Git, initialize one at the project root. Ignore `build/`, `build-*/`, `**/target/` and local paths. Inspect `git status` and commit the source, SDK import file and build settings. Keep a known-good UF2 locally.

**If stuck.** No boot volume points first to the cable or BOOTSEL sequence. A working boot volume but no serial port points to the firmware, board selection or USB configuration. A port with no output suggests the wrong port, a one-shot print or stale firmware. Use the SDK's [hello_usb example](https://github.com/raspberrypi/pico-examples/tree/master/hello_world/usb) as an independent control if necessary.

> **For a tutor** — My first milestone is recurring USB output from a C SDK project. Ask for the board ID, first error and which of build, BOOTSEL, enumeration or output failed. Suggest one check at that layer. Leave the loop to me.
