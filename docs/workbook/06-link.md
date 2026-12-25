# 06 · Link one Rust function into the C firmware

**Starting point.** The Pico 2 or 2 W is in Arm mode. A CMake executable named `minios` links `pico_stdlib` and uses USB stdio. Its C console currently prints a line's length and beat count after Enter. `rust/shell_core` is a separate, tested `#![no_std]` library with no board dependencies. Use Rust 2024 edition. The shell's grammar is irrelevant for this build experiment.

## First prove the build path

A symbol is the name the linker uses to connect a call with its definition. An ABI is the agreement about where arguments and return values go, including which registers to use. The right symbol with a different ABI can still be wrong. Build a single Rust static archive, let the SDK own startup and the final link, and call one parameterless Rust function from C. Leave the line buffer in C for now.

### Reconstruct the route from the call site

Imagine `uint32_t sensor_id(void);` in a C header. A C file that calls it can compile without a definition. The declaration tells the compiler how to generate a call; the object still needs a symbol. An archive (`.a`) is a collection of object members with an index. When the linker considers a static archive, unresolved references can cause it to pull in the members that define them. Providing an archive doesn't mean every member runs, or even that every member is included. This is why the order of object and library inputs can matter.

```text
C declaration → C object needs sensor_id ─────┐
                                               ├─ final linker → one ELF
Rust definition → object in archive defines it ┘
```

There are three separate agreements:

| Agreement | What can go wrong | What to inspect |
|---|---|---|
| Name | Rust encodes a module path into a symbol C doesn't request | Compare undefined and defined names with `nm` |
| Calling convention and types | A caller expects a 32-bit result while the callee returns a different representation | Compare both signatures, CPU and ABI flags; a name match doesn't type-check them |
| Runtime | Both sides expect someone else to provide startup or failure handling | Identify who reaches `main` and where a Rust panic ends |

A4 tells us where to look for a simple 32-bit integer result: r0. A version function removes all pointer and lifetime questions. If even that fails, don't debug tokenization. If it succeeds, it still hasn't exercised a floating-point parameter or a slice.

### CPU capability versus permission to use a register

Two compilers can target the same instruction set yet disagree about where an argument lives. Think of a floating-point parameter passed as bits in a general register versus in a floating-point register. The callee cannot discover which one the caller chose by inspecting the value. Hardware support tells you which arithmetic is possible; the **procedure call standard** tells separately compiled functions how to meet. This matters even in an integer project: linkers may reject inconsistent object attributes.

### Determine the actual target

Use the firmware directory containing `CMakeLists.txt` for all commands. If the extension uses `build/`, replace every `build-arm` below with `build`, including Cargo’s target directory. Do not select the Rust ABI from the A-series lab flags.

Inspect the compile command for **your main C source** in `build-arm/compile_commands.json`, or in a verbose rebuild of your own build directory. Use `cmake --build build-arm --verbose` after touching that source. If unchanged files produce no command, use Ninja's `ninja -C build-arm -t commands`. Look for Cortex-M33, Thumb, and `-mfloat-abi=...`.

| Arm GCC float ABI | Rust target for this M33 |
|---|---|
| `softfp` or `soft` | `thumbv8m.main-none-eabi` |
| `hard` | `thumbv8m.main-none-eabihf` |

`softfp` may use hardware arithmetic while still passing floating-point arguments by the base convention. The CPU having an FPU does not settle the choice. If the flag is missing, run `arm-none-eabi-readelf -A` on the project's compiled main object. Look for `Tag_ABI_VFP_args: VFP registers` for hard float. To resolve uncertainty, rerun the same compiler with the exact CPU, architecture, FPU and ABI flags from the C line and `-dM -E -x c /dev/null`. Look for `__ARM_PCS_VFP`, the hard-float calling convention marker. Use the actual cross-compiler, not the host compiler. Stop if your project is targeting RISC-V or an RP2040.

**Read one actual example.** The Pico 2 greeting build in this project recorded `-mcpu=cortex-m33 -mthumb -march=armv8-m.main+fp+dsp … -mfloat-abi=softfp`. The architecture name selects the Armv8-M Mainline family. `+fp` permits floating-point instructions; `softfp` selects the base calling convention. That combination maps to the row **without** `hf`. Read your own line before deciding. `readelf -A` shows architecture-specific attributes, not program headers. In the compiler fallback, `-E` stops after preprocessing, `-dM` lists predefined macros, and `-x c /dev/null` supplies an empty C input so you see the compiler's settings rather than your project's definitions.

**Choose one target.** The assignment below is for `soft` or `softfp`. For `hard`, replace the value with `thumbv8m.main-none-eabihf`. The shell stores the choice silently; this does not configure CMake.

```sh
RUST_TARGET=thumbv8m.main-none-eabi
```

**Install and verify.** `target add` installs support for the selected target. `target list --installed` prints installed targets; find the exact triple you chose.

```sh
rustup target add "$RUST_TARGET"
rustup target list --installed
```

