module zynq_top (
    input  wire       clk,
    input  wire       rst_n,
    inout  wire [9:0] gpio_inout, // All 10 bidirectional GPIOs
    output wire       tx,
    input  wire       rx,
    output wire       hs,
    output wire       vs,
    output wire [3:0] red,
    output wire [3:0] green,
    output wire [3:0] blue
);

    soc_flash_wrapper soc (
        .clk        (clk),
        .rst_n      (rst_n),
        .rx         (rx),
        .tx         (tx),
        .gpio_inout (gpio_inout),
        .hs         (hs),
        .vs         (vs),
        .red        (red),
        .green      (green),
        .blue       (blue)
    );

endmodule