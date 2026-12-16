This folder contains the programs for demo on the fpga

    programs:
        - flash_led
        - 

    To compile from asm to readable .hx file:
        riscv64-unknown-elf-gcc -march=rv32i -mabi=ilp32 -Os -ffreestanding -nostdlib -T fpga_linker.ld pong.c -o pong.elf
        riscv64-unknown-elf-objcopy -O verilog pong.elf pong.hex

    To send to chip:
        python3 program_soc.py pong.hex

Reset Core (use in xsdb console in Vitis):
    mwr 0xFF0A0054 0x00000000
    mwr 0xFF0A0054 0x80000000


Debug Soc Script:

# Snapshot: PC + all 32 registers + GPIO (0x1000..0x1008) + first 64B of RAM
python3 debug_soc.py

# Just PC + all 32 registers
python3 debug_soc.py regs

# Read 64 bytes of data_memory starting at 0x07C0 (top of stack!)
python3 debug_soc.py mem 0x07C0 64

# Read GPIO DIR / OUT / IN
python3 debug_soc.py gpio

# Read first 16 VGA pixels starting at 0x4000
python3 debug_soc.py mem 0x4000 64

# Inspect without resuming the CPU afterward
python3 debug_soc.py regs --stay-halted
