__attribute__((naked, section(".text.start")))
void _start(void) {
    __asm__ volatile (
        // 0. Force GPIO_OE (0x00001000) = 0 so all GPIO/button pins are safe Hi-Z inputs
        "li   x1, 0x00001000\n"
        "sw   x0, 0(x1)\n"

        // 1. Write 1..64 into the first 64 words of data_memory (0x0000..0x00FC)
        "li   x1, 0x00000000\n"
        "li   x2, 1\n"
        "li   x3, 65\n"
        "1:\n"
        "sw   x2, 0(x1)\n"
        "addi x1, x1, 4\n"
        "addi x2, x2, 1\n"
        "bne  x2, x3, 1b\n"

        // 2. Load x1..x31 with 1..31 (x0 is always 0)
        "li x1,  1\n"  "li x2,  2\n"  "li x3,  3\n"  "li x4,  4\n"
        "li x5,  5\n"  "li x6,  6\n"  "li x7,  7\n"  "li x8,  8\n"
        "li x9,  9\n"  "li x10, 10\n" "li x11, 11\n" "li x12, 12\n"
        "li x13, 13\n" "li x14, 14\n" "li x15, 15\n" "li x16, 16\n"
        "li x17, 17\n" "li x18, 18\n" "li x19, 19\n" "li x20, 20\n"
        "li x21, 21\n" "li x22, 22\n" "li x23, 23\n" "li x24, 24\n"
        "li x25, 25\n" "li x26, 26\n" "li x27, 27\n" "li x28, 28\n"
        "li x29, 29\n" "li x30, 30\n" "li x31, 31\n"

        // 3. Spin forever without touching any register
        "2: j 2b\n"
    );
}