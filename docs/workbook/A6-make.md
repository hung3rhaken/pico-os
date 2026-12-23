# A6 · Teach Make only what you know

**Starting point.** A5 works when you type the commands. You own three input files: startup assembly, C and a linker script. This lesson adds one file called `Makefile`. The result should behave exactly as before.

## Why automate now?

Changing C requires a new C object, a new link and a new binary. It does not require assembling unchanged startup. A missed conversion can leave GDB reading new symbols while QEMU executes old bytes. A dependency graph describes these relationships explicitly. Make checks file timestamps to decide what is stale.

A rule has a **target** to produce, **prerequisites** it depends on and a **recipe** to run. Here is an isolated example for the old probe. Each recipe begins with a real tab. Do not make this optional probe the default goal of your actual project.

```make
AS_ARM := arm-none-eabi-as
build/probe.o: probe.s | build
	$(AS_ARM) -mcpu=cortex-m33 -mthumb -g $< -o $@

build:
	mkdir -p $@
```

`:=` assigns a value now. `$(AS_ARM)` expands it. `$<` means the first normal prerequisite, `$@` the target and `$^` all normal prerequisites without duplicate names. The vertical bar makes the directory an **order-only** prerequisite: it must exist, but adding another file to it need not rebuild the object. Make normally chooses the first ordinary target as its default. `.PHONY: all` declares an action name rather than a file.

## Challenge · Express your four transformations

Make plain `make` produce `build/lab.bin` starting without a build directory. Use your previous exact flags. Provide separate rules for each object, the ELF and the binary. The linker must notice changes to `layout.ld` but receive it only once via `-T`, not again as an object. Keep the map as a side effect of linking. You may name the two objects in a variable. Do not use wildcard discovery, SDK libraries, a generated makefile or a rule that always recompiles everything.

Move the previous build directory to a fresh backup name, then exercise the graph. `make -n` prints planned commands without running ordinary recipes. `touch` changes a timestamp without changing source contents. Run a real build between experiments.

```sh
mv build build-manual
make -n
make
make
touch kernel.c
make -n
make
touch layout.ld
make -n
make
```

## Checkpoint

- [ ] A fresh build creates the directory, two objects, ELF, map and binary. The next make runs no compilation, linking or conversion.
- [ ] Touching C schedules only C compilation, linking and conversion. Touching the linker script schedules only linking and conversion.
- [ ] My A5 memory and return-value checks still pass in a fresh QEMU session.
- [ ] I can explain every input to the link and why the debugger and emulator open different outputs.

**If stuck.** “Missing separator” usually means spaces instead of a recipe tab. A successful but stale build points to a missing dependency. Make does not automatically track changes to flags; after changing them use `make -B` for a forced rebuild. [GNU Make manual](https://www.gnu.org/software/make/manual/).

## Handoff · Keep the reasoning, change the machinery

Your tiny runtime prepared memory and called C. It did not configure a physical board, implement USB, handle arbitrary faults or provide a general bootloader. On the Pico, built-in ROM selects an image and the SDK supplies board-specific startup. We will delegate those jobs intentionally. Do not copy the AN505 binary or linker script to the Pico.

## Challenge · Audit the handoff

In the existing Pico build, find the application object in `build/compile_commands.json`, then find the linked main in `build/minios.dis`. Compare with your lab map. Name one piece of code you wrote that the SDK now provides, one new service the lab never needed, and one C decision that still belongs to you. If the board project does not exist yet, do this after 01’s first compile.

> **For a tutor** — Review my dry-run output against a single changed prerequisite. Ask which edge is missing or unnecessary, without supplying my Makefile.
