import sys
import time
import serial

PORT      = "/dev/serial/by-id/usb-Xilinx_JTAG+Serial_88022500034C-if01-port0"
BAUD_RATE = 9600

CMD_HALT    = 0x01
CMD_RET_REG = 0x02
CMD_RET_MEM = 0x03
CMD_RET_PC  = 0x04
CMD_RESUME  = 0xFF

ABI_NAMES = [
    "zero", "ra", "sp",  "gp",  "tp", "t0", "t1", "t2",
    "s0",   "s1", "a0",  "a1",  "a2", "a3", "a4", "a5",
    "a6",   "a7", "s2",  "s3",  "s4", "s5", "s6", "s7",
    "s8",   "s9", "s10", "s11", "t3", "t4", "t5", "t6",
]


def read_pc(ser):
    ser.reset_input_buffer()
    ser.write(bytes([CMD_RET_PC]))
    ser.flush()
    res = ser.read(4)
    if len(res) != 4:
        return None
    return int.from_bytes(res, byteorder="little")


def read_mem_word(ser, addr):
    ser.reset_input_buffer()
    ser.write(bytes([CMD_RET_MEM]) + addr.to_bytes(4, byteorder="big"))
    ser.flush()
    res = ser.read(4)
    if len(res) != 4:
        return None
    return int.from_bytes(res, byteorder="little")


def read_all_regs(ser):
    # Probe 0x02: supports either 128-byte auto-dump OR 4-byte big-endian reg index (like 0x03)
    ser.reset_input_buffer()
    ser.write(bytes([CMD_RET_REG]))
    ser.flush()
    probe = ser.read(128)

    if len(probe) == 128:
        return [int.from_bytes(probe[i*4:(i+1)*4], "little") for i in range(32)]

    if len(probe) == 0:
        regs = []
        ser.write((0).to_bytes(4, byteorder="big"))
        ser.flush()
        r0 = ser.read(4)
        regs.append(int.from_bytes(r0, "little") if len(r0) == 4 else None)

        for r in range(1, 32):
            ser.reset_input_buffer()
            ser.write(bytes([CMD_RET_REG]) + r.to_bytes(4, byteorder="big"))
            ser.flush()
            res = ser.read(4)
            regs.append(int.from_bytes(res, "little") if len(res) == 4 else None)
        return regs

    print(f"Unexpected RETURN_REG response length: {len(probe)} bytes")
    return None


def print_regs(regs):
    if not regs:
        print("Failed to read registers.")
        return
    print("=== Registers ===")
    for i in range(0, 32, 2):
        l_val = f"0x{regs[i]:08x}" if regs[i] is not None else "  <timeout>"
        r_val = f"0x{regs[i+1]:08x}" if regs[i+1] is not None else "  <timeout>"
        print(f"  x{i:02d} ({ABI_NAMES[i]:>4}): {l_val}    x{i+1:02d} ({ABI_NAMES[i+1]:>4}): {r_val}")


def print_mem(ser, start_addr, num_bytes):
    start_addr &= ~0x3  # Word-align
    num_words = max(1, (num_bytes + 3) // 4)
    print(f"=== Memory 0x{start_addr:04x} .. 0x{start_addr + num_words*4 - 1:04x} ===")
    for w in range(num_words):
        addr = start_addr + w * 4
        val = read_mem_word(ser, addr)
        if val is None:
            print(f"  0x{addr:04x}: <timeout>")
        else:
            b = val.to_bytes(4, "little")
            ascii_str = "".join(chr(c) if 32 <= c < 127 else "." for c in b)
            print(f"  0x{addr:04x}: 0x{val:08x}  [{b.hex(' ')}]  |{ascii_str}|")


def main():
    args = sys.argv[1:]
    stay_halted = False
    if "--stay-halted" in args:
        stay_halted = True
        args.remove("--stay-halted")

    mode = args[0] if args else "all"

    with serial.Serial(PORT, BAUD_RATE, timeout=0.3) as ser:
        time.sleep(0.05)
        ser.reset_input_buffer()
        ser.reset_output_buffer()

        ser.write(bytes([CMD_HALT]))
        ser.flush()
        time.sleep(0.05)

        try:
            pc = read_pc(ser)
            print(f"PC = 0x{pc:08x}" if pc is not None else "PC = <no response>")

            if mode in ("regs", "all"):
                print_regs(read_all_regs(ser))

            if mode == "mem":
                addr = int(args[1], 0) if len(args) > 1 else 0x0000
                size = int(args[2], 0) if len(args) > 2 else 64
                print_mem(ser, addr, size)
            elif mode == "gpio":
                print_mem(ser, 0x1000, 12)  # DIR (0x1000), OUT (0x1004), IN (0x1008)
            elif mode == "all":
                print_mem(ser, 0x1000, 12)
                print_mem(ser, 0x0000, 64)
        finally:
            if not stay_halted:
                ser.write(bytes([CMD_RESUME]))
                ser.flush()


if __name__ == "__main__":
    main()