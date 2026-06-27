`timescale 1ns/1ps

module input_conditioner #(
    parameter DEBOUNCE_MAX = 8'd3
) (
    input  wire clk,
    input  wire rst,
    input  wire async_in,
    output reg  pulse_out,
    output reg  level_out
);
    // Two-flop synchronizer to reduce metastability risk, then a counter that
    // requires the signal to stay stable for DEBOUNCE_MAX cycles before
    // we accept the new level.  I used 3 for faster simulation, but the Basys3
    // wrapper passes 20 because real pushbuttons are noisier than the TB.
    reg sync_0;
    reg sync_1;
    reg prev_level;
    reg [7:0] debounce_count;

    // Reset should be released when external buttons are idle. If a button is
    // already held at reset release, the debounced level will settle after the
    // normal synchronizer/debounce latency.
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            sync_0 <= 1'b0;
            sync_1 <= 1'b0;
            level_out <= 1'b0;
            prev_level <= 1'b0;
            pulse_out <= 1'b0;
            debounce_count <= 8'd0;
        end else begin
            sync_0 <= async_in;
            sync_1 <= sync_0;
            prev_level <= level_out;
            // Rising-edge pulse generated from the accepted debounced level,
            // not directly from async_in. That keeps button bounce from creating
            // multiple coin/refill/cancel events.
            pulse_out <= level_out & ~prev_level;

            if (sync_1 == level_out) begin
                debounce_count <= 8'd0;  // stable: reset the glitch counter
            end else if (debounce_count >= DEBOUNCE_MAX) begin
                // held long enough -- accept the new level
                level_out <= sync_1;
                debounce_count <= 8'd0;
            end else begin
                debounce_count <= debounce_count + 8'd1;
            end
        end
    end
endmodule
