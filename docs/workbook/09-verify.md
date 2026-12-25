# 09 · Earn a reproducible first release

**Starting point.** Your Pico 2 Arm project builds a single `minios.uf2` from a C SDK application, a cooperative scheduler, a bounded USB reader and a Rust `no_std` static library. The CMake variable `RUST_TARGET` matches the compiler ABI. Rust recognizes `help`, `status`, `uptime` and `period N`. Valid periods are 100–2000 ms. Firmware accepts CR, LF or CRLF and emits one response line per nonempty command, with no prompt, echo or periodic output. Power-on defaults are 500 ms and a zero beat count.

## What does a green build actually rule out?

Suppose a teammate checks out the same commit and gets “header not found.” Your build still works. You may both be right: an untracked header, an old archive, a cached absolute path or a different installed SDK can all be invisible inputs. A clean checkout is an experiment that removes some of those explanations. It still shares host tools and often dependency caches, so it isn't a second independent machine.

Distinguish three goals. **Rebuildable** means the recorded inputs and tools suffice to produce a new artifact. **Behaviorally repeatable** means that artifact passes the specified probes. **Byte-for-byte reproducible** means separate outputs have identical bytes. Embedded paths, timestamps and tool versions can affect the last property without changing the protocol. Our release asks for the first two, not a claim about identical files.

| Deliberate fault to imagine | What might still pass? | Smallest useful check |
|---|---|---|
| A local header never committed | All tests in the original directory | Build in a fresh checkout |
| Two implementations assign different meanings to code 2 | Both sets of unit tests and the link | Send the command and inspect its effect |
| Old image installed | Every host command, possibly even unchanged protocol cases | Compare an observable distinguishing behavior or a temporary build marker as in 01 |
| Reader executes a valid prefix before rejecting the line | A check that only looks for an error message | Read the affected state after the rejection |

### Identify the inputs

Git stores snapshots of tracked files. `git status --short` distinguishes changes and untracked paths (`??`); ignored build products ordinarily don't appear. `git diff` shows unstaged edits, `git add path` stages a specific input, `git diff --cached` reviews what's staged and `git commit -m "Describe the change"` records that staged snapshot. Substitute real paths and a meaningful message. `git rev-parse HEAD` prints the current commit identifier. A detached worktree checks out that commit into another directory without carrying your pending edits or moving the branch.

Cargo's manifests describe allowed dependencies, while each independent root's `Cargo.lock` records a resolution. A lockfile doesn't pin the SDK, host compiler or board. Note `rustc --version`, `cargo --version`, `arm-none-eabi-gcc --version` and `cmake --version`, and capture the SDK version and board from configuration. Confirm the lockfiles exist after 05's tests and 06's build. If one is missing from the commit, correct the inputs in the original checkout before treating a clean test as release evidence.

## Challenge · Reproduce the release

Starting with a clean checkout, rebuild the firmware, run the native tests and collect the serial transcript below. Keep a separate verdict for each. Begin at the original checkout root; the next section tells you when to change directories.

## Write down what you can prove

Give yourself three separate verdicts. Native tests exercise the language and scheduling logic. Cross-compiling proves the target artifacts link. A live board verifies the physical path including USB, the clock and flash deployment. Keep their results separate in your notes.

### 1 · Rebuild from source

Commit your C sources and headers, tests, CMake files, Cargo manifests and lockfiles, including those for both independent crates. Record SDK version, C compiler version, board ID, Rust version, target and installation steps. Keep paths, build folders, credentials and generated firmware out of source control. For a personal GitHub project, push the reviewed commit to your own repository when ready.

Clone your repository into a fresh directory, or use `git worktree add --detach ../minios-check HEAD` from your main checkout. For that worktree command, run `cd ../minios-check/minios` from the original checkout root (`cd ../minios-check` if the firmware itself is the repository root). Run the remaining commands there. Confirm that the SDK is installed with submodules and that CMake can find Cargo, Ninja and the Arm compiler. Reapply your documented environment settings, including the selected Rust target. A sample shell setup for a Pico 2 W using the **base ABI** follows. Substitute `pico2` for a plain Pico 2, and `thumbv8m.main-none-eabihf` for a verified hard-float C build.

**Prepare the target.** Check the triple against 06 before running the assignment. `rustup` installs the target support; it does not switch your desktop tests to Arm.

```sh
RUST_TARGET=thumbv8m.main-none-eabi
rustup target add "$RUST_TARGET"
```

**Run the Rust tests on the host.** `--locked` makes Cargo fail if it would need to change the lockfile. Record the test verdict independently of the firmware build.

```sh
cargo test --locked --manifest-path rust/shell_core/Cargo.toml
```

**Configure the firmware.** Check `PICO_BOARD` before running this example. The `-D` options pass the board, the selected Rust target and the compile-command export setting into CMake.

