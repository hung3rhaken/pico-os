# 07 · Lend a line to Rust and get one decision back

**Starting point.** A Pico 2 Arm firmware named `minios` has a C scheduler and a USB line reader. C owns a 63-byte array with a separate length. A complete line stays valid until consumed. CR/LF are already removed. Bad input bytes and overflow produce errors in C. CMake builds a Rust 2024 `no_std` staticlib in `rust/shell_ffi` and calls its version function successfully. Its dependency `rust/shell_core` provides `parse(&[u8]) -> Result<Command, ParseError>`. That parser accepts empty, help, status, uptime and period with a value from 100 through 2000.

## Why this boundary deserves a lesson

C knows the buffer's address. Rust needs to know how much memory it can read and for how long. A pointer and a length carry the first two facts. You supply the lifetime by keeping this a synchronous call. The moment it returns, C can reuse the storage.

Keep Rust enums inside Rust. A compact signed integer is sufficient for this tiny command set. This protocol reserves disjoint ranges. For a larger vocabulary you might prefer an explicit C-compatible record. Write this table down in the header and test it.

| Meaning | C `int32_t` / Rust `i32` |
|---|---|
| Empty, Help, Status, Uptime | 0, 1, 2, 3 respectively |
| Period(n) | n, from 100 through 2000 inclusive |
| Unknown, Args, Number, Range, Byte | −1, −2, −3, −4, −5 respectively |
| Invalid wrapper arguments | −6 |
| Any other value | Reserved, must never trigger a change |

## Challenge A · Keep the conversion testable

In `shell_core` write a pure function taking a parse result and mapping it to the table. Use a `match` with explicit variants. For example, a match arm for one fieldless variant looks like `Ok(Command::Help) => 1,`. Your parser already guarantees the range. If other callers can construct an invalid `Period` directly, ensure the encoder cannot turn that into a different valid command. Add tests for that case or hide the encoder behind a function that always parses first.

Run `cargo test --manifest-path rust/shell_core/Cargo.toml`. Test every code reachable from valid memory. Boundary errors such as a null pointer belong in the adapter.

## Challenge B · Make one narrow unsafe call

Declare the C prototype using `<stddef.h>` and `<stdint.h>`.

```c
int32_t minios_parse(const uint8_t *data, size_t len);
```

Start the Rust export in the board wrapper. The blank body is your task.

```rust
#[unsafe(no_mangle)]
pub unsafe extern "C" fn minios_parse(data: *const u8, len: usize) -> i32 {
    /* check, borrow, parse, encode */
}
```

Use these rules as a code review checklist before flashing.

1. The wrapper rejects a null pointer, including at length zero, or a length above 63 with −6 **before** constructing a slice. C passes its real buffer even for an empty line.
2. C must supply one live allocation with at least `len` initialized bytes. It cannot change them during the call. Keep the line reader in the foreground and never write its array from an interrupt. A non-null check cannot prove any of those facts.
3. Only after those checks, use an explicit `unsafe { core::slice::from_raw_parts(data, len) }` expression. Write a safety comment explaining the caller's guarantees. Keep the slice local, never store the pointer, and return only the integer.
4. Keep `unsafe` out of the parser. Never use `strlen`, a NUL-terminated conversion, or UTF-8 unchecked conversion on this buffer. Never unwind through C.

`unsafe extern "C" fn` places a contract on the caller. An explicit unsafe block identifies the operation that relies on it. The separate `unsafe(no_mangle)` concerns uniqueness of the exported name. These solve different problems.

## Observe the boundary

On a completed line, call the wrapper before releasing the bytes. Temporarily print only `code=` followed by the signed code using `PRId32`. Preserve `err long` and `err byte` for C reader failures. Remove the version print. Rebuild, flash and reconnect.

| Send, each with Enter | Expected USB output |
|---|---|
| Empty line, then `help` | `code=0` then `code=1` |
| `status`, then `uptime` | `code=2` then `code=3` |
| `period 0100`, then `period 2000` | `code=100` then `code=2000` |
| `wat`, `help more`, `period -1`, `period 0` | `code=-1` through `code=-4` in order |
| 64 printable characters, then `help` | `err long` then `code=1` |

## Checkpoint

- [ ] Every board row agrees with the native encoder tests. Sending `period 2000` followed by `help` never includes stale digits.
- [ ] In a temporary C diagnostic, calling with `NULL, 0` and with a real array of 64 initialized bytes and length 64 yields −6 twice. Remove these probes. Never experiment with a dangling pointer.
- [ ] A tab inside a line yields `err byte` at the C reader. An equivalent byte slice in a Rust-only test encodes to −5. Explain the two paths.
- [ ] The bridge makes no changes to scheduling. This lesson only observes decisions.

**If stuck.** If long commands work and short ones fail afterward, compare the length with the capacity passed into Rust. If negative values print as huge numbers, inspect signedness on both sides and the format string.

**Reference.** Read the [slice safety requirements](https://doc.rust-lang.org/core/slice/fn.from_raw_parts.html) and [Rust FFI guide](https://doc.rust-lang.org/nomicon/ffi.html).

> **For a tutor** — I have a synchronous C-to-Rust parser call with a borrowed byte slice, a maximum length of 63 and a signed result table. Review my safety comment and the first mismatched test. Ask which side owns each guarantee. Leave the wrapper implementation to me.
