# 05 · Give the shell a grammar in Rust

**Starting point.** The Pico's C console delivers one length-delimited ASCII line of 0–63 bytes without CR or LF. It handles editing, overflow and bad bytes. The kernel has a 500 ms beat and a clock. In this lesson use your desktop alone. Rust will decide what the line means. C will later decide how to act on it.

## Make the parser a normal library

Install [Rust through rustup](https://rustup.rs/) and choose a current stable compiler with edition 2024 support. Add rust-analyzer if useful. From the project root run

```sh
rustc --version
cargo --version
cargo new --lib --vcs none rust/shell_core
cargo test --manifest-path rust/shell_core/Cargo.toml
```

Keep the default library type. Replace the sample code in `src/lib.rs`. Put `#![no_std]` at the top. That makes accidental dependencies on an OS or standard-library collections easier to spot. The host test harness can still run unit tests. Leave the firmware target off your global Cargo configuration so desktop tests stay native. Keep this crate independent of the future board-facing wrapper.

## Design the result before parsing

```rust
#![no_std]

#[derive(Debug, PartialEq, Eq)]
pub enum Command {
    Empty,
    Help,
    Status,
    Uptime,
    Period(u32),
}

/* design ParseError, then implement this signature */
pub fn parse(input: &[u8]) -> Result<Command, ParseError> {
    /* your work */
}
```

A slice `&[u8]` is a borrowed view with a length. It can refer to an empty buffer. `Period(u32)` carries its argument inside the variant. A `Result` makes the caller deal with the distinction between a command and a parse error. Return an owned decision, so nothing in it depends on the lifetime of the line.

## Challenge · Define the language precisely

Accept only printable ASCII. Reject any other byte as `Byte` before interpreting words. C checks this too, but the library should behave predictably in isolation. The 63-byte transport limit stays in C.

1. Ignore leading and trailing spaces. Treat repeated spaces as one separator. Input consisting entirely of spaces, or no input, yields `Empty`.
2. The case-sensitive words `help`, `status` and `uptime` take no arguments. Extra arguments yield `Args`. Unrecognized first words yield `Unknown` even if followed by arguments.
3. `period` needs exactly one argument. Wrong arity yields `Args`. Require only ASCII decimal digits. A sign, fraction or suffix yields `Number`. Leading zeroes are allowed.
4. Accept 100 through 2000 milliseconds inclusive. A digit-only value outside that interval, including integer overflow, yields `Range`. No input should panic.

Rust has convenient pieces you can explore separately. `core::str::from_utf8` validates bytes, `split_ascii_whitespace()` returns an iterator, `next()` returns an `Option`, and `parse::<u32>()` returns a `Result`. Whitespace splitting alone would accept a tab. An unsigned number parser may accept a leading plus. Decide where to enforce the narrower grammar. A small syntax example uses an unrelated token.

```rust
let mut words = "sample 42".split_ascii_whitespace();
assert_eq!(words.next(), Some("sample"));
```

## Drive it with examples

Write `#[test]` functions in a `#[cfg(test)] mod tests` in the same file. Import names with `use super::*;`. Byte strings such as `b"status"` provide input without heap allocation. One example of test syntax is

```rust
#[test]
fn spaces_are_idle() {
    assert_eq!(parse(b"   "), Ok(Command::Empty));
}
```

| Inputs, each tested separately | Expected decision |
|---|---|
| `b""`, `b"   "` | Empty |
| `b"  help "`, `b"status"`, `b"uptime"` | Help, Status, Uptime |
| `b"period  0100"`, `b"period 2000"` | Period(100), Period(2000) |
| `b"period 99"`, `b"period 2001"`, `b"period 4294967296"` | Range |
| `b"period -1"`, `b"period +100"`, `b"period 2s"` | Number |
| `b"period"`, `b"period x y"`, `b"status now"` | Args |
| `b"Help"`, `b"periodic 500"` | Unknown |
| `b"help\t"`, `b"\xff"` | Byte |

## Checkpoint

- [ ] Run `cargo test --manifest-path rust/shell_core/Cargo.toml`. All cases pass. Intentionally swap one expected error, observe a failing assertion, then restore it.
- [ ] Add three cases of your own. Include a very long string of digits and an all-zero argument.
- [ ] Run `cargo check --manifest-path rust/shell_core/Cargo.toml`. No SDK, allocator, heap collection, global mutable state or `unsafe` appears in the parser.
- [ ] Explain why `period x y` returns Args before checking the numeric value. Explain when the C line buffer can be reused.

**If stuck.** Print the first three iterator results inside a desktop test or assert each individually. Decide whether the failure is tokenization, dispatch, syntax or range. Do not use `unwrap()` on user input.

**Reference.** [The Rust Book on enums and matching](https://doc.rust-lang.org/book/ch06-00-enums.html) and [the Embedded Rust Book on no_std](https://doc.rust-lang.org/stable/embedded-book/intro/no-std.html).

> **For a tutor** — This is a pure no_std Rust parser with unit tests on the host. Help me reason about one failing grammar case or compiler diagnostic. Show unfamiliar syntax with an unrelated example. Leave the parser to me.
