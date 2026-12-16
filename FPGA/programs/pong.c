#include <stdint.h>
#include <stdbool.h>

int main();

__attribute__((naked, section(".text.start")))
void _start() {
    __asm__ volatile (
        "li sp, 0x00000800\n"
        "j  main\n"
    );
}

int main() {
    int32_t width  = 40;
    int32_t height = 30;

    volatile uint32_t *gpio_oe   = (volatile uint32_t *)0x00001000;
    volatile uint32_t *gpio_data = (volatile uint32_t *)0x00001008;

    // 40 x 30 Digilent VGA framebuffer at 0x00004000
    volatile uint32_t (*pong_frame)[40] = (volatile uint32_t (*)[40])0x00004000;

    *gpio_oe = 0x00000000; // GPIO all inputs

    // Ball
    int32_t ball_x  = 20;
    int32_t ball_y  = 15;
    int32_t ball_dx = 1;
    int32_t ball_dy = 1;

    // Paddles
    int32_t p_size = 6;
    int32_t p1_x   = 2;
    int32_t p1_y   = 12;

    int32_t p2_x   = width - 3;
    int32_t p2_y   = 12;

    // Clear screen to black
    for(int i = 0; i < height; i++) {
        for(int j = 0; j < width; j++) {
            pong_frame[i][j] = 0x0000;
        }
    }

    bool game_on = true;
    uint32_t tick = 0;
    const uint32_t BALL_SPEED_MASK = 3u;

    while(game_on == true) {
        // ~60 Hz pacing
        for(volatile int d = 0; d < 55000; d++) {}
        tick++;

        // Read onboard pushbuttons PB0..PB3
        uint32_t btns = *gpio_data & 0x0Fu;

        // Erase old paddles & ball
        for(int p = 0; p < p_size; p++) {
            pong_frame[p1_y + p][p1_x] = 0x0000;
            pong_frame[p2_y + p][p2_x] = 0x0000;
        }
        pong_frame[ball_y][ball_x] = 0x0000;

        // Player 1: PB0 = Up, PB1 = Down
        if ((btns & (1u << 0)) && (p1_y > 0))                 p1_y--;
        if ((btns & (1u << 1)) && (p1_y < (height - p_size))) p1_y++;

        // Player 2: PB2 = Up, PB3 = Down
        if ((btns & (1u << 2)) && (p2_y > 0))                 p2_y--;
        if ((btns & (1u << 3)) && (p2_y < (height - p_size))) p2_y++;

        // Update ball
        if ((tick & BALL_SPEED_MASK) == 0) {
            // Left/right walls reset ball to center
            if (ball_x >= width - 1) {
                ball_x  = 20;
                ball_y  = 15;
                ball_dx = -1;
            }
            else if (ball_x <= 0) {
                ball_x  = 20;
                ball_y  = 15;
                ball_dx = 1;
            }
            else {
                // Top/bottom walls bounce
                if (ball_y >= height - 1) ball_dy = -1;
                else if (ball_y <= 0)     ball_dy = 1;

                // Paddle collisions
                if ((ball_x == p1_x + 1) && (ball_dx < 0) &&
                    (ball_y >= p1_y) && (ball_y < p1_y + p_size)) {
                    ball_dx = 1;
                }

                if ((ball_x == p2_x - 1) && (ball_dx > 0) &&
                    (ball_y >= p2_y) && (ball_y < p2_y + p_size)) {
                    ball_dx = -1;
                }

                ball_y += ball_dy;
                ball_x += ball_dx;
            }
        }

        // Draw paddles & ball
        for(int p = 0; p < p_size; p++) {
            pong_frame[p1_y + p][p1_x] = 0x0FFF;
            pong_frame[p2_y + p][p2_x] = 0x0FFF;
        }
        pong_frame[ball_y][ball_x] = 0x0FFF;
    }
}