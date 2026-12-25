# Annex · Where does that come from?

Start with a number you can see. Why does the debugger show `0x30002000` in SP? Arm says **which word to read**. The emulated board determines **which addresses work**. We choose **how much RAM to use**. The linker **does the arithmetic**. The debugger shows **whether the core actually picked it up**. No single manual contains the whole answer.

Find a token with Ctrl-F or ⌘F. For the reset example keep [startup.s](../../lab/startup.s) and [layout.ld](../../lab/layout.ld) side by side. The examples below explain existing fragments, not replacement exercise files.

## 00 · Which source should I trust?

| Question | Authority | Check in this project |
|---|---|---|
| What does the CPU do? | Arm architecture: instruction effects, reset, exception entry | Predict the next PC and changed registers. Single-step on the selected target. |
| What lives at an address? | Machine or chip memory map. A core design can be used in many chips. | A0–A6: QEMU AN505. From 01: RP2350 and the selected board. Never transfer an address just because both use M33. |
| What does this spelling mean? | Language or tool grammar. The same punctuation can have different readers. | A leading dot in assembly can introduce a directive; a lone dot in a linker script tracks position; C uses a dot to select a struct member. |
| How do separately built parts agree? | ABI (application binary interface): rules for calls and data representation. SDK API: functions and their documented behavior. | Compare actual target flags and declarations, then inspect both sides of a call. |
| Could we change this? | Project policy, constrained by the layers above | Find every consumer. Renaming a label needs matching references; changing a protocol needs matching peers and tests. |
| What happened this time? | Build products and runtime observations | A map describes a link. A memory dump describes loaded bytes. A register change after a step is execution evidence. |

## A0–A1 · What is each file for?

Read the pipeline left to right. The **host** runs the tools. The **target** executes the resulting instructions. In `arm-none-eabi`, Arm is the target architecture, there is no hosted OS, and EABI names the embedded binary interface. It does not select a board.

| Item | Producer → consumer | What to look for |
|---|---|---|
| `probe.s` → `probe.o` | You → GNU assembler (`as`) → inspection tools | A1 isolates instruction encoding. The probe is not part of the reset image. A section offset of zero does not predict the final PC. |
| `startup.s` → `startup.o` | You → assembler → linker (`ld`) | A relocatable object holds bytes, symbols (named values) and relocations (places needing adjustment). `nm` showing `U stack_top` means this object needs a definition elsewhere. |
| `kernel.c` → `kernel.o` | You → GCC → linker, starting in A4 | `-c` stops before linking. `-mcpu=cortex-m33` selects CPU capabilities; `-mthumb` selects Thumb instructions. `-g` adds debugger information, not a debug service on the chip. |
| `layout.ld` → `lab.elf` and `lab.map` | You supply placement rules; the linker combines objects | ELF is a structured file format used for both objects and executables. The linked ELF gives GDB names and addresses. The map is a text report of what went where, not input to the CPU. |
| `lab.bin` | `objcopy -O binary` → QEMU | Flat load image. No ELF entry field, source names or instruction markers. Loader and linker must agree on placement. Replacing the file does not replace a running emulator’s memory. |

**Read a listing:** in an illustrative disassembly row `0: 200c movs r0, #12`, the left field is location, the middle is the encoded halfword, the right is its meaning. In a little-endian byte dump the same halfword appears as `0c 20`: least significant byte first. Hexadecimal uses four bits per digit; two digits describe one byte. A 32-bit core does not imply four bytes per instruction. Thumb instructions can occupy two or four.

## A2 · Where do the addresses and sizes come from?

The lab models two windows into SRAM (working memory). An **alias** is another address for the same storage, not another copy. QEMU’s AN505 raw loader puts this image at zero; the Secure code alias sees those bytes at `0x10000000`. The word “Secure” names an Arm execution state here, not a property granted by our script.

