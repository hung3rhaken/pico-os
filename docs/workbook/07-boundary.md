# 07 · Lend a line to Rust and get one decision back

**Starting point.** A Pico 2 Arm firmware named `minios` has a C scheduler and a USB line reader. C owns a 63-byte array with a separate length. A complete line stays valid until consumed. CR/LF are already removed. Bad input bytes and overflow produce errors in C. CMake builds a Rust 2024 `no_std` staticlib in `rust/shell_ffi` and calls its version function successfully. Its dependency `rust/shell_core` provides `parse(&[u8]) -> Result<Command, ParseError>`. That parser accepts empty, help, status, uptime and period with a value from 100 through 2000.

## Why this boundary deserves a lesson

C knows the buffer's address and how many bytes belong to the line. A pointer and a length communicate those two facts to Rust. Neither communicates how long the bytes stay valid. Keep this call synchronous: the caller waits for the result and keeps the buffer alive and unchanged throughout. The moment it returns, C can reuse the storage.

### A pointer is not a slice

Suppose C owns an eight-byte array at a made-up address `0x2000`. It used to hold `status`. The next line is `help`. Only four bytes have been overwritten.

```text
offset       0   1   2   3   4   5   6   7
storage      h   e   l   p   u   s   ?   ?
current      └───────┬───────┘
                     4 bytes      ? = never initialized in this example
```

A pointer to the first byte looks identical for lengths 0, 4 and 8. Four means the line you intend. Six would include two stale but initialized characters. Eight would additionally ask Rust to treat uninitialized bytes as values, violating the slice contract even if the parser later stopped early. If C initializes the whole array up front, eight can be memory-safe and still semantically wrong. A zero byte after the prefix would not repair a wrong length.

| C caller | Rust adapter | What crosses |
|---|---|---|
| `const uint8_t *data` | `data: *const u8` | Address of the first byte, **not** a reference yet |
| `size_t len` | `len: usize` | Unsigned count sized for this target; here bytes because each element is one byte |
| `int32_t` | `i32` | Signed decision by value, no live view into C |

`const` prevents writes through this C access path. It doesn't stop a second pointer, an interrupt or a device from changing the memory. A raw Rust pointer likewise carries no proof. Forming a shared reference is a stronger claim. The caller must be able to keep that claim true for the entire borrow.

### Design a result that survives the return

Why not return the Rust enum? A compiler can choose a representation for an enum that the C caller doesn't share. A data-bearing variant also needs space for its payload. The table below defines **our** encoding, independent of the Rust layout. A negative result is an error, a few small numbers are tags and a bounded interval carries a value. This saves a separate output buffer but spends some of the available numbers.

Keep Rust enums inside Rust. A compact signed integer is sufficient for this tiny command set. This protocol reserves disjoint ranges. For a larger vocabulary you might prefer an explicit C-compatible record. Write this table down in the header and test it.

| Meaning | C `int32_t` / Rust `i32` |
|---|---|
| Empty, Help, Status, Uptime | 0, 1, 2, 3 respectively |
| Period(n) | n, from 100 through 2000 inclusive |
| Unknown, Args, Number, Range, Byte | −1, −2, −3, −4, −5 respectively |
| Invalid wrapper arguments | −6 |
| Any other value | Reserved, must never trigger a change |

### Work through a pattern with a payload

In 05, `Some(byte)` bound a value inside an option. Nested enums work the same way. Imagine `Result<Sample, Fault>` where `Sample::Level(u32)` stores a percentage. A match arm `Ok(Sample::Level(n)) if n <= 100 => n as i32,` first requires success, then the Level variant, then a Boolean **guard**. Only afterward is the expression on the right evaluated. `as` is a numeric cast, not a range check. The guard makes this conversion lossless. The compiler still needs another arm covering higher levels and arms for failures. When the failure type has several meanings, matching `Err(_)` deliberately discards which one you got.

## Challenge A · Keep the conversion testable

Work from `minios/`. In `rust/shell_core/src/lib.rs`, write a pure function taking a parse result and mapping it to the table. Use a `match` with explicit variants. For example, a match arm for one fieldless variant looks like `Ok(Command::Help) => 1,`. Your parser already guarantees the range. If other callers can construct an invalid `Period` directly, ensure the encoder cannot turn that into a different valid command. Add tests for that case or hide the encoder behind a function that always parses first.

Run `cargo test --manifest-path rust/shell_core/Cargo.toml`. Test every code reachable from valid memory. Boundary errors such as a null pointer belong in the adapter.

### Look for collisions before writing unsafe code

The grammar currently disallows a period of 2. Imagine a future high-frequency sampler that permits 2 ms. What could C conclude on receiving the integer 2?

**Check your reasoning.** Status and Period(2) would be indistinguishable. A cast can't recover a distinction the encoder discarded. The parties would need to change the protocol together, perhaps to separate a tag from a payload. Test reserved gaps too: code 4 must not quietly become a new interval. This is a protocol-design problem even if the call never leaves one process.

## Challenge B · Make one narrow unsafe call

