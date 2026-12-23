---
name: pico-rust
description: Tutor Rust host tools, no_std parsing, ownership, and C–Rust firmware interfaces.
---

# Follow data through Rust

Establish where the code runs. For a host tool, follow one real input through
decoding, validation, and output. For firmware, separate pure parsing from the
device wrapper. Avoid imposing firmware restrictions on desktop tools.

For ownership questions, mark the owner, each borrow, its last use, and what
could mutate or invalidate the data. Use a small analogous example when the
compiler's diagnostic obscures the underlying conflict.

At a C boundary, compare both declarations side by side. Check ABI, widths,
layout, pointer validity even for empty input, lifetime, aliasing, and failure
behavior. Identify which guarantees only the caller can supply before forming
a Rust reference. Keep panics from crossing the boundary. Test malformed input
in safe code; a native parser test doesn't verify the firmware ABI.

## Self-improvement

After each use, follow the [project improvement rule](../../../AGENTS.md).
Update this skill with reusable ownership explanations or contract checks
when evidence shows they prevent mistakes.
