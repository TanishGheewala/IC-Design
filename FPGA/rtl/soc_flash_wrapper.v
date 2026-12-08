/*
*   soc + flash wrapper for vivado block design to connect to arm core on zynq platform
*   
*   using direct connection to spi in wrapper so no need to
*   have spi pins output
*/
module soc_flash_wrapper (
    input wire clk,
    input wire rst_n,
    input wire rx,
    output wire tx,
    inout wire [9:0] gpio_inout,
    output wire hs,
    output wire vs,
    output wire [3:0] red,
    output wire [3:0] green,
    output wire [3:0] blue
);

    //gpio and flash wires
    wire [9:0] gpio_in;
    wire [9:0] gpio_out;
    wire [9:0] gpio_oe;
    wire sclk;
    wire mosi;
    wire miso;
    wire cs_n;

    //soc
    soc_synth_vga soc(
        .clk(clk),
        .rst_n(rst_n),
        .rx(rx),
        .tx(tx),
        .sclk(sclk),
        .mosi(mosi),
        .miso(miso),
        .cs_n(cs_n),
        .gpio_in(gpio_in),
        .gpio_out(gpio_out),
        .gpio_oe(gpio_oe),
        .hs(hs),
        .vs(vs),
        .red(red),
        .green(green),
        .blue(blue)
    );

    // Explicit Xilinx IOBUF primitives so input pins never get trimmed
    genvar i;
    generate
        for (i = 0; i < 10; i = i + 1) begin : gen_gpio_pads
            IOBUF gpio_iobuf (
                .O  (gpio_in[i]),
                .IO (gpio_inout[i]),
                .I  (gpio_out[i]),
                .T  (~gpio_oe[i])
            );
        end
    endgenerate

    //flash model with 6KB mem
    spi_flash_model #(
        .MEM_BYTES(6144),
        .INIT_FILE("/home/tachyon/senior_design/FPGA/programs/compiled_programs/vga_test.hex")
    )
    flash_memory(
        .clk(clk),
        .rst_n(rst_n),
        .sclk(sclk),
        .mosi(mosi),
        .miso(miso),
        .cs_n(cs_n)
    );
    
endmodule