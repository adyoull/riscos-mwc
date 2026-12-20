/* Copyright (c) 2026 Andrew Youll. MIT licence (see LICENSE). */
SECTIONS { . = 0; .text : { *(.text) } /DISCARD/ : { *(.ARM.*) *(.comment) *(.note*) } }
