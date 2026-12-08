/*
*   Module to drive dilligent VGA.
*/
`timescale 1ns/1ps

module vga_driver #(parameter FRAME_WIDTH = 40, FRAME_HEIGHT = 30, FRAME_SIZE = FRAME_HEIGHT*FRAME_WIDTH, ADDR_WIDTH = 11, BLOCK_SIZE = 16)
    (
        input wire clk,
        input wire write_en,
        input wire [ADDR_WIDTH-1:0] framebuffer_address,
        input wire [11:0] framebuffer_value,
        output reg [11:0] framebuffer_read,
        output wire hs,
        output wire vs,
        output wire [3:0] red_out,
        output wire [3:0] green_out,
        output wire [3:0] blue_out
    );

    
    reg [11:0] framebuffer [0:FRAME_SIZE];

    integer k;
    initial begin
        for (k = 0; k < FRAME_SIZE; k = k + 1)
            framebuffer[k] = 12'd0;
    end
    
    reg [9:0] hs_counter = 0;
    reg [9:0] vs_counter = 0;
    reg hs_reg = 0;
    reg vs_reg = 0;

    reg [11:0] color_reg = 0;
    wire [ADDR_WIDTH-1:0] pixel_address = (vs_counter[8:4] * FRAME_WIDTH) + hs_counter[9:4];
    
    reg clk_counter = 0;

    always @(posedge clk) begin
        if (write_en && (framebuffer_address < FRAME_SIZE)) begin
            framebuffer[framebuffer_address] <= framebuffer_value;
        end
        else begin
            framebuffer_read <= framebuffer[framebuffer_address];
        end
    end

    //hs and vs counters
    always @(posedge clk) begin 
        if(clk_counter == 1) begin
            clk_counter <= 0;
            if(hs_counter == 799) begin
                hs_counter <= 0;
                if(vs_counter == 524) begin
                    vs_counter <= 0;
                end
                else begin
                    vs_counter <= vs_counter + 1;
                end
            end
            else begin
                hs_counter <= hs_counter + 1;
            end
        end
        else begin
            clk_counter <= clk_counter + 1;
        end
    end

    always @(posedge clk) begin
        hs_reg <= ~((hs_counter >= 656) && (hs_counter < 752));
        vs_reg <= ~((vs_counter >= 490) && (vs_counter < 492));

        if((hs_counter < 640) && (vs_counter < 480)) begin
            color_reg <= framebuffer[pixel_address];
        end
        else begin
            color_reg <= 0;
        end
    end

    assign red_out = color_reg[11:8];
    assign green_out = color_reg[7:4];
    assign blue_out = color_reg[3:0];
    assign hs = hs_reg;
    assign vs = vs_reg;
endmodule