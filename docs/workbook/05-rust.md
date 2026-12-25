# 05 · Give the shell a grammar in Rust

**Starting point.** The Pico's C console delivers one length-delimited ASCII line of 0–63 bytes without CR or LF. It handles editing, overflow and bad bytes. The kernel has a 500 ms beat and a clock. In this lesson use your desktop alone. Rust will decide what the line means. C will later decide how to act on it.

## What should cross the language boundary?

The C reader has already decided **where** a message ends. Suppose a desktop tool wants to check a script of commands without a USB device. It needs the same answer to “does this line mean anything?” but should never change a running clock. Put recognition in a function whose result depends only on the supplied bytes. A test and a board adapter can then call that same function.

Compare three shapes of data:

| Rust spelling | What it means | What copying the view would do |
|---|---|---|
| `[u8; 4]` | An array of four unsigned bytes, stored by value | Copy the four bytes |
| `&[u8]` | A shared reference to a slice, a sequence with a runtime length | Copy the view, not its backing bytes |
| `&str` | A shared view of valid UTF-8 text | Still refers to the same storage, with a stronger validity guarantee |

`b"ping"` is a reference to a four-byte array; it can be used where a byte slice is expected. No hidden final zero. The **owner** keeps the storage alive. A **borrow** permits temporary use without transferring ownership. In safe Rust the compiler rejects changing ordinary bytes through another path while a shared borrow will still be used. The C caller we'll meet later has to uphold that rule itself.

### Read a small Rust function first

Read this unrelated utility on paper. It reports the first byte of a packet if one exists.

```rust
fn first_byte(packet: &[u8]) -> Option<u8> {
    match packet.first() {
        Some(byte) => Some(*byte),
        None => None,
    }
}
```

`fn` introduces a function. Rust writes the name before the parameter type, then `->` and the result type. `Option<T>` is an enum: either `Some` carrying a T, or `None`. `first()` returns `Option<&u8>` because the element belongs to the array. `match` chooses an arm by shape and binds the inside value to a name. `*byte` reads through the reference; this small integer is copied. The final expression without a semicolon becomes the return value. A trailing semicolon there would discard it and leave the unit value `()`.

Trace `b""` and `b"\x00A"`. The answers are `None` and `Some(0)`. Zero isn't absence. The copied byte can outlive the packet; a returned `&u8` could not outlive its storage. This is the same design question as C's timeout versus a real byte, with an explicit type instead of a reserved number.

## Make the parser a normal library

