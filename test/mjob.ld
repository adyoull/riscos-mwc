/* Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
SECTIONS { . = 0; .text : { *(.head) *(.text.entry) *(.text*) *(.rodata*) } /DISCARD/ : { *(.ARM.*) *(.comment) *(.note*) } }
