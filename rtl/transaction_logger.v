`timescale 1ns/1ps

// Watches for transaction_done pulses and serializes a short ASCII
// log line over UART after each one.
//
// Format:
//   Dispense:  "D:X,C:HH\n"  (9 bytes)
//     X  = product ID 1-5 as ASCII digit
//     HH = change amount in two hex nibbles
//   Refund:    "R:HH\n"       (5 bytes)
//     HH = refund amount in two hex nibbles
//
// Hex was an easy choice here -- no divider needed, just nibble masking.
// If a host terminal needs decimal I can add a conversion layer later.
//
// Timing note: transaction_done, change_amount, and dispense_product are
// all valid for exactly one clock cycle before IDLE clears them.  S_CAPTURE
// latches them on that cycle so S_SEND can take as long as it needs.
module transaction_logger #(
    parameter CLK_DIV = 868  // matches uart_tx default (100 MHz / 115200)
) (
    input  wire       clk,
    input  wire       rst,
    input  wire       transaction_done,
    input  wire       dispense_valid,
    input  wire [2:0] dispense_product,
    input  wire       refund_valid,
    input  wire [7:0] change_amount,
    output wire       uart_txd
);
    localparam S_IDLE    = 2'd0;
    localparam S_LOAD    = 2'd1;
    localparam S_SEND    = 2'd2;
    localparam S_TXWAIT  = 2'd3;

    reg [1:0]  log_state;
    reg [7:0]  msg [0:8];   // longest message is 9 bytes
    reg [3:0]  msg_len;
    reg [3:0]  msg_ptr;

    // captured at the transaction_done pulse
    reg        saved_is_dispense;
    reg [2:0]  saved_product;
    reg [7:0]  saved_change;

    reg        tx_start;
    reg [7:0]  tx_data_r;
    wire       tx_busy;

    uart_tx #(.CLK_DIV(CLK_DIV)) u_uart (
        .clk(clk),
        .rst(rst),
        .tx_start(tx_start),
        .tx_data(tx_data_r),
        .tx(uart_txd),
        .tx_busy(tx_busy)
    );

    // Convert a 4-bit nibble to its ASCII hex character.
    function [7:0] nibble_to_ascii;
        input [3:0] n;
        begin
            // 0-9 → '0'-'9' (48-57), A-F → 'A'-'F' (65-70)
            nibble_to_ascii = (n < 4'd10) ? (8'd48 + {4'd0, n})
                                           : (8'd55 + {4'd0, n});
        end
    endfunction

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            log_state        <= S_IDLE;
            tx_start         <= 1'b0;
            msg_ptr          <= 4'd0;
            msg_len          <= 4'd0;
            saved_is_dispense <= 1'b0;
            saved_product    <= 3'd0;
            saved_change     <= 8'd0;
        end else begin
            tx_start <= 1'b0;  // default: pulse tx_start for one cycle only

            case (log_state)
                S_IDLE: begin
                    // Latch signals on the same cycle they are valid.
                    // All three (transaction_done, dispense_product, change_amount)
                    // go to zero one cycle later when the FSM enters IDLE.
                    if (transaction_done) begin
                        // refund_valid has priority here: an out-of-stock or cancel
                        // transaction also raises transaction_done, but should log as R.
                        saved_is_dispense <= !refund_valid;
                        saved_product     <= dispense_product;
                        saved_change      <= change_amount;
                        log_state         <= S_LOAD;
                    end
                end

                S_LOAD: begin
                    msg_ptr <= 4'd0;
                    if (saved_is_dispense) begin
                        // "D:X,C:HH\n" -- 9 bytes
                        msg[0] <= 8'd68;  // 'D'
                        msg[1] <= 8'd58;  // ':'
                        msg[2] <= 8'd48 + {5'd0, saved_product};  // '1'..'5'
                        msg[3] <= 8'd44;  // ','
                        msg[4] <= 8'd67;  // 'C'
                        msg[5] <= 8'd58;  // ':'
                        msg[6] <= nibble_to_ascii(saved_change[7:4]);
                        msg[7] <= nibble_to_ascii(saved_change[3:0]);
                        msg[8] <= 8'd10;  // '\n'
                        msg_len <= 4'd9;
                    end else begin
                        // "R:HH\n" -- 5 bytes
                        msg[0] <= 8'd82;  // 'R'
                        msg[1] <= 8'd58;  // ':'
                        msg[2] <= nibble_to_ascii(saved_change[7:4]);
                        msg[3] <= nibble_to_ascii(saved_change[3:0]);
                        msg[4] <= 8'd10;  // '\n'
                        msg_len <= 4'd5;
                    end
                    log_state <= S_SEND;
                end

                S_SEND: begin
                    if (!tx_busy) begin
                        if (msg_ptr < msg_len) begin
                            tx_data_r <= msg[msg_ptr];
                            tx_start  <= 1'b1;
                            msg_ptr   <= msg_ptr + 4'd1;
                            log_state <= S_TXWAIT;
                        end else begin
                            log_state <= S_IDLE;
                        end
                    end
                end

                // Wait for UART to go busy (one cycle after tx_start) then
                // wait for it to finish before sending the next byte. This avoids
                // dropping bytes if tx_busy is still low in the same cycle tx_start fires.
                S_TXWAIT: begin
                    if (!tx_busy && !tx_start)
                        log_state <= S_SEND;
                end
            endcase
        end
    end
endmodule
