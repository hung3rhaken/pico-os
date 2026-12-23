# 09 · Earn a reproducible first release

**Starting point.** Your Pico 2 Arm project builds a single `minios.uf2` from a C SDK application, a cooperative scheduler, a bounded USB reader and a Rust `no_std` static library. The CMake variable `RUST_TARGET` matches the compiler ABI. Rust recognizes `help`, `status`, `uptime` and `period N`. Valid periods are 100–2000 ms. Firmware accepts CR, LF or CRLF and emits one response line per nonempty command, with no prompt, echo or periodic output. Power-on defaults are 500 ms and a zero beat count.

## Challenge · Reproduce the release

Starting with a clean checkout, rebuild the firmware, run the native tests and collect the serial transcript below. Keep a separate verdict for each. If the checkout contains both projects, enter `minios/` after cloning or creating the worktree.

## Write down what you can prove

Give yourself three separate verdicts. Native tests exercise the language and scheduling logic. Cross-compiling proves the target artifacts link. A live board verifies the physical path including USB, the clock and flash deployment. Keep their results separate in your notes.

### 1 · Rebuild from source

Commit your C sources and headers, tests, CMake files, Cargo manifests and lockfiles, including those for both independent crates. Record SDK version, C compiler version, board ID, Rust version, target and installation steps. Keep paths, build folders, credentials and generated firmware out of source control. For a personal GitHub project, push the reviewed commit to your own repository when ready.

Clone your repository into a fresh directory, or use `git worktree add --detach ../minios-check HEAD` from your main checkout. Enter the fresh tree. Confirm that the SDK is installed with submodules and that CMake can find Cargo, Ninja and the Arm compiler. Reapply your documented environment settings, including the selected Rust target. A sample shell setup for a Pico 2 W using the **base ABI** follows. Substitute `pico2` for a plain Pico 2, and `thumbv8m.main-none-eabihf` for a verified hard-float C build.

```sh
RUST_TARGET=thumbv8m.main-none-eabi
rustup target add "$RUST_TARGET"
cargo test --locked --manifest-path rust/shell_core/Cargo.toml
cmake -S . -B build-arm -G Ninja -DPICO_BOARD=pico2_w -DRUST_TARGET="$RUST_TARGET" -DCMAKE_EXPORT_COMPILE_COMMANDS=ON
cmake --build build-arm
arm-none-eabi-size build-arm/minios.elf
```

Re-run your host `cc` test commands as well. If you created the example layout, these are the two starting points. Add a third command for the kernel service test, including the C files defining its functions and any required include paths.

```sh
mkdir -p build-host
cc -std=c11 -Wall -Wextra -Werror -Ikernel kernel/scheduler.c tests/test_scheduler.c -o build-host/test_scheduler
./build-host/test_scheduler
cc -std=c11 -Wall -Wextra -Werror -Iconsole console/line.c tests/test_line.c -o build-host/test_line
./build-host/test_line
```

Record `text`, `data` and `bss`. Initialized writable data typically consumes both an initial image in flash and space in RAM. Zero-initialized data needs RAM. The size report does not measure maximum stack usage. Use it to compare builds, not to promise a precise amount of free RAM.

### 2 · Repeat a black-box test

Flash the new UF2. For exact byte sequences, close other monitors, then optionally use a Python REPL in a temporary environment with [pySerial](https://pyserial.readthedocs.io/en/latest/shortintro.html). These host-only snippets let you send literal bytes without a terminal changing them.

```sh
python3 -m venv build-host/serial-env
build-host/serial-env/bin/python -m pip install pyserial
build-host/serial-env/bin/python -m serial.tools.list_ports
build-host/serial-env/bin/python
```

```python
import serial
port = serial.Serial("/dev/ttyACM0", 115200, timeout=1)  # replace the path
port.write(b"help\r\n")
port.readline()
```

A write returns the byte count locally. Read a line for each expected reply. A further read after all replies should time out with `b""`. Treat the response line endings LF and CRLF alike. Close with `port.close()`. Begin with a fresh connection and no half-typed command.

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

## Checkpoint

- [ ] A clean checkout builds without any source copied from an ignored folder. All native tests pass.
- [ ] The byte transcript matches, including the rejected valid-looking prefix. You can point to evidence that both languages are in the flashed image.
- [ ] A power cycle resets the interval. Reopening the terminal alone preserves it.
- [ ] Record one known limitation. Examples include polling power use, possible USB output latency, no protection between tasks and no persistent settings.
- [ ] Mark the checked commit with an optional Git tag such as `v0.1.0`. If a board test is pending, say so in the note.

**Optional GitHub Actions challenge.** Start by running native tests on a Linux runner. Then provision the same SDK and Arm tools in a second job, install the matching Rust target and upload ELF and UF2 as artifacts. The [Raspberry Pi SDK tools installer](https://github.com/raspberrypi/pico-sdk-tools) is one option. Check that a deliberately incorrect expectation fails the native job on a temporary branch. A hosted runner has no access to the board on your desk.

> **For a tutor** — My first Pico kernel release has native C tests, Rust tests, a mixed cross-build and a physical USB test. Help me determine which layer owns my first mismatch. Ask for the exact command, compiler flags or bytes sent and received. Keep the implementation mine.
