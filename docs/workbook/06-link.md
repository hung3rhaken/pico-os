# 06 · Link one Rust function into the C firmware

**Starting point.** The Pico 2 or 2 W is in Arm mode. A CMake executable named `minios` links `pico_stdlib` and uses USB stdio. Its C console currently prints a line's length and beat count after Enter. `rust/shell_core` is a separate, tested `#![no_std]` library with no board dependencies. Use Rust 2024 edition. The shell's grammar is irrelevant for this build experiment.

## First prove the build path

A symbol is the name the linker uses to connect a call with its definition. An ABI is the agreement about where arguments and return values go, including which registers to use. The right symbol with a different ABI can still be wrong. Build a single Rust static archive, let the SDK own startup and the final link, and call one parameterless Rust function from C. Leave the line buffer in C for now.

### Determine the actual target

Use the firmware directory containing `CMakeLists.txt` for all commands. If the extension uses `build/`, replace every `build-arm` below with `build`, including Cargo’s target directory. Do not select the Rust ABI from the A-series lab flags.

Inspect the compile command for **your main C source** in `build-arm/compile_commands.json`, or in a verbose rebuild of your own build directory. Use `cmake --build build-arm --verbose` after touching that source. If unchanged files produce no command, use Ninja's `ninja -C build-arm -t commands`. Look for Cortex-M33, Thumb, and `-mfloat-abi=...`.

| Arm GCC float ABI | Rust target for this M33 |
|---|---|
| `softfp` or `soft` | `thumbv8m.main-none-eabi` |
| `hard` | `thumbv8m.main-none-eabihf` |

`softfp` may use hardware arithmetic while still passing floating-point arguments by the base convention. The CPU having an FPU does not settle the choice. If the flag is missing, run `arm-none-eabi-readelf -A` on the project's compiled main object. Look for `Tag_ABI_VFP_args: VFP registers` for hard float. To resolve uncertainty, rerun the same compiler with the exact CPU, architecture, FPU and ABI flags from the C line and `-dM -E -x c /dev/null`. Look for `__ARM_PCS_VFP`, the hard-float calling convention marker. Use the actual cross-compiler, not the host compiler. Stop if your project is targeting RISC-V or an RP2040.

```sh
# Example only for a base-ABI (soft or softfp) build
RUST_TARGET=thumbv8m.main-none-eabi
rustup target add "$RUST_TARGET"
rustup target list --installed
```

Set the variable to the matching row each time you open a new shell, or put the selected triple in the project build settings. Check the [Rust target notes](https://doc.rust-lang.org/rustc/platform-support/thumbv8m.main-none-eabi.html) and [Arm ABI overview](https://doc.rust-lang.org/rustc/platform-support/arm-none-eabi.html).

## Challenge A · A board-facing wrapper

Run `cargo new --lib --vcs none rust/shell_ffi` from the firmware project root. Keep the two crates independent with **no parent Cargo workspace** for this exercise. Give the new crate these manifest settings, merging into existing tables. Keep its package name `shell_ffi`.

```toml
[lib]
crate-type = ["staticlib"]

[dependencies]
shell_core = { path = "../shell_core" }

[profile.release]
panic = "abort"
```

In `rust/shell_ffi/src/lib.rs` replace the generated sample. Use `#![no_std]`. Add one `#[panic_handler]` taking `&core::panic::PanicInfo<'_>` and returning `!`, Rust's “never returns” type. For this exercise, a permanent loop containing `core::hint::spin_loop()` is adequate. It freezes foreground progress if a panic occurs. Keep that behavior out of the tested library and never use panic to report user errors. A panic handler is still required with abort semantics. Do not define another startup routine.

Export a deliberately unique symbol that returns a version number, for example 17.

```rust
// SAFETY: this project reserves this symbol for a single definition.
#[unsafe(no_mangle)]
pub extern "C" fn minios_shell_version() -> u32 {
    /* choose your version */
}
```

The attribute preserves the link name. The ABI is selected by `extern "C"`. On the C side, include `<stdint.h>` and declare `uint32_t minios_shell_version(void);` in a small header. Use the result in your existing line inspector, printing it with `PRIu32` from `<inttypes.h>`.

Build only the wrapper for the device. Run these commands from the firmware project root with your chosen target.

```sh
cargo build --manifest-path rust/shell_ffi/Cargo.toml --release --target "$RUST_TARGET" --target-dir build-arm/cargo
arm-none-eabi-nm -g --defined-only "build-arm/cargo/$RUST_TARGET/release/libshell_ffi.a" | grep minios_shell_version
```

You want one defined function symbol, typically marked `T`. If GNU tools are not in your PATH, use the directory containing the SDK's `arm-none-eabi-gcc`. The archive is an intermediate artifact. Only the linked firmware goes on the board.

## Challenge B · Make CMake own the build order

For this lesson use the same build folder for Cargo and CMake. Set `RUST_TARGET` in CMake to your checked triple, either with `set` or by configuring with `-DRUST_TARGET="$RUST_TARGET"`. A shell variable and a CMake variable are separate. Insert the following build wiring after `add_executable`, before final output generation. Keep the same plain `target_link_libraries` style as the generated SDK project. This is infrastructure for the exercise.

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

Use current CMake (3.18 or newer for `find_program(... REQUIRED)`). A custom target invokes Cargo on each build. Cargo checks whether work is needed. `BYPRODUCTS` tells Ninja which rule produces the archive. Keep the CMake invocation at the firmware project root. If VS Code cannot locate Cargo, restart it after installing Rust or launch it from a shell where `cargo --version` works.

## Checkpoint

- [ ] The standalone archive has the expected name and symbol. `cmake --build build-arm` produces a new ELF and UF2.
- [ ] Typing a line on USB prints the version you chose alongside the C diagnostics.
- [ ] Change only the Rust return value, rebuild with CMake alone and reflash. The reported value changes. This proves the final link is refreshed.
- [ ] The desktop `shell_core` tests still pass. You can explain who calls `main` and why a second firmware entry point would be wrong.

**If stuck.** Unresolved symbol means check spelling, archive selection and link order. A VFP register mismatch means compare the table with the actual flags and rebuild into a clean folder. A missing panic handler concerns the final Rust archive. A host test failing to link after adding it often means you tested the board wrapper instead of the portable crate.

**References.** [Static libraries](https://doc.rust-lang.org/reference/linkage.html), [panic handlers](https://doc.rust-lang.org/nomicon/panic-handler.html), [Rust 2024 unsafe attributes](https://doc.rust-lang.org/edition-guide/rust-2024/unsafe-attributes.html), [CMake custom targets](https://cmake.org/cmake/help/latest/command/add_custom_target.html).

> **For a tutor** — I have a C-owned Pico 2 firmware and a no_std Rust staticlib. Help me isolate the first failing step among compilation, symbol export, ABI, final link and deployment. Ask for the main C flags and exact first error. Do not generate a replacement project.