Add this declaration to the `shell_ffi.h` you created in 06, using `<stddef.h>` and `<stdint.h>`.

```c
int32_t minios_parse(const uint8_t *data, size_t len);
```

Add this export to `rust/shell_ffi/src/lib.rs`, keeping the existing crate attributes and panic handler. The blank body is your task.

```rust
#[unsafe(no_mangle)]
pub unsafe extern "C" fn minios_parse(data: *const u8, len: usize) -> i32 {
    /* check, borrow, parse, encode */
}
```

### Decide which facts can actually be checked

A raw pointer has a `.is_null()` test; an integer can be compared with the limit. The wrapper can reject these bad arguments without touching the memory. A plausible address plus a small number does **not** prove the object exists. Don't try to validate lifetime by reading a byte. That first read already needs the guarantee you're trying to establish.

`from_raw_parts` constructs a view without copying. It needs a non-null, suitably aligned pointer even for an empty slice, one contiguous allocation valid for the specified initialized elements, no conflicting mutation during the shared borrow, and a byte extent no larger than `isize::MAX` without address wrap. Alignment for `u8` is one; 63 bytes is well within the signed size limit. Neither fact proves there's space left after this particular pointer. The call site supplies that evidence.

Write the timeline next to your safety comment: C finishes editing → wrapper checks the scalar arguments → a shared view exists only during interpretation → an owned integer returns → C may edit again. Moving the parse to a work queue would break this proof even if the signatures stayed identical. The queue would need its own copy or an explicit transfer of responsibility for the buffer.

Use these rules as a code review checklist before flashing.

1. The wrapper rejects a null pointer, including at length zero, or a length above 63 with −6 **before** constructing a slice. C passes its real buffer even for an empty line.
2. C must supply one live allocation with at least `len` initialized bytes. It cannot change them during the call. Keep the line reader in the foreground and never write its array from an interrupt. A non-null check cannot prove any of those facts.
3. Only after those checks, use an explicit `unsafe { core::slice::from_raw_parts(data, len) }` expression. Write a safety comment explaining the caller's guarantees. Keep the slice local, never store the pointer, and return only the integer.
4. Keep `unsafe` out of the parser. Never use `strlen`, a NUL-terminated conversion, or UTF-8 unchecked conversion on this buffer. Never unwind through C.

`unsafe extern "C" fn` places a contract on the caller. An explicit unsafe block identifies the operation that relies on it. The separate `unsafe(no_mangle)` concerns uniqueness of the exported name. These solve different problems.

## Observe the boundary

Edit the C console callback that printed the version in 06. On a completed line, call the wrapper before releasing the bytes. Temporarily print only `code=` followed by the signed code using `PRId32`. Preserve `err long` and `err byte` for C reader failures. Remove the version print. Rebuild, flash and reconnect.

| Send, each with Enter | Expected USB output |
|---|---|
| Empty line, then `help` | `code=0` then `code=1` |
| `status`, then `uptime` | `code=2` then `code=3` |
| `period 0100`, then `period 2000` | `code=100` then `code=2000` |
| `wat`, `help more`, `period -1`, `period 0` | `code=-1` through `code=-4` in order |
| 64 printable characters, then `help` | `err long` then `code=1` |

## Test the two sides separately

A memory-valid call may deliver syntactically invalid data. A null call has no line to interpret. A physical tab may never reach the wrapper at all. Sort these cases by the **earliest component able to reject them** before checking the codes.

For the temporary C diagnostics, use a real initialized array such as `uint8_t probe[64] = {0};`. Supply its actual length via `sizeof probe` at the declaration site. Compare this with `NULL` and zero, and with a non-null array and zero. Only the last is a valid empty line in our contract. Print the signed result with `printf("code=%" PRId32 "\n", code);`. A return of −6 from the first two checks handling of detectable bad arguments; it does not certify every possible pointer. Remove diagnostics, rebuild and restore the ordinary console before 08.

## Checkpoint

- [ ] Every board row agrees with the native encoder tests. Sending `period 2000` followed by `help` never includes stale digits.
- [ ] In a temporary C diagnostic, calling with `NULL, 0` and with a real array of 64 initialized bytes and length 64 yields −6 twice. Remove these probes. Never experiment with a dangling pointer.
- [ ] A tab inside a line yields `err byte` at the C reader. An equivalent byte slice in a Rust-only test encodes to −5. Explain the two paths.
- [ ] The bridge makes no changes to scheduling. This lesson only observes decisions.

**If stuck.** If long commands work and short ones fail afterward, compare the length with the capacity passed into Rust. If negative values print as huge numbers, inspect signedness on both sides and the format string.

**Reference.** Read the [slice safety requirements](https://doc.rust-lang.org/core/slice/fn.from_raw_parts.html) and [Rust FFI guide](https://doc.rust-lang.org/nomicon/ffi.html).

> **For a tutor** — I have a synchronous C-to-Rust parser call with a borrowed byte slice, a maximum length of 63 and a signed result table. Review my safety comment and the first mismatched test. Ask which side owns each guarantee. Leave the wrapper implementation to me.