| Value | Who supplied it? | Why this value? |
|---|---|---|
| `0x10000000` | AN505 model’s initial Secure vector base; matched by our CODE origin | The core looks here before our first instruction. Moving a linker region alone cannot redirect that lookup. |
| `0x30000000` | AN505 Secure SRAM mapping; we choose this start for RAM | A separate writable area for state and stack. The CPU does not infer a stack location from the name RAM. |
| `16K`, `8K` | Our budgets; GNU ld gives K its meaning of 1024 | 16 × 1024 = 16384 = `0x4000` bytes; 8 × 1024 = 8192 = `0x2000`. Neither is a measured chip capacity, a required image size or a stack reservation. |
| `0x10004000`, `0x30002000` | Derived: origin plus length in bytes | Excluded ends. RAM’s last byte is `0x30001fff`. We choose the aligned end for the initial descending stack. A four-byte push would use `0x30001ffc` through `0x30001fff`. |
| `+0`, `+4` | Cortex-M reset layout | Two 32-bit words: initial main stack pointer (MSP), then Thumb reset vector. Byte addressing puts them four apart. Two entries suffice only for this limited lab, not for handling faults or interrupts. |
| `+8` | Result of this link, not an Arm reset rule | Two words occupy eight bytes. With no intervening content or padding, the next section starts there. A larger table could move the code. |

**Read an earlier A3 image.** This archived example used an addition writing r1, not the in-place r0 update requested by the current A3 challenge. It is neither the shorter A2 example with 7 nor the A4 call image. These are file observations; register effects are predictions. Offsets below are hexadecimal, relative to the first image byte.

| Offset → address | Bytes in file order | Interpretation |
|---|---|---|
| `00 → 0x10000000` | `00 20 00 30` | Data: `0x30002000` goes into MSP. This is the address of the stack boundary, not the contents of RAM there. |
| `04 → 0x10000004` | `09 00 00 10` | Data: `0x10000009`. Bit zero signals Thumb state. The instruction address is `0x10000008`, not byte 9. |
| `08 → 0x10000008` | `0c 20` | Instruction: put decimal 12 in r0. Next PC ends in `0a`. |
| `0a → 0x1000000a` | `41 1d` | Instruction: r1 becomes 17; r0 stays 12. Next PC ends in `0c`. |
| `0c → 0x1000000c` | `fe e7` | Instruction: branch to this same address. No further arithmetic or output. |

**Check your own build.** From `lab/`, run `od -A x -t x1 build/lab.bin` to print hex offsets and individual hex bytes. Compare the first two groups of four with the map’s `stack_top` and `reset`. For that earlier example the map reported `.vectors` size 8 and `.text` size 6: 14 bytes total, not 16 KiB. If your bytes differ, compare the matching ELF and source before assuming a boot problem.

## A1–A3 · Read startup.s like a language reference

| Fragment | Reader | Meaning and purpose |
|---|---|---|
| `.syntax unified` / `.thumb` | GNU assembler | Select Arm’s unified spelling and Thumb encoding. Neither line executes or changes a running CPU’s state. |
| `.section .vectors, "a", %progbits` | Assembler, then ELF tools | Switch output to a named section. We chose the name to match the script. The flag means allocatable in memory; the type means actual file contents. The CPU never searches for the name. |
| `.word stack_top` / `.word reset` | Arm assembler and linker | Emit one 32-bit value each, not instructions. A reference can precede its definition. Inspect the object’s vector relocations with `readelf -r` before looking at linked bytes. |
| `.section .text.reset, "ax", %progbits` | Assembler | Switch to code. The additional x marks executable contents. It does not start execution. |
| `.global reset` / `.thumb_func` | Assembler and linker | Expose the symbol outside this object; mark the following function as Thumb so a function-address reference gets the right low bit. Visibility and instruction state are separate. |
| `reset:` / `park:` | Assembler | Names for positions. A colon defines a label and emits no instruction. We named them; only reset needs external visibility here. |
| `movs r0, #12` | Arm instruction | Destination first. The # marks an immediate, a value encoded in the instruction, not a memory address to read. The s form updates condition flags; here negative and zero are both clear. |
| `adds r1, r0, #5` | Arm instruction | Destination, input register, immediate. We chose the operands. Negative, zero, unsigned carry and signed overflow are all clear for this sum. |
| `b park` versus `bx lr` | Arm instructions | b branches to a label without saving a return address. bx branches using a register. A1’s probe could return to a caller via lr; reset was not called like an ordinary function. |

## A2 · Read layout.ld without guessing

| Fragment | Meaning in GNU ld | What it does not do |
|---|---|---|
| `ENTRY(reset)` | Name the ELF entry point | Does not emit a vector pair. The raw file has no ELF header. |
| `MEMORY`, `CODE (rx)`, `RAM (rwx)` | Define named ranges and attributes for matching sections: read, write, execute | Does not create memory, set hardware permissions or detect a future stack collision. |
| `stack_top = ORIGIN(RAM) + LENGTH(RAM);` | Define a symbol by arithmetic. The semicolon ends the assignment. | Does not allocate a pointer variable or write SP. The vector refers to this value. |
| `.vectors : { KEEP(*(.vectors)) } > CODE` | Left name: output section. Inside: collect matching input sections from any object. KEEP protects them from section garbage collection. Right: place in CODE. | Does not manufacture missing input. Check the contributing object in the map. |
| `*(.text*)`, `*(.rodata*)` | First star: any input file. Inner star: any suffix, including none. Collect code and read-only constants here. | Does not require the output name to equal every input name. Look for .text.reset under .text. |

