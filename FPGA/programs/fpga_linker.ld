OUTPUT_ARCH( "riscv" )
ENTRY(_start)

SECTIONS
{
  . = 0x00000000;
  .text : {
    KEEP(*(.text.start))
    *(.text*)
  }
  /DISCARD/ : { *(.comment) *(.riscv.attributes) }
}