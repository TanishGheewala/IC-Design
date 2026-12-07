/*
* soc.sv is the top-most module of the chip. It contains the modules
* that make up the ASIC. This is adapted to work witht the vga for demo.
*
*/

`timescale 1ns/1ps
`include "macros_vga.vh"

module soc #(
    parameter ROM_INITIAL_FILE = "test_program.hex",
    parameter MEMORY_ADDR_WIDTH = 15,
    parameter GPIO_WIDTH = 10
)
(
    soc_interface soc_if
);

    //commands user can input to microcontroller
    typedef enum logic [7:0] {
        NOP,
        CORE_HALT,
        RETURN_REG,
        RETURN_MEM,
        RETURN_PC,
        FLASH_WRITE,
        CORE_RESUME = 8'hff
    }debug_command_t;
    
    //rom wires
    logic rom_write_en;
    logic [`DATA_WIDTH-1:0] rom_write;
    logic [`DATA_WIDTH-1:0] rom_read;
    logic [MEMORY_ADDR_WIDTH-1:0] rom_address;
    logic [3:0] rom_write_mask;

    //boot wires
    logic boot_write_en;
    logic flash_write_en;
    logic flash_write_done;
    logic [`DATA_WIDTH-1:0] boot_image_size;
    logic [`DATA_WIDTH-1:0] boot_write;
    logic [`DATA_WIDTH-1:0] boot_read;
    logic [MEMORY_ADDR_WIDTH-1:0] boot_address;
    logic [3:0] boot_write_mask;
    logic boot_done;
    
    //memory wires for mux
    logic [MEMORY_ADDR_WIDTH-1:0] memory_address;
    logic memory_write_en;
    logic [31:0] memory_write;
    logic [31:0] memory_read;

    //memory wires for vga
    logic [10:0] vga_address;
    logic vga_write_en;
    logic [11:0] vga_write;
    logic [11:0] vga_read;

    // Interfaces
    core_interface  core0_if();
    debug_interface_v2 debug_if();
    gpio_interface gpio_if();
    io_interface io_if();
    spi_interface spi_if();

    //vga
    vga_driver vga_port(
        .clk(soc_if.clk),
        .write_en(vga_write_en),
        .framebuffer_address(vga_address),
        .framebuffer_value(vga_write),
        .framebuffer_read(vga_read),
        .hs(soc_if.hs),
        .vs(soc_if.vs),
        .red_out(soc_if.red),
        .green_out(soc_if.green),
        .blue_out(soc_if.blue)
    );

    // Debug controller
    debug_controller_v2 debug_con (
        .debug_if(debug_if)
    );

    gpio gpio_block (
        .gpio_if(gpio_if),
        .bus(io_if)
    );

    bootloader bootl (
        .spi_if(spi_if.spi_dut),
        .mem_we(boot_write_en),
        .mem_wdata(boot_write),
        .mem_addr(boot_address),
        .mem_wmask(boot_write_mask),
        .boot_done(boot_done),
        .image_size(boot_image_size),
        .flash_write_en(flash_write_en),
        .flash_write_done(flash_write_done),
        .mem_rdata(boot_read)
    );

    // Data memory
    data_memory_sram2k data_memory (
        .clk      (soc_if.clk),
        .we       (memory_write_en),
        .wmask    (core0_if.memory_write_mask),
        .addr     (memory_address),
        .data_in  (memory_write),
        .data_out (memory_read)
    );

    //instruction rom
    instruction_memory_sram6k instruction_rom (
        .clk      (soc_if.clk),
        .we       (rom_write_en),
        .wmask    (rom_write_mask),
        .addr     (rom_address),
        .data_in  (rom_write),
        .data_out (rom_read)
    );

    // Processor core
    core #(
        .ADDR_WIDTH       (`ADDR_WIDTH),
        .MEM_DEPTH        (`MEM_DEPTH),
        .ROM_INITIAL_FILE (ROM_INITIAL_FILE),
        .RAM_INITIAL_FILE (""),
        .DEBUG_PRINT      (1'b0)
    ) core0 (
        .core_if(core0_if)
    );

    `ifndef SYNTHESIS
        initial begin
            $monitor("boot_done: %0h", boot_done);
        end
    `endif

    // Top-level and intermodule connections
    assign debug_if.clk = soc_if.clk;
    assign spi_if.clk = soc_if.clk;
    assign core0_if.clk = soc_if.clk;
    assign gpio_if.clk = soc_if.clk;
    assign gpio_if.rst_n = soc_if.rst_n;
    assign spi_if.rst_n = soc_if.rst_n;
    assign debug_if.rst_n = soc_if.rst_n;
    assign core0_if.rst_n = (!boot_done) ? 1'b0 : soc_if.rst_n;

    always_comb begin
        // Defaults to avoid latches
        rom_write_en = '0;
        rom_write = '0;
        rom_address = '0;
        rom_write_mask = '0;
        boot_read = '0;
        boot_image_size = debug_if.write_data;
        memory_address       = '0;
        memory_write_en      = 1'b0;
        memory_write         = '0;
        vga_address          = '0;
        vga_write_en         = 1'b0;
        vga_write            = '0;
        core0_if.memory_read = '0;
        io_if.addr  = '0;
        io_if.sel   = 1'b0;
        io_if.we    = 1'b0;
        io_if.wdata = '0;

        // UART debug connections
        debug_if.rx = soc_if.rx;
        soc_if.tx = debug_if.tx;

        // Debug-controller/core connections
        debug_if.core_data = core0_if.debug_data_return;
        core0_if.debug_address = debug_if.data_address;
        core0_if.debug_controller_instruction = debug_if.command;
        core0_if.core_halt = debug_if.core_halt;
        flash_write_en = debug_if.flash_write_en;
        debug_if.flash_write_done = flash_write_done;

        //in place of bootloader and gpio
        soc_if.gpio_out = gpio_if.gpio_out;
        soc_if.gpio_oe  = gpio_if.gpio_oe;
        gpio_if.gpio_in = soc_if.gpio_in;

        //bootloader connections
        soc_if.sclk = spi_if.sclk;
        soc_if.mosi = spi_if.mosi;
        spi_if.miso = soc_if.miso;
        soc_if.cs_n = spi_if.cs_n;

        //bootloader start up sequence
        if(!boot_done) begin
            rom_write_en = boot_write_en;
            rom_write_mask = boot_write_mask;
            rom_address = boot_address;
            rom_write = boot_write;
            boot_read = rom_read;
            core0_if.rom_read = '0;
        end
        else if(debug_if.command == FLASH_WRITE) begin
            rom_write_en = debug_if.write_en;
            rom_write_mask = '1;
            boot_image_size = debug_if.write_data;
            if(debug_if.write_en) begin
                rom_address = debug_if.data_address;
                rom_write = debug_if.write_data;
            end
            else begin
                rom_address = boot_address;
                rom_write = '0;
            end
            boot_read = rom_read;
            core0_if.rom_read = '0;
        end
        else begin
            rom_write_en = 1'b0;
            rom_write_mask = '0;
            rom_address = core0_if.rom_address;
            rom_write = '0;
            core0_if.rom_read = rom_read;
            boot_read = '0;
        end

        //gpio and memory mux
        // 0x4000 - 0x52BC : VGA (bit 14 = 1) -> vga_address = 0..1199
        // 0x1000 - 0x1FFF : GPIO (bit 12 = 1)
        // 0x0000 - 0x0FFF : Data Memory
        if (core0_if.memory_address[14]) begin
            vga_address          = core0_if.memory_address[12:2]; // 0..1199
            vga_write_en         = core0_if.memory_write_en;
            vga_write            = core0_if.memory_write[11:0];
            core0_if.memory_read = {20'd0, vga_read};
        end
        else if (core0_if.memory_address[12]) begin
            io_if.addr           = core0_if.memory_address[9:0];
            io_if.sel            = 1'b1;
            io_if.we             = core0_if.memory_write_en;
            io_if.wdata          = core0_if.memory_write;
            core0_if.memory_read = io_if.rdata;
        end
        else begin
            memory_address       = core0_if.memory_address[MEMORY_ADDR_WIDTH-1:0];
            memory_write_en      = core0_if.memory_write_en;
            memory_write         = core0_if.memory_write;
            core0_if.memory_read = memory_read;
        end
    end
endmodule