## A3 · Which machine am I looking at?

| Token from the lesson | Owner and meaning | Evidence |
|---|---|---|
| `-M mps2-an505`, `-kernel`, `-S` | QEMU: choose the machine, supply the image, start paused | A quiet terminal is compatible with a paused core or a running program with no output. |
| `-gdb tcp:127.0.0.1:1234` | QEMU exposes a debug connection on the host’s loopback interface. We chose port 1234. | GDB’s `target remote` must match. This is not a target memory address or a USB port. |
| `monitor system_reset`, `maintenance flush register-cache` | GDB asks QEMU to reset, then discards cached register readings | Use A3’s sequence before stepping if initial SP and PC appear zero despite valid vectors. Not a Pico flashing procedure. |
| `x/2wx 0x10000000` | GDB: examine two four-byte words in hex | Compare target memory with the file. Then compare SP and PC with those words, accounting for the Thumb bit. |
| `x/2i $pc`, `stepi`, `info registers` | Decode two instructions at the current PC; execute one instruction; inspect state | Looking is not stepping. Compare the destination register and next PC, not just a label from the ELF. |

## A4–A5 · What does C expect before it runs?

| Token or rule | Source | Why it matters |
|---|---|---|
| `bl combine`, `lr`, `bx lr` | Arm: branch with link records a return address in the link register | A nested call can overwrite lr. Look at the actual return instruction; a compiler can restore PC from the stack instead of using bx. |
| `r0`, `r1`, `sp` | AAPCS32, the Arm procedure call standard | For this pair of unsigned integer arguments, r0 and r1 carry inputs, r0 carries the result. The caller cannot rely on r1 surviving. SP must be 8-byte aligned at a public call boundary and restored on return. A particular push list is a compiler choice. |
| `bias = 5`, `visits` | We choose 5. C requires the uninitialized file-scope unsigned object to start at zero. | C specifies values, not section names. In this freestanding lab our startup must establish them. Ordinary uninitialized automatic locals do not get this guarantee. |
| `.data > RAM AT> CODE` | Linker placement, abbreviated | VMA is the working address used by C; LMA is where the initial bytes live in the image. `LOADADDR(.data)` gives the latter. No virtual memory system is implied. |
| `.bss (NOLOAD)`, `*(COMMON)` | Linker: reserve runtime space, also collect common symbols if emitted | Missing payload does not clear RAM. A5 dirties memory first so accidental zeroes cannot pass the test. |
| `.`, `ALIGN(4)`, `data_end` | Linker location counter, rounding to a four-byte boundary, our exclusive end label | Assigning the rounded value back to dot advances placement if needed. End minus start counts bytes including any intervening padding. Equal bounds describe an empty range. |
| `ldr r2, =bias` vs `ldr r3, [r2]` | First is assembler shorthand for obtaining an address; second is an Arm memory access | If bias is at address A and contains 5, r2 becomes A and r3 becomes 5. `str r3, [r2]` writes a word there. `ldrb` and `strb` transfer one byte. |
| `cmp`, `blo`, `bhs` | Arm flags and unsigned branches | Compare as subtraction without storing the difference. Lower and higher-or-same are unsigned relationships, useful for addresses. |

## A4–A5 · How do I reconcile a map, a dump and a register?

Use the **same build** for all three. This example pairs an A4 two-object map with the corresponding raw bytes. The first eight bytes match the earlier vectors. The following bytes differ. Runtime effects below are predictions, not a GDB transcript.

| Raw offset | Bytes | Interpretation for this link |
|---|---|---|
| `08` | `06 20 04 21` | Two 16-bit moves at reset put 6 into r0 and 4 into r1. |
| `0c` | `00 f0 01 f8` | One 32-bit Thumb call, not two independent operations. Return instruction address is `0x10000010`, so expect lr = `0x10000011` at C entry. |
| `10` | `fe e7` | The two-byte park branch is physically before the C function, but reached after it returns. |
| `12` | `00 eb 40 00 08 44 70 47` | Eight bytes belonging to `combine`. The final `70 47` is `bx lr`. The next free offset is `1a`. |

