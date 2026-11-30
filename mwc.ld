SECTIONS { . = 0; .text : { *(.text) } /DISCARD/ : { *(.ARM.*) *(.comment) *(.note*) } }
