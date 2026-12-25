# A6 · Teach Make only what you know

**Starting point.** A5 works when you type the commands. You own three input files: startup assembly, C and a linker script. Quit GDB and QEMU. In `lab/`, create a plain-text file named `Makefile` with no extension. Run all Make commands from `lab/`. Use A5’s four build commands as your recipe reference. The result should behave exactly as before.

## Why automate now?

Changing C requires a new C object, a new link and a new binary. It does not require assembling unchanged startup. A missed conversion can leave GDB reading new symbols while QEMU executes old bytes. A dependency graph describes these relationships explicitly. Make checks file timestamps to decide what is stale.

### Learn to reason backwards

A shell script starts at line one. Make starts with the **file you want**, asks what must already exist, and repeats that question for each prerequisite before deciding whether to run its recipe. The written order of unrelated rules is not an execution plan. The graph must have a bottom: an existing source file or a rule that can produce something without depending on itself.

Imagine a text utility generating a report from an index. The index depends on a log. The numbers are modification times, not file sizes.

```text
log (12)  →  index (10)  →  report (11)
```

At first the report looks newer than the index. Should Make skip it? Walk **backwards** from report to index to log; now evaluate **forwards**. The log is newer than the index, so the index is regenerated at, say, 13. Only now compare the report with the new index. The report needs rebuilding too. Removing the log-to-index edge would make both old outputs look current. Writing a more elaborate recipe cannot repair an edge Make doesn't know about.

A missing target also needs making. A present target with all normal prerequisites no newer is normally left alone. Make compares times, not meaning: touching a file can cause unnecessary work, while changing a compiler option outside the graph can require work Make misses.

A rule has a **target** to produce, **prerequisites** it depends on and a **recipe** to run. Read the following example for syntax only. It builds the old probe; do not paste it as the starting target of your Makefile. Each recipe begins with a real tab. Do not make this optional probe the default goal of your actual project.

```make
AS_ARM := arm-none-eabi-as
build/probe.o: probe.s | build
	$(AS_ARM) -mcpu=cortex-m33 -mthumb -g $< -o $@

build:
	mkdir -p $@
```

`:=` assigns a value now. `$(AS_ARM)` expands it. `$<` means the first normal prerequisite, `$@` the target and `$^` all normal prerequisites without duplicate names. The vertical bar makes the directory an **order-only** prerequisite: it must exist, but adding another file to it need not rebuild the object. Make normally chooses the first ordinary target as its default. `.PHONY: all` declares an action name rather than a file.

### Expand one recipe by hand

For the probe rule, Make expands `$(AS_ARM)`, `$<` and `$@` **before** handing a command to the shell. The shell should receive A1's command with `probe.s` as the input and `build/probe.o` as the output. The colon describes a relationship; it never goes to the shell. Each recipe line normally gets a new shell, so a `cd` on one line doesn't carry over to the next.

Why the bar? A directory's modification time can change when a neighboring file appears. The directory must exist to create the object, but the object's contents don't depend on the directory listing. That's the difference between **order** and **freshness**. A normal prerequisite expresses both.

**Try designing a rule on paper.** A converter reads `page.txt` and a style file `ink.cfg` using `convert -s ink.cfg page.txt`. Both inputs affect the output. Would blindly appending `$^` after `-s ink.cfg` be right?

**Check your reasoning.** No. A dependency list says what can change the result, not what each argument means. `$^` would include the style file again as an ordinary input. Keep the two edges but pass each file in its proper role. Ask the same question about `-T` in your link. Also distinguish a requested output from a side effect: deleting only a side report won't trigger a recipe if the graph tracks only its primary output.

### Practise the shell boundary

In a dry run you should see executable names and filenames, not literal Make expressions. Compare `$(AS_ARM)` with A0's shell expansion `$PATH`. If a recipe must pass a dollar sign to the shell, Make writes it as `$$`. In the Makefile, a backslash at the end of a long variable-definition line continues it onto the next line. You can avoid that complexity by keeping each recipe on one line for now.