**Locate the boundary without decoding a single opcode.** The map puts `.text.reset` at `0x10000008` with length `0xa`. Adding gives `0x10000012`, which agrees with the C contribution. Subtract the image base to index the raw dump. That subtraction works for this in-place code. For A5's writable data, subtract the image base from its **LMA**, not its working address.

| Question | Read this | Wrong shortcut |
|---|---|---|
| Does the variable occupy storage? | Section size and the object's contribution in the map | Seeing a section name |
| Where does a C access go? | Address of the symbol in `nm -n` or `&bias` in GDB | Using the template's load address |
| What did the tool put in the image? | Section contents and raw offset computed from load placement | Reading RAM before startup |
| Did startup establish the value? | Inject different working bytes at reset and compare them at C entry | A matching initializer in source, or RAM that happened to start at zero |
| Is the end part of the range? | Compute `end - start` and list the last transfer's occupied byte addresses | Assuming the final symbol names a word you may store |

A new map can invalidate an old numerical prediction without invalidating the method. Keep the **calculation** and substitute your current sizes and addresses.

## A6–01 · Who takes over on the Pico?

| Fragment | Owner and purpose | Check |
|---|---|---|
| `target: prerequisites`, tabbed recipe | Make compares file timestamps; we describe dependencies and commands. `$@` means target, `$<` first prerequisite, `$^` all normal prerequisites without duplicates. | `make -n` previews work. A script can be a prerequisite without being an object: ld reads it through `-T`. |
| `-S . -B build-arm -G Ninja` | CMake source directory, build directory and generator. Ninja runs generated rules. | CMake’s -S is unrelated to QEMU’s pause flag. Inspect the generated compile commands for the actual CPU and ABI. |
| `PICO_BOARD=pico2` | SDK board selection for Pico 2 H. H denotes fitted headers; wireless uses `pico2_w`. | Check configuration output. Arm mode matters: an RP2350 board name alone is not an instruction set. |
| `pico_sdk_init()`, `target_link_libraries`, `pico_stdlib` | Build-time setup and library dependencies. SDK startup and linker rules replace the lab’s hand-written ones. | Inspect the board link map and SDK script for board addresses. Do not copy the AN505 vector layout. |
| `pico_enable_stdio_usb`, `stdio_init_all()` | Build selects the USB standard I/O backend; running C initializes enabled backends. | USB enumeration means the host recognized a device. A changing build identifier in new output tests which program runs. |
| `pico_add_extra_outputs`, UF2, BOOTSEL | SDK build packages the image; board bootloader accepts the UF2. | Keep the ELF for inspection. The bootloader drive and the running firmware’s serial device are different stages. |

## 02–03 · Which numbers belong to the clock?

| Fragment | Source | Interpretation |
|---|---|---|
| `time_us_64() / 1000u` | SDK returns microseconds; unit conversion is arithmetic; C suffix u means unsigned | 1000 microseconds per millisecond. Integer division drops the fraction: 599999 µs reads as 599 ms. The suffix does not select a timer frequency. |
| `uint64_t`, `uint32_t`, `PRIu64` | C fixed-width types and a matching unsigned decimal format macro | Width is in bits, not units. Names like now_ms carry the units. Adjacent string literals join at compile time. A 64-bit type does not promise one atomic access. |
| `getchar_timeout_us(0)` | SDK: poll without waiting for input; C result type is int | Keep the result wide enough to distinguish a negative timeout from a byte. A zero timeout is not a received NUL byte. |
| `typedef void (*Step)(void *state, uint64_t now_ms)` | C syntax; our callback contract | Read outward from Step: pointer to function, taking state and time, returning nothing. The pointer carries no state type or lifetime check. The registered object must outlive its uses. |
| `Task`, `beat->count` | Our record and field names; C arrow selects a member through a pointer | The callback returns but the object persists. Like an event loop, not a thread with its own stack. |
| 2 slots, 500 ms, period 0 | Scheduler policy, not hardware | Beat first, console second, one time sample. Zero means every pass internally. A late beat runs once and schedules from observation time. Feed the same fake time twice to distinguish a deadline from a loop counter. |

## 04–05 · From a byte to a command

