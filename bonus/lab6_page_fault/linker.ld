ENTRY(_start)

SECTIONS
{
  . = 0x80000000;

  .text : {
    *(.text.start*)
    *(.text.trap*)
    *(.text*)
  }

  .rodata : {
    *(.rodata*)
  }

  .data : {
    *(.data*)
  }

  . = ALIGN(0x1000);
  __user_text_start = .;
  .user_text : {
    *(.user_text*)
  }
  __user_text_end = .;

  . = ALIGN(0x1000);
  .bss : {
    *(.bss*)
    *(COMMON)
  }

  . = ALIGN(16);
  _stack_top = 0x80020000;
}