Set the variable to the matching row each time you open a new shell, or put the selected triple in the project build settings. Check the [Rust target notes](https://doc.rust-lang.org/rustc/platform-support/thumbv8m.main-none-eabi.html) and [Arm ABI overview](https://doc.rust-lang.org/rustc/platform-support/arm-none-eabi.html).

## Challenge A · A board-facing wrapper

From `minios/`, run `cargo new --lib --vcs none rust/shell_ffi` once to create the wrapper crate beside `shell_core`. Keep the two crates independent with **no parent Cargo workspace** for this exercise. Open `rust/shell_ffi/Cargo.toml`. Keep `[package]`, add the missing tables below and merge the dependency into the existing `[dependencies]` table instead of repeating its heading. Keep its package name `shell_ffi`.

**Read the manifest as a set of consumers.** Cargo normally makes a Rust library for another Rust compilation. Here the final consumer is the SDK's native linker, so request a `staticlib` suitable for it. In TOML, bracket headings set the table for the keys below; a quoted string is one value, square brackets on the right form a list, braces an inline table. A path dependency is relative to **this manifest**, not the terminal: `..` goes up from `shell_ffi` to `rust`. The release profile affects `--release` builds of this root package. The dependency declares that the wrapper may use the parser; an unused parser need not be present in the final firmware yet.

```toml
[lib]
crate-type = ["staticlib"]

[dependencies]
shell_core = { path = "../shell_core" }

[profile.release]
panic = "abort"
```

In `rust/shell_ffi/src/lib.rs` replace the generated sample. Use `#![no_std]`. Add one `#[panic_handler]` taking `&core::panic::PanicInfo<'_>` and returning `!`, Rust's “never returns” type. For this exercise, a permanent loop containing `core::hint::spin_loop()` is adequate. It freezes foreground progress if a panic occurs. Keep that behavior out of the tested library and never use panic to report user errors. A panic handler is still required with abort semantics. Do not define another startup routine.

**Understand the failure path.** A Rust panic is a failure of an assumption inside the program, not a normal `Err`. On a desktop Rust may unwind, walking back through stack frames and running cleanup code. We choose no unwinding here; `panic = "abort"` doesn't supply a board-specific destination. The handler is that destination. The signature shape is `fn name(info: &core::panic::PanicInfo<'_>) -> !`; `'_` lets Rust infer the borrow lifetime. Prefix an unused binding with `_`. An unconditional `loop { … }` with no exit can have type `!` because execution never reaches a following expression. `spin_loop()` is a processor hint, not a loop by itself, and does not restart the chip.

**Separate three spellings.** `pub` is Rust visibility. Normally the compiler can encode extra identity into the link name (mangling). `#[unsafe(no_mangle)]` asks for exactly the written name and makes you responsible for avoiding symbol collisions across the program. `extern "C"` selects the target C calling convention. The final expression can be an integer literal without a semicolon, as in 05. On the C side `(void)` explicitly says “no parameters” in C11.

Export a deliberately unique symbol that returns a version number, for example 17.

```rust
// SAFETY: this project reserves this symbol for a single definition.
#[unsafe(no_mangle)]
pub extern "C" fn minios_shell_version() -> u32 {
    /* choose your version */
}
```

The attribute preserves the link name. The ABI is selected by `extern "C"`. On the C side, include `<stdint.h>` and declare `uint32_t minios_shell_version(void);` in a new `shell_ffi.h` beside `minios.c`. Include `"shell_ffi.h"` in `minios.c`. Use the result in your existing line inspector, printing it with `PRIu32` from `<inttypes.h>`.

Build only the wrapper for the device. Run these commands from the firmware project root with your chosen target.

**Build the archive.** `--manifest-path` selects the wrapper crate. `--release` uses its release profile, `--target` selects the Arm target and `--target-dir` sets the output root. Cargo places the archive under the target triple and `release/`.

```sh
cargo build --manifest-path rust/shell_ffi/Cargo.toml --release --target "$RUST_TARGET" --target-dir build-arm/cargo
```

**Inspect the archive.** `nm -g` lists external symbols. `--defined-only` excludes unresolved references. The pipe sends the list to `grep`, which prints only names matching the version function.

```sh
arm-none-eabi-nm -g --defined-only "build-arm/cargo/$RUST_TARGET/release/libshell_ffi.a" | grep minios_shell_version
```

You want one defined function symbol, typically marked `T`. If GNU tools are not in your PATH, use the directory containing the SDK's `arm-none-eabi-gcc`. The archive is an intermediate artifact. Only the linked firmware goes on the board.

## Give the build graph a second producer

Before changing CMake, imagine deleting the archive after a successful manual build. What rule recreates it? What tells the final linker to consume it? These are independent questions. A file left behind by a manual command can mask the first omission. A correctly refreshed archive sitting unused on disk can mask the second.

Read the upcoming CMake block in three parts:

1. **Resolve names at configure time.** `find_program` looks for a host executable. `${CMAKE_BINARY_DIR}` expands to the build tree and `${CMAKE_SOURCE_DIR}` to the source root. `${RUST_TARGET}` is expanded by CMake, not by your shell. Reconstruct the archive path by comparing it to the standalone command's output path.
2. **Teach Ninja what rule can produce the file.** The custom target is an action, like a phony Make target. Cargo knows the Rust source graph and checks it on each invocation. `BYPRODUCTS` associates the resulting path with that action; it does not itself run Cargo. A plain relative path could resolve differently in the build tree, hence the explicit directories.
3. **Connect action and output.** A target dependency orders the work. Passing the archive as a link input resolves symbols and lets changes to that file trigger another link. Neither step substitutes for the other.

## Challenge B · Make CMake own the build order

For this lesson use the same build folder for Cargo and CMake. Set `RUST_TARGET` in CMake to your checked triple, either with `set` or by configuring with `-DRUST_TARGET="$RUST_TARGET"`. A shell variable and a CMake variable are separate. Open `CMakeLists.txt` and insert the following build wiring after `add_executable`, before `pico_add_extra_outputs`. Keep the same plain `target_link_libraries` style as the generated SDK project. This is infrastructure for the exercise.

```cmake
find_program(CARGO_BIN cargo REQUIRED)
set(archive "${CMAKE_BINARY_DIR}/cargo/${RUST_TARGET}/release/libshell_ffi.a")
add_custom_target(rust_shell
    COMMAND "${CARGO_BIN}" build --release --target "${RUST_TARGET}"
            --manifest-path "${CMAKE_SOURCE_DIR}/rust/shell_ffi/Cargo.toml"
            --target-dir "${CMAKE_BINARY_DIR}/cargo"
    BYPRODUCTS "${archive}"
    WORKING_DIRECTORY "${CMAKE_SOURCE_DIR}"
    VERBATIM)
add_dependencies(minios rust_shell)
target_link_libraries(minios "${archive}")
```

**Read the wiring.** `find_program` locates Cargo. `set` names the archive expected from the standalone build above. `add_custom_target` runs Cargo from `WORKING_DIRECTORY` on each build; Cargo decides what needs recompiling. `BYPRODUCTS` tells Ninja which rule produces the archive. `VERBATIM` preserves command arguments when CMake generates the build rules.

**Order versus linkage.** `add_dependencies` makes the Rust build happen before the firmware target. `target_link_libraries` actually passes the archive to the linker.

Use CMake 3.18 or newer for `find_program(... REQUIRED)`. Save the files. If you did not set the triple inside `CMakeLists.txt`, pass it to the existing CMake build directory from `minios/`:

```sh
cmake -S . -B build-arm -DRUST_TARGET="$RUST_TARGET"
```

**Build the firmware.** This command should now invoke Cargo as part of the build. Flash the resulting UF2 and reconnect as in 01. Send one printable line followed by Enter.

```sh
cmake --build build-arm
```

If VS Code cannot locate Cargo, restart it after installing Rust or launch it from a shell where `cargo --version` works.

## Transfer · Replace Rust with a generated C library

Suppose a code generator now writes a native archive. Which checks survive? To make the distinction concrete, change only your version number as in the checkpoint. Compare the archive's `nm` row, the final ELF's `arm-none-eabi-objdump -d build-arm/minios.elf` listing at the version function and the board output.

**Check your reasoning.** The name and its `T` can remain identical when the function changes. The linked instructions or referenced constant should implement the new value; only the live response checks deployment. The producer's command changes for a different language, but name, ABI, build order and the three observations still matter.

## Checkpoint

- [ ] The standalone archive has the expected name and symbol. `cmake --build build-arm` produces a new ELF and UF2.
- [ ] Typing a line on USB prints the version you chose alongside the C diagnostics.
- [ ] Change only the Rust return value, rebuild with CMake alone and reflash. The reported value changes. This proves the final link is refreshed.
- [ ] The desktop `shell_core` tests still pass. You can explain who calls `main` and why a second firmware entry point would be wrong.

**If stuck.** Unresolved symbol means check spelling, archive selection and link order. A VFP register mismatch means compare the table with the actual flags and rebuild into a clean folder. A missing panic handler concerns the final Rust archive. A host test failing to link after adding it often means you tested the board wrapper instead of the portable crate.

**References.** [Static libraries](https://doc.rust-lang.org/reference/linkage.html), [panic handlers](https://doc.rust-lang.org/nomicon/panic-handler.html), [Rust 2024 unsafe attributes](https://doc.rust-lang.org/edition-guide/rust-2024/unsafe-attributes.html), [CMake custom targets](https://cmake.org/cmake/help/latest/command/add_custom_target.html).

> **For a tutor** — I have a C-owned Pico 2 firmware and a no_std Rust staticlib. Help me isolate the first failing step among compilation, symbol export, ABI, final link and deployment. Ask for the main C flags and exact first error. Do not generate a replacement project.