| Token or limit | Where it comes from | Why it matters |
|---|---|---|
| `0x0d` CR, `0x0a` LF, `0x08` BS, `0x7f` DEL | ASCII assigns the codes. We choose line endings and editing behavior. | CRLF counts once even across visits. A terminal may buffer or translate keys; a host byte fixture removes that uncertainty. |
| 16 bytes, one event, 63 bytes | Our per-visit work budget, event budget and persistent line capacity | A line can span visits. All 63 bytes can be payload: the length travels separately, no trailing zero required. Byte 64 of printable input is overflow, not a second command. |
| `MORE`, `LINE`, `TOO_LONG`, `BAD_BYTE` | C enum names for reader events | A malformed line is discarded through its terminator. A valid-looking prefix must not reach the parser. |
| `b"help"`, `&[u8]` | Rust byte literal and borrowed byte slice | A slice provides bytes and length without taking ownership. The parser sees neither Enter nor stale bytes beyond the length. |
| `#![no_std]`, `Result<Command, ParseError>` | Rust crate attribute and typed success/error alternatives | Use core without the usual standard library. The parser returns meaning, not effects. Native tests can still run on the host. |
| `period 0100`, 100–2000 | Our decimal grammar and allowed interval in ms | Leading zeroes do not mean octal. A sign violates syntax; a too-large all-digit value is a range error. Neither restriction follows from the width of a Rust integer. |

## 06–07 · Which parts of the C–Rust call are promises?

| Fragment | Authority | Check |
|---|---|---|
| `staticlib`, `.a`, `add_dependencies` | Cargo packages compiled objects; CMake orders the build. Linking the archive is a separate step. | Finding a symbol in an archive proves export, not inclusion in flashed firmware. Change the version result and follow it to USB. |
| `thumbv8m.main-none-eabi` vs `thumbv8m.main-none-eabihf` | Rust target names must match the C calling convention | Inspect GCC’s float ABI: soft or softfp uses the first, hard the second. Hardware floating-point capability alone does not choose the ABI. |
| `#[unsafe(no_mangle)]`, `extern "C"` | Rust 2024: expose the chosen symbol spelling; use the C calling convention | Matching names do not prove compatible parameter types. The SDK still starts the one firmware program. |
| `const uint8_t *` ↔ `*const u8`, `size_t` ↔ `usize` | Agreed pointer and target-sized count | C owns storage. Rust cannot tell from a non-null address whether the stated bytes exist. C must supply one live, readable, initialized range, unchanged during the borrow. No pointer retained afterward. |
| `unsafe`, `from_raw_parts` | Rust requires the caller to uphold conditions the compiler cannot verify | Even an empty slice requires a valid non-null aligned pointer for this constructor. Our wrapper rejects null even at length zero. An empty line in a real buffer is different. |
| `int32_t` ↔ `i32` | Signed width agreed across languages; meanings chosen by us | 0 empty; 1–3 help, status, uptime; 100–2000 period; −1 through −5 unknown, args, number, range, byte; −6 invalid wrapper arguments. Other values reserved. Not Rust enum layout or SDK errors. |

## 08–10 · Who is allowed to change state?

**Follow one request.** For `period 200` plus Enter, the C reader owns the ten payload bytes. Rust borrows them and returns 200. Only the C kernel service changes the schedule. At the workbook’s 750 ms observation the new deadline is 950 ms. The response `ok` acknowledges the change, not a beat. Compare a later status with the fake-clock trace to separate timing policy from USB delays.

| Observation | Explanation | What it cannot prove |
|---|---|---|
| The console prints `err byte` | The C reader can reject a tab before Rust runs. A Rust-only test can reach the same diagnosis independently. | Identical text does not identify which layer ran. |
| A clean build passes native tests | Controlled inputs exercised host logic. A cross-link separately checks that target objects can be combined. | Neither shows which firmware is installed. Keep the revision, build settings and actual byte transcript together. |
| Reopening serial preserves the period; power cycling restores 500 | Expected for RAM state initialized at startup, not a setting stored in flash | A terminal session is not the lifetime of the kernel. |
| A positive 250 ms repeating timer advances during a foreground stall | We chose 250. The SDK measures positive delay from callback end to next start. An interrupt can suspend foreground execution; an ordinary cooperative callback cannot. | Roughly eight ticks in two seconds is a prediction, not exact timing or evidence of task switching. |
| `static repeating_timer_t`, `volatile`, save and restore interrupts | Static storage keeps the timer alive. Volatile makes accesses observable, not atomic. The SDK primitives briefly exclude the local interrupt writer during a snapshot and restore the old mask. | This does not exclude another core. Printing belongs outside the protected interval. |

## Toolkit · Read C and Rust side by side

