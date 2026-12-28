/* Program loaded into SRAM. 0x17FE0 and up is the mailbox that survives a warm reset. */
ENTRY(_start)
MEMORY { RAM (rwx) : ORIGIN = 0x00010000, LENGTH = 0x7000 }
SECTIONS { .text : { KEEP(*(.reset)) *(.text*) *(.rodata*) *(.srodata*) } > RAM .data : { *(.data*) *(.sdata*) . = ALIGN(4); } > RAM
  _image_end = .; .bss (NOLOAD) : { _bss = .; *(.bss*) *(.sbss*) *(COMMON) . = ALIGN(4); _ebss = .; } > RAM /DISCARD/ : { *(.comment*) *(.riscv.attributes) *(.note*) } }
