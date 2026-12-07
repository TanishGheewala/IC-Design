#include <stdint.h>

int main();

__attribute__((naked, section(".text.start")))
void _start() {
    __asm__ volatile (
        "li sp, 0x00000800\n" // Top of 2 KB data_memory
        "j  main\n"
    );
}

int main() {
    // 40 x 30 = 1200 pixels at 0x00004000 (12-bit RGB444 in low 12 bits)
    volatile uint32_t (*vga)[40] = (volatile uint32_t (*)[40])0x00004000;

    // 0x0F00 = Red (if {R,G,B}), 0x00F0 = Green, 0x000F = Blue, 0x0FFF = White
    uint32_t color = 0x0F00;

    for (int y = 0; y < 30; y++) {
        for (int x = 0; x < 40; x++) {
            vga[y][x] = color;
        }
    }

    while (1) {}
}