Read each row as a question about a specific object. Similar punctuation does not imply the same guarantee.

| Question | C11 | Rust |
|---|---|---|
| Am I naming storage or using an address? | `uint8_t a[4]` owns four bytes. `uint8_t *p` stores an address. `&a[0]` takes one, `*p` follows one. | `[u8; 4]` is an array type. `&[u8]` borrows a slice. `*const u8` is raw and doesn't establish a valid borrow. |
| Where is the length? | `sizeof a` is bytes at the array declaration. A parameter written as an array is adjusted to a pointer. Pass a count separately. | `slice.len()` counts elements, not necessarily bytes. `slice.get(i)` gives an option; `slice[i]` panics if out of bounds. |
| Who can write? | `const T *p` restricts this path. Other aliases may exist. | `&T` shares ordinary data read-only. `&mut T` requires exclusive access for the borrow. Neither is equivalent to raw pointer syntax. |
| Does assignment copy the data? | Assigning a struct copies its field values, including any pointer values, not the pointed-to objects. | Assignment moves a value unless its type implements `Copy`. Integers and shared references copy. Moving an owning buffer can make the old binding unusable. |
| Is zero an error? | Only if the API says so. Read the result type before narrowing or treating it as a condition. | `Some(0)` differs from `None` and `Ok(0)` differs from `Err(...)`. The FFI integer convention is our own encoding. |
| What is the scope of a name? | A local name ends with its block. File-scope `static` restricts linkage. A function-local `static` retains an object across calls. | `let` introduces a binding. `mut` permits reassignment. `pub` controls visibility, not how long storage lives. |
| Where do I start looking after a bad access? | Establish the allocation, valid index range, initialization and lifetime **before** dereferencing. | Safe code rejects many lifetime errors; an unsafe boundary must justify validity before constructing a reference. |

### A reusable debugging worksheet

Write one sentence per line. Stop at the first one you cannot fill in.

```text
Claim: what changes, for which input, on which machine?
Before: who owns the bytes or state, and what is valid?
Operation: which instruction, rule, call or event can change it?
After: what exact value, range or relationship should hold?
Alternative: what different cause could give the same visible output?
Check: what one extra observation separates those explanations?
Transfer: if a device, compiler or policy changes, what still has to hold?
```

For example, “the screen says 500” fits both a formatter printing a constant and a service reading the live period. A change to 200 followed by a snapshot distinguishes those stories; observing the next dispatch also distinguishes a real schedule update from an unused copy. Don't ask a single observation to answer all three questions.

## Sources · Where to look next

**Machine:** [Cortex-M33 guide](https://developer.arm.com/documentation/100235/latest/) for the core, [QEMU board setup](https://github.com/qemu/qemu/blob/master/hw/arm/mps2-tz.c) and [SSE aliases](https://github.com/qemu/qemu/blob/master/hw/arm/armsse.c) for the model. Search for `AN505`, `init_svtor` and alias definitions. Match the source tag to your installed emulator when investigating differences. For physical hardware use the [RP2350 datasheet](https://datasheets.raspberrypi.com/rp2350/rp2350-datasheet.pdf), especially the address map, then the SDK linker script selected by your build.

**Tools:** [GNU assembler Arm directives](https://sourceware.org/binutils/docs/as/ARM-Directives.html), [ELF section syntax](https://sourceware.org/binutils/docs/as/Section.html), [GNU ld scripts](https://sourceware.org/binutils/docs/ld/Scripts.html), [GDB memory examination](https://sourceware.org/gdb/current/onlinedocs/gdb.html/Memory.html), [Make automatic variables](https://www.gnu.org/software/make/manual/html_node/Automatic-Variables.html). Use the manual for syntax and the local map or disassembly for concrete results.

**Interfaces:** [AAPCS32](https://github.com/ARM-software/abi-aa/blob/main/aapcs32/aapcs32.rst), [Pico SDK high-level APIs](https://www.raspberrypi.com/documentation/pico-sdk/high_level.html), [hardware APIs](https://www.raspberrypi.com/documentation/pico-sdk/hardware.html), [Rust slice safety contract](https://doc.rust-lang.org/core/slice/fn.from_raw_parts.html), [Rust platform targets](https://doc.rust-lang.org/rustc/platform-support.html). For project-specific choices, use the chapter tables and tests rather than searching a chip manual.

**Local companions:** [QEMU and GDB](../qemu-reference.html), [C core reference](../c-core-reference.html), [C pointers](../c-pointer-cheat-sheet.html), [workbook index](README.md).
