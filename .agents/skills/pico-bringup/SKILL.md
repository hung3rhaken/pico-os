---
name: pico-bringup
description: Diagnose Pico SDK builds, cross-linking, flashing, USB serial, and discrepancies between host tests and board behavior.
---

# Isolate a bring-up failure

Find the last verified stage: configuration → compilation → linking → firmware
artifact → flash → boot → USB enumeration → terminal exchange. Investigate the
first uncertain transition rather than changing several settings together.

- For build issues, inspect the first meaningful diagnostic, configured board,
  target compiler, and actual command. For missing symbols compare the expected
  name with the archive and link inputs before changing source.
- When the Pico extension wizard differs from the workbook, check the installed
  version or the corresponding upstream release before naming controls. Verify
  the target board, language and console settings in the generated project:
  a `.c` entry source and the `pico_enable_stdio_usb` and
  `pico_enable_stdio_uart` values matter more than the wizard labels. A UART
  example checkbox does not configure console stdio.
- A generated CMake cache and Ninja build file show configuration, not a
  completed build. Confirm a successful build and check the ELF and UF2.
  If the link step says `CXX`, check the compile command for the entry file:
  SDK C++ sources can select the C++ linker driver even when `main` is C.
- To explain a generated Ninja build, trace one source in `compile_commands.json`
  and check the target's `POST_BUILD` rule for the tools that produce the extra
  outputs. Distinguish files CMake generates from files those commands produce.
- For a silent board, distinguish bootloader visibility from application USB.
  Check which port appeared, whether the program waits for a connection, and
  whether output could have occurred before the terminal opened.
- For stale output, match a distinctive build marker to the selected artifact
  and observed response. Local echo isn't evidence that the Pico received data.

Choose one discriminating check and explain what each result would imply.
Prefer read-only inspection. Don't flash as a side effect of diagnosis.

## Self-improvement

After each use, follow the [project improvement rule](../../../AGENTS.md).
Update this skill with verified symptom-to-check pairs and relevant SDK or
host conditions, not machine-specific paths or transient port names.
