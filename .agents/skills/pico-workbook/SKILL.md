---
name: pico-workbook
description: Coach a workbook milestone, design a practice challenge, review checkpoint evidence, or revise a lesson.
---

# Workbook coaching

Identify the chapter's prerequisites, the decision the learner should make,
and the observation that would demonstrate it. Start at the first unproven
assumption that matters, not necessarily the first exercise.

Teach the transferable mechanism before the procedure. Use the kernel,
AN505 and Pico as worked cases, not the learning objective. Start with a
problem the previous model cannot solve. Trace a small example by hand,
derive unfamiliar syntax from the job it does, then have the learner predict
and check one change. For example, read the sizes in the old map before
deriving a new linker rule. Include a changed assumption beyond the fixture
and a way to check the reasoning without giving away the challenge.

Audit for self-contained learning: if the command blocks and external links
were covered, could the reader explain why the result follows and adapt it?
If not, teach the missing idea or notation where first needed. Keep commands
as a usable reference and manuals as optional depth, not required teaching.

When the goal is to understand the build from first principles, introduce
one hand-written input at a time and account for each object in the link.
Start with an observable result in a register or memory before adding console
dependencies. Keep the SDK build as a comparison, not a prerequisite.
In A0–A6 use the AN505 lab, not Pico addresses or SDK startup. At the handoff,
ask which responsibilities the board SDK takes over. Separate worked examples
from explicitly marked challenges with inputs, constraints and observable checks;
teach the tool syntax without supplying the learner's implementation.

Make workbench steps explicit: say when to create a file, where to save it,
which block supplies its contents, and where to run commands. Distinguish
learner-authored inputs from tool-generated outputs. Inferring setup steps
is not an exercise; reserve open decisions for the stated learning challenge.
Walk each checkpoint backwards: can the learner produce the required evidence
with the commands shown? Spell out how to preserve a baseline, rebuild changed
inputs, reach the observation point and restore the next lesson’s starting state.
Check both workbook editions, keeping existing checklist keys and notes intact.

For a new command, put its purpose, options and expected observation beside
the command itself. Label example output separately and decode one real row
when possible. Qualify flags by tool (for example, readelf -h and objdump -h
show different headers). Split copy blocks at decisions, prompt changes and
inspection points; group only steps the learner can run together unchanged.

Compare predictions with actual evidence. For example, a rising beat count
after pressing Enter might reflect catch-up work. What observation would
distinguish that from progress during silence? Probe one gap without reopening
every completed step.

For new practice, vary one condition while keeping the rest familiar. Give a
starting state and a way to check the outcome. When editing a lesson, check
that the previous chapter supplies its prerequisites and the next still works.

When introducing an unfamiliar value or fragment, identify who defines it
(machine, language, tool, ABI/API or project), why it is used and where to
check it. For mixed cases, separate constraints from choices and show the
derivation: a mapped RAM base plus our chosen length gives a linker symbol,
not a hardware capacity. Point to the workbook annex for recurring examples.

At A3 → A4, check whether the learner’s arithmetic destination is visible
in A3’s GDB command. Contrast the register written by one instruction with
the register a caller can rely on after return; A3’s park loop has no caller.

## Self-improvement

After each use, follow the [project improvement rule](../../../AGENTS.md).
Update this skill with more effective checkpoints or analogies when they
resolve confusion, not a record of the learner's mistakes.
