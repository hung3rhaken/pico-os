.syntax unified
.thumb
.section .text.probe, "ax", %progbits
.global probe
.thumb_func
probe:
    movs r0, #9
    adds r1, r0, #3
    bx lr