```sh
cmake -S . -B build-arm -G Ninja -DPICO_BOARD=pico2_w -DRUST_TARGET="$RUST_TARGET" -DCMAKE_EXPORT_COMPILE_COMMANDS=ON
```

**Build, then measure.** `cmake --build` creates the firmware. Only after it succeeds, run `arm-none-eabi-size` on that ELF.

```sh
cmake --build build-arm
```

```sh
arm-none-eabi-size build-arm/minios.elf
```

**Interpret an illustrative row.** Suppose `text=12000 data=120 bss=900`, in bytes. In the simple A5 model the initial image accounts for roughly 12120 bytes and static writable storage for 1020. Adding the three columns does **not** give either budget. A 40-byte zero-initialized array may add about 40 bytes to RAM without adding 40 bytes to the image. Initialize it with nonzero bytes and a template may be needed too. Real SDK sections, padding and code copied to RAM complicate these estimates; inspect the map for placement. A UF2's file size includes packaging, not just program bytes.

Record `text`, `data` and `bss`. Initialized writable data typically consumes both an initial image in flash and space in RAM. Zero-initialized data needs RAM. The size report does not measure maximum stack usage. Use it to compare builds, not to promise a precise amount of free RAM.

Re-run your host `cc` test commands as well. If you created the example layout, use all three tests below. Adjust paths if you chose a different layout in 08.

Each `cc` line builds a host test. The next line runs that executable. Stop on a compiler error rather than running an older executable. Record each result separately.

```sh
mkdir -p build-host
```

**Scheduler.**

```sh
cc -std=c11 -Wall -Wextra -Werror -Ikernel kernel/scheduler.c tests/test_scheduler.c -o build-host/test_scheduler
./build-host/test_scheduler
```

**Line reader.**

```sh
cc -std=c11 -Wall -Wextra -Werror -Iconsole console/line.c tests/test_line.c -o build-host/test_line
./build-host/test_line
```

**Kernel services.**

```sh
cc -std=c11 -Wall -Wextra -Werror -Ikernel kernel/scheduler.c kernel/kernel.c tests/test_kernel.c -o build-host/test_kernel
./build-host/test_kernel
```

### 2 · Repeat a black-box test

### Treat the host probe as a small utility

A black-box test controls inputs and checks outputs without looking inside the implementation. A terminal is convenient for conversation but can translate Enter, buffer a line or process Delete itself. Here the host utility constructs **bytes**, sends them and measures what comes back. A Python `b"…"` literal contains bytes; `+` joins sequences and `*` repeats one. `\r` is 13, `\n` is 10, `\x00` is zero. Python's `\x` consumes exactly two hex digits, unlike C's escape in 04.

Predict the dangerous case before running it: `period 200` is ten bytes. Add 53 spaces and the payload fits. Add 54 and it doesn't. Spaces alone don't change the Rust grammar, so the two cases isolate the C framing limit. Starting at 1000 makes accidental acceptance of 200 visible. With 200 already selected, a faulty update could hide behind the same displayed number.

`readline()` waits for LF or the timeout. A nonempty partial reply without LF is not a complete response. An empty result means no bytes **during that interval**, not a proof of permanent silence. If a probe leaves an extra response queued, the next test can appear to pass for the wrong reason. Drain the expected replies, check for extras, and isolate the first mismatch before continuing.

