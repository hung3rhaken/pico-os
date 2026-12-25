ENTRY(reset)
MEMORY {
    CODE (rx)  : ORIGIN = 0x10000000, LENGTH = 16K
    RAM  (rwx) : ORIGIN = 0x30000000, LENGTH = 8K
}
stack_top = ORIGIN(RAM) + LENGTH(RAM);
SECTIONS {
    .vectors : { KEEP(*(.vectors)) } > CODE
    .text : { *(.text*) *(.rodata*) } > CODE
}