`timescale 1ns/1ps

// 8N1 UART transmitter.  CLK_DIV = clk_freq / baud_rate.
// At 100 MHz: CLK_DIV=868 → 115200 baud (868 * 115200 ≈ 99.98 MHz, close enough).
//
// I went through a couple of versions of this.  The first used a state machine
// with explicit START/DATA/STOP states but tracking which data bit was current
// made the code harder to read than it needed to be.  Shift register + counter
// turned out simpler: load {stop=1, data[7:0], start=0} and shift right once
// per baud period.  That automatically sequences start → d0 → d1 → ... → stop.
module uart_tx #(
    parameter CLK_DIV = 868
) (
    input  wire       clk,
    input  wire       rst,
    input  wire       tx_start,
    input  wire [7:0] tx_data,
    output reg        tx,
    output wire       tx_busy
);
    reg [9:0]  shift_reg;   // {stop, d7..d0, start} = 10 bits
    reg [15:0] baud_count;
    reg [3:0]  bit_count;
    reg        busy;

    assign tx_busy = busy;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            tx         <= 1'b1;  // idle line is high
            busy       <= 1'b0;
            bit_count  <= 4'd0;
            baud_count <= 16'd0;
            shift_reg  <= 10'h3FF;
        end else if (!busy) begin
            tx <= 1'b1;
            if (tx_start) begin
                // pack 10-bit frame, LSB = start bit (0). The line is driven
                // from shift_reg[0], so the byte goes out LSB-first as UART expects.
                shift_reg  <= {1'b1, tx_data, 1'b0};
                baud_count <= 16'd0;
                bit_count  <= 4'd10;
                busy       <= 1'b1;
            end
        end else begin
            if (baud_count < (CLK_DIV - 1)) begin
                baud_count <= baud_count + 16'd1;
            end else begin
                // one baud period elapsed -- drive next bit
                baud_count <= 16'd0;
                tx         <= shift_reg[0];
                shift_reg  <= {1'b1, shift_reg[9:1]};
                bit_count  <= bit_count - 4'd1;
                if (bit_count == 4'd1)
                    busy <= 1'b0;
            end
        end
    end
endmodule