Install [Rust through rustup](https://rustup.rs/) and choose a current stable compiler with edition 2024 support. Add rust-analyzer if useful. From `minios/`, run the block below. `cargo new` creates the library folder, manifest and sample source; run that line only once. The first test run checks Cargo’s sample, not your parser. If the crate already exists, skip creation and inspect its contents before editing.

**Check the host tools.** Expect a compiler version from `rustc` and a package manager version from `cargo`.

```sh
rustc --version
cargo --version
```

**Create once.** `--lib` requests a library, `--vcs none` avoids a nested repository and the final argument names the new folder.

```sh
cargo new --lib --vcs none rust/shell_core
```

**Run the sample tests.** `--manifest-path` tells Cargo which crate to test from `minios/`. Look for `test result: ok`. Repeat this command after replacing the sample to test your own code.

```sh
cargo test --manifest-path rust/shell_core/Cargo.toml
```

Keep the default library type. Open `rust/shell_core/src/lib.rs`. Replace Cargo’s sample with the skeleton below, including `#![no_std]` just once. It will not compile until you supply the missing type and function body. Keep the later test module in this file too. That makes accidental dependencies on an OS or standard-library collections easier to spot. The host test harness can still run unit tests. Leave the firmware target off your global Cargo configuration so desktop tests stay native. Keep this crate independent of the future board-facing wrapper.

## Design the result before parsing

### Decode the skeleton

Cargo builds a **crate**, Rust's compilation unit. The manifest `Cargo.toml` names the package, edition and dependencies; `src/lib.rs` is the library root. A leading `#![...]` attribute applies to the crate. `no_std` removes the automatic dependency on the standard library but leaves `core`: slices, iterators, integer arithmetic and results are still available. We won't need a heap allocator. Tests can still use the host test runner.

`pub` makes an item accessible outside its module. An enum value is **one alternative with its associated data**, not a record with every possible field. `Command::Period(250)` is the Period alternative holding a `u32`, an unsigned 32-bit integer. `Result<T, E>` is either `Ok(T)` or `Err(E)`. Unlike `Option`, it can say why something failed. Deriving `Debug` lets tests display values; `PartialEq` and `Eq` provide equality for these variants. A trait describes behavior a type supports; `derive` asks the compiler to generate it from the fields. Give your public error type comparable traits so whole results can be checked.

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

## Work through a different grammar

Suppose a utility accepts only `slot N`. Think of input as a succession of views, not a series of new strings. For bytes spelling `" slot  007 "`, valid UTF-8 borrows the same storage. A word iterator then yields `Some("slot")`, `Some("007")`, `None` on three successive calls. Converting the second word to a number produces 7, losing the leading zeroes. If those zeroes mattered, you would have to check them **before** conversion.

Here's an independent exercise in error conversion. Read the following as the body of a scratch function `fn number(packet: &[u8]) -> Result<u32, &'static str>`, not as the body of the shell parser:

```rust
let text = core::str::from_utf8(packet).map_err(|_| "encoding")?;
let value = text.parse::<u32>().map_err(|_| "integer")?;
Ok(value)
```

`let` binds a name, immutable unless declared `mut`. The path `core::str::from_utf8` names a function in a module. `map_err` changes just the failure type; `|_| "encoding"` is a tiny anonymous function that ignores its argument and returns a string literal, valid for the program's lifetime (`'static`). The question mark yields the successful value or returns an error early from the enclosing function. `::<u32>` selects the desired numeric type. For `b"42"` the last expression is `Ok(42)`. For `b" 42"` decoding succeeds but parsing the entire untrimmed text fails. For `b"\xff"` the second line isn't reached.

This example deliberately collapses errors. Your shell cannot. `4294967296` exceeds `u32::MAX` (2³² − 1), whereas `12x` is not decimal syntax at all. Both can fail a numeric conversion. Likewise a tab is valid UTF-8 but not printable ASCII. Decide which distinctions must survive before calling a convenient library function.

### Understand where a borrow ends

Read this as a separate desktop test fragment, not parser code. `let mut` allows the owner to change its array. The reference `view` lets someone inspect the bytes.

```rust
let mut storage = [7u8, 8];
let view = &storage[..];
let saved = first_byte(view);
storage[0] = 9;
assert_eq!(saved, Some(7));
```

`7u8` fixes the element type and `[..]` selects the whole slice. The last use of `view` is the call. The result holds a number, so changing the array afterward is fine. Imagine adding `assert_eq!(view[0], 9);` after the assignment. That would keep the shared borrow in use across a conflicting write, which safe Rust rejects. If trying this in the sample crate, include the earlier `first_byte` function alongside the test. Remove the deliberately conflicting line before continuing. This compiler check is part of what we'll have to justify manually for raw C memory in 07.

### Small tools for inspecting a view

- `input.len()` counts bytes. `input.iter()` visits references. `for &byte in input { … }` copies each byte into a local binding. A pattern such as `&byte` takes apart a reference; it doesn't mutate the input.
- `(10..=20).contains(&n)` includes both endpoints. `b'0'` is a byte literal, unlike the text string `"0"`. A byte's `is_ascii_digit()` recognizes 0–9.
- `word.bytes().all(|b| b.is_ascii_digit())` tests each byte. It also returns true on an empty iterator: no counterexample was found. Never infer that a required word was present from that test alone.
- `match` arms can also recognize literals and tuples such as `(Some("slot"), None)`. A final `_` matches anything remaining. Use exhaustive alternatives when adding a variant should force you to revisit the decision.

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

### Practise the library pieces before combining them

Try the two iterator lines above inside a `#[test]` function as described below. `mut` is needed because `next()` advances the iterator, not because it edits the text. Predict two more calls, then use `assert_eq!` to verify your guesses. The exclamation mark marks a macro: it can report both expressions on failure. Try removing `mut` once; read which binding the diagnostic says would have to be borrowed mutably, then restore it.

**Check your reasoning.** The next values are `Some("42")` and `None`. A read-only view of the input coexists with a changing position in the iterator. If you want this small test to run before solving the parser, do it in the generated sample **before** replacing it, or use `todo!()` as a temporary body after defining the missing types. That macro panics when reached, so remove it before the parser tests and never leave it in the firmware.

## Drive it with examples

Write `#[test]` functions in a `#[cfg(test)] mod tests` in the same file. Import names with `use super::*;`. Byte strings such as `b"status"` provide input without heap allocation. The outer module shape is `#[cfg(test)] mod tests { use super::*; /* tests here */ }`. The attribute includes it for tests, `super` names the parent module and `*` imports its visible names. Put this example inside those braces:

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

## Transfer · Test a property rather than a list

If a command succeeds, adding ordinary spaces around it should leave the decision unchanged. Does replacing those spaces with tabs preserve it? Try `b"  uptime  "` and `b"\tuptime"` as a pair. Then try a string longer than 63 made entirely of spaces in a Rust-only test.

**Check your reasoning.** The first input is an Uptime command, the second is a Byte error even though a whitespace splitter might treat them alike. Long spaces alone are Empty here; the transport would reject that length. This separation lets a desktop utility reuse the grammar without inheriting the board's buffer. `cargo check` performs compiler checks without producing the final executable or running assertions; only `cargo test` exercises the examples.

## Checkpoint

- [ ] Run `cargo test --manifest-path rust/shell_core/Cargo.toml`. All cases pass. Intentionally swap one expected error, observe a failing assertion, then restore it.
- [ ] Add three cases of your own. Include a very long string of digits and an all-zero argument.
- [ ] Run `cargo check --manifest-path rust/shell_core/Cargo.toml`. No SDK, allocator, heap collection, global mutable state or `unsafe` appears in the parser.
- [ ] Explain why `period x y` returns Args before checking the numeric value. Explain when the C line buffer can be reused.

**If stuck.** Assert the first three iterator results individually in a desktop test; the usual `println!` macro isn't in the `no_std` prelude. Decide whether the failure is tokenization, dispatch, syntax or range. Do not use `unwrap()` on user input.

**Reference.** [The Rust Book on enums and matching](https://doc.rust-lang.org/book/ch06-00-enums.html) and [the Embedded Rust Book on no_std](https://doc.rust-lang.org/stable/embedded-book/intro/no-std.html).

> **For a tutor** — This is a pure no_std Rust parser with unit tests on the host. Help me reason about one failing grammar case or compiler diagnostic. Show unfamiliar syntax with an unrelated example. Leave the parser to me.