For a goal that only groups other targets, a line such as `.PHONY: preview` marks `preview` as an action even if someone creates a file of that name. `preview: report` can then request the real `report` target without a recipe of its own. Marking **report itself** phony would defeat its timestamp check. Decide which names in your design really correspond to files.

## Challenge · Express your four transformations

Make plain `make` produce `build/lab.bin` starting without a build directory. Use your previous exact flags. Provide separate rules for each object, the ELF and the binary. The linker must notice changes to `layout.ld` but receive it only once via `-T`, not again as an object. Keep the map as a side effect of linking. You may name the two objects in a variable. Do not use wildcard discovery, SDK libraries, a generated makefile or a rule that always recompiles everything.

Save your Makefile. Run the `mv` line below only once, and only if `build-manual` does not already exist. Otherwise choose a fresh backup name. Add the backup directory to `lab/.gitignore` before committing.

```sh
mv build build-manual
```

**Fresh build.** `make -n` previews recipes without running them. Compare the plan with the first real `make`. The second `make` checks what happens without any edits.

```sh
make -n
make
make
```

**Change only the C timestamp.** `touch` updates the modification time without changing the contents. Predict the commands, check the dry run, then run `make` to bring the files up to date.

```sh
touch kernel.c
make -n
make
```

**Change only the linker script timestamp.** Repeat the prediction and compare this dry run with the previous one. Finish with a real build before testing in QEMU.

```sh
touch layout.ld
make -n
make
```

Before trusting the artifact, repeat A5's fresh QEMU session, including reset, deliberate RAM writes and both breakpoints. A sensible dry run tests the graph, not the recipe's choice of flags or inputs.

## Change the project

Suppose two C files include the same header. The compiler reads that header even though it doesn't appear as a standalone source on its command line. Draw the affected objects if **only** the header changes. What if only a comment changed?

**Check your reasoning.** Both objects depend on the header. Each should be rebuilt, followed by dependent outputs, even for the comment: Make doesn't parse C. A larger project can ask GCC to emit dependency lists with `-MMD` during compilation and have Make read the generated `.d` files with `-include`. The minus tolerates missing lists on a first build. Generated build systems automate discovery; you still need to understand which files were read.

## Checkpoint

- [ ] A fresh build creates the directory, two objects, ELF, map and binary. The next make runs no compilation, linking or conversion.
- [ ] Touching C schedules only C compilation, linking and conversion. Touching the linker script schedules only linking and conversion.
- [ ] My A5 memory and return-value checks still pass in a fresh QEMU session.
- [ ] I can explain every input to the link and why the debugger and emulator open different outputs.

**If stuck.** “Missing separator” usually means spaces instead of a recipe tab. A successful but stale build points to a missing dependency. Make does not automatically track changes to flags; after changing them use `make -B` for a forced rebuild. [GNU Make manual](https://www.gnu.org/software/make/manual/).

## Handoff · Keep the reasoning, change the machinery

Your tiny runtime prepared memory and called C. It did not configure a physical board, implement USB, handle arbitrary faults or provide a general bootloader. On the Pico, built-in ROM selects an image and the SDK supplies board-specific startup. We will delegate those jobs intentionally. Do not copy the AN505 binary or linker script to the Pico.

## Challenge · Audit the handoff

Switch from `lab/` to the sibling `minios/` directory for this check. If it has not been built yet, return here after 01’s first compile. In the Pico build, find the application object in `build/compile_commands.json`, then find the linked main in `build/minios.dis`. Compare with your lab map. Name one piece of code you wrote that the SDK now provides, one new service the lab never needed, and one C decision that still belongs to you. If you used `build-arm/` in 01, substitute it for `build/` in both paths.

> **For a tutor** — Review my dry-run output against a single changed prerequisite. Ask which edge is missing or unnecessary, without supplying my Makefile.
