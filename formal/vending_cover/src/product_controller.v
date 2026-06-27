`timescale 1ns/1ps

// Purely combinational price lookup -- no registers needed here.
// I considered making product_valid a registered signal, but that made the
// FSM one cycle slower for no real benefit. product_select is already
// synchronized/debounced in vending_machine_top, so this module can stay
// as a simple price decoder.
module product_controller #(
    parameter PRICE_WATER = 8'd15,
    parameter PRICE_JUICE = 8'd25,
    parameter PRICE_CHIPS = 8'd35,
    parameter PRICE_SODA  = 8'd30,
    parameter PRICE_CANDY = 8'd40
) (
    input  wire [2:0] product_select,
    output reg  [7:0] selected_price,
    output reg        product_valid
);
    localparam PRODUCT_NONE  = 3'd0;
    localparam PRODUCT_WATER = 3'd1;
    localparam PRODUCT_JUICE = 3'd2;
    localparam PRODUCT_CHIPS = 3'd3;
    localparam PRODUCT_SODA  = 3'd4;
    localparam PRODUCT_CANDY = 3'd5;

    // product_select == 3'd0 is treated as "nothing selected yet".
    // Invalid codes also fall through to product_valid=0, which lets the top
    // FSM keep waiting instead of entering an error for a harmless switch value.
    always @(*) begin
        selected_price = 8'd0;
        product_valid  = 1'b0;

        case (product_select)
            PRODUCT_WATER: begin
                selected_price = PRICE_WATER;
                product_valid  = 1'b1;
            end
            PRODUCT_JUICE: begin
                selected_price = PRICE_JUICE;
                product_valid  = 1'b1;
            end
            PRODUCT_CHIPS: begin
                selected_price = PRICE_CHIPS;
                product_valid  = 1'b1;
            end
            PRODUCT_SODA: begin
                selected_price = PRICE_SODA;
                product_valid  = 1'b1;
            end
            PRODUCT_CANDY: begin
                selected_price = PRICE_CANDY;
                product_valid  = 1'b1;
            end
            default: begin
                selected_price = 8'd0;
                product_valid  = 1'b0;
            end
        endcase
    end
endmodule
