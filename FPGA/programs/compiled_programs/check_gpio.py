import serial, time

ser = serial.Serial("/dev/serial/by-id/usb-Xilinx_JTAG+Serial_88022500034C-if01-port0", 9600, timeout=0.5)

# 1. Halt CPU
ser.write(bytes([0x01]))
time.sleep(0.05)

# 2. Read RETURN_MEM (0x03) at address 0x00001008 (REG_IN)
ser.write(bytes([0x03, 0x00, 0x00, 0x10, 0x08]))
res = ser.read(4)
if len(res) == 4:
    val = int.from_bytes(res, byteorder="little")
    print(f"GPIO_IN (0x1008) = 0x{val:08x} (binary: {val:010b})")
else:
    print(f"No response to RETURN_MEM (got {len(res)} bytes)")

# 3. Resume CPU
ser.write(bytes([0xFF]))
ser.close()