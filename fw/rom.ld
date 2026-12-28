/* 8 KiB boot ROM. Code and constants only: there is no .data to copy. */
ENTRY(_start)
MEMORY { ROM (rx) : ORIGIN = 0x00000000, LENGTH = 8K - 4 }
SECTIONS { .text : { KEEP(*(.reset)) *(.text*) *(.rodata*) *(.srodata*) } > ROM
  /DISCARD/ : { *(.comment*) *(.riscv.attributes) *(.note*) }
  ASSERT(SIZEOF(.data) == 0 && SIZEOF(.bss) == 0, "ROM code must not use static variables") .data : { *(.data*) *(.sdata*) } > ROM .bss : { *(.bss*) *(.sbss*) } > ROM }
