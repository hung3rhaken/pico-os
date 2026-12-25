---
name: pico-kernel
description: Reason about C memory, buffers, cooperative scheduling, timing, and state transitions in the Pico kernel.
---

# Trace the C kernel

Choose the smallest trace that makes the disputed behavior visible:

- For a buffer, draw storage, capacity, initialized bytes, and logical length.
  Mark who owns the storage and when pointers into it become invalid. Don't
  assume a terminator. Try the last valid position and one beyond it on paper
  rather than asking the learner to perform an invalid access.
- For scheduling, trace one pass with a supplied clock value. Record the old
  deadline, work performed, and next deadline. Compare just before, exactly at,
  and several periods after a deadline. Separate the intended missed-tick
  policy from what the implementation happens to do.
- For responsiveness, follow every path back to the main loop. Consider both
  a blocking call and an unbounded stream of otherwise quick operations.

For syntax and straightforward expression checks, answer by inspection.
Use a host test when requested or when it can resolve uncertainty about
portable logic. Check integer widths and signedness
before drawing conclusions about the device. Distinguish undefined C behavior
from a predictable hardware operation.

## Self-improvement

After each use, follow the [project improvement rule](../../../AGENTS.md).
Update this skill with verified edge cases that expose a missed invariant,
including the smallest useful trace.
