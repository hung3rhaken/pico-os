.syntax unified
.thumb
.section .vectors, "a", %progbits
.word stack_top
.word reset

.section .text.reset, "ax", %progbits
.global reset
.thumb_func
reset:
    movs r0, #6
    movs r1, #4
    bl combine
park:
    b park
