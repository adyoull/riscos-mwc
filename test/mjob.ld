SECTIONS { . = 0; .text : { *(.head) *(.text.entry) *(.text*) *(.rodata*) } /DISCARD/ : { *(.ARM.*) *(.comment) *(.note*) } }