Flash the new UF2. For exact byte sequences, close other monitors, then optionally use a Python REPL in a temporary environment with [pySerial](https://pyserial.readthedocs.io/en/latest/shortintro.html). These host-only snippets let you send literal bytes without a terminal changing them.

**Shell — prepare a host-only environment.** `-m venv` creates it. The next line runs that environment’s package installer, so no activation step is needed.

```sh
python3 -m venv build-host/serial-env
build-host/serial-env/bin/python -m pip install pyserial
```

**Shell — identify the board.** `serial.tools.list_ports` prints the available device paths. Note the Pico’s path for the Python example below.

```sh
build-host/serial-env/bin/python -m serial.tools.list_ports
```

**Shell — start the interpreter.** Wait for the `>>>` prompt. The remaining lines are Python, not shell commands.

```sh
build-host/serial-env/bin/python
```

**Python — open the port.** Replace `/dev/ttyACM0` with the device you found. `115200` is the serial rate setting and `timeout=1` limits a read to one second.

```python
import serial
port = serial.Serial("/dev/ttyACM0", 115200, timeout=1)  # replace the path
```

**Python — send one command and read its response.** `write` sends the bytes, including CR and LF. The number printed by Python is a local byte count. Only `readline()` shows the board’s reply.

```python
port.write(b"help\r\n")
port.readline()
```

For each table row, put the entire byte expression inside `port.write(...)`, then run `port.readline()` once per expected line. For the split row, issue two separate writes with a timed-out read between them. Read a line for each expected reply. A further read after all replies should time out with `b""`. Treat the response line endings LF and CRLF alike. Close with `port.close()`. Begin with a fresh connection and no half-typed command.

| Send in order | Expect in order |
|---|---|
| `b"\r\nhelp\r\n"` | One help line listing the four commands and interval bounds |
| `b"period 1000\nstatus\n"` | `ok` then `period=1000 beats=…` |
| `b"period 99\nstatus\n"` | `err range` then period still 1000 |
| `b"period 200" + b" " * 54 + b"\n"` | Exactly 64 bytes before LF, so `err long` |
| `b"status\n"` | Still 1000, proving the overlong prefix never executed |
| `b"sta\x00tus\nhelp\n"` | `err byte` then one help line |
| `b"stax\x7ftus\n"` | Current status |
| `b"upt"` then a pause, then `b"ime\n"` | Silence during pause, one uptime afterward |

Collect two status samples several seconds apart while sending nothing in between. Check that the count advanced at about the configured interval. This tests that a quiet terminal does not stall the scheduler. Repeat after disconnecting and reopening the **terminal program** without unplugging the board. The firmware should retain the period if the terminal did not reset the device.

### 3 · Keep a release note

```text
Commit / board / SDK / compiler / Rust target
Host C tests / Rust tests / clean cross-build
First failing input, if any / expected / actual
UF2 successfully flashed / live USB transcript
Known limits / one next experiment
```

## Transfer · Design a regression test that can fail

Choose a rejected command and invent an implementation that returns the right error but silently moves the next deadline. Could the transcript alone reveal it?

**Check your reasoning.** A later status might show the same period and a plausible count. Add the precise before-and-after deadline assertion to the fake-clock test in 08. Keep the end-to-end transcript for the parts it actually tests. If the live image has no distinguishing feature, record which UF2 you copied and the behavior you observed; don't claim the transcript alone identifies a unique commit. To port this host utility to Rust, preserve the byte fixtures, response boundaries and timeout policy before choosing a serial library.

## Optional practice · Reuse the parser in a desktop utility

Instead of sending commands to the board, make a **dry-run** tool that reads one argument and reports the parser's decision. No serial port or embedded target is needed. This is a second consumer of the same Rust library. Try it separately from the clean release check, in your normal working checkout. From `minios/` create `rust/shell_core/examples/` and a file `inspect.rs` inside it. Cargo treats a file here as a separate desktop executable that can import the library by its crate name.

A normal desktop example can use `std` even though its dependency uses `no_std`. Here are the pieces to reason about:

- `fn main() { … }` is the desktop entry point. The OS supplies arguments. `std::env::args().nth(1)` skips the executable name and returns `Option<String>` for the first user argument. Use ordinary Unicode terminal text for this exercise. No argument is different from one quoted empty argument.
- A `String` owns its text buffer. In a `Some(line)` arm, `line.as_bytes()` lends its UTF-8 bytes. The library function is `shell_core::parse`. Think about when the owned text can be dropped, and why that doesn't invalidate the result.
- `println!("{:?}", value);` uses the `Debug` formatting trait introduced in 05. Choose a useful usage message for `None`. Do not initialize a clock, strip spaces yourself or duplicate the grammar.

**Your task.** Wire those pieces together. From `minios/` run the following after saving. `--example` selects the executable; `--` ends Cargo's arguments. The shell quotes keep both words in one argument; the quote characters themselves are not passed.

```sh
cargo run --manifest-path rust/shell_core/Cargo.toml --example inspect -- "period 250"
```

Predict the decision, then compare with the library test and the live shell. Try `"period +250"`, `""` and omitting the argument. An unquoted `period 250` arrives as **two** arguments; a utility using only the first will see an incomplete command. Decide whether to reject extra arguments. Explain why this host tool can report a proposed change but can never prove a task on the Pico changed period.

## Checkpoint

- [ ] A clean checkout builds without any source copied from an ignored folder. All native tests pass.
- [ ] The byte transcript matches, including the rejected valid-looking prefix. You can point to evidence that both languages are in the flashed image.
- [ ] A power cycle resets the interval. Reopening the terminal alone preserves it.
- [ ] Record one known limitation. Examples include polling power use, possible USB output latency, no protection between tasks and no persistent settings.
- [ ] Mark the checked commit with an optional Git tag such as `v0.1.0`. If a board test is pending, say so in the note.

**Optional GitHub Actions challenge.** Start by running native tests on a Linux runner. Then provision the same SDK and Arm tools in a second job, install the matching Rust target and upload ELF and UF2 as artifacts. The [Raspberry Pi SDK tools installer](https://github.com/raspberrypi/pico-sdk-tools) is one option. Check that a deliberately incorrect expectation fails the native job on a temporary branch. A hosted runner has no access to the board on your desk.

> **For a tutor** — My first Pico kernel release has native C tests, Rust tests, a mixed cross-build and a physical USB test. Help me determine which layer owns my first mismatch. Ask for the exact command, compiler flags or bytes sent and received. Keep the implementation mine.
