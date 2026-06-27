`timescale 1ns/1ps

module inventory_manager #(
    parameter MAX_STOCK = 4'd5
) (
    input  wire       clk,
    input  wire       rst,
    input  wire       service_mode,
    input  wire       refill,
    input  wire       dispense_en,
    input  wire [2:0] product_id,
    output reg        out_of_stock,
    output reg  [3:0] stock_water,
    output reg  [3:0] stock_juice,
    output reg  [3:0] stock_chips,
    output reg  [3:0] stock_soda,
    output reg  [3:0] stock_candy
);
    localparam PRODUCT_WATER = 3'd1;
    localparam PRODUCT_JUICE = 3'd2;
    localparam PRODUCT_CHIPS = 3'd3;
    localparam PRODUCT_SODA  = 3'd4;
    localparam PRODUCT_CANDY = 3'd5;

    // out_of_stock is checked before the FSM allows a dispense. The extra
    // stock != 0 guard below is just a defensive check; I kept it because
    // it makes the inventory block safer even if the top FSM is changed later.
    always @(*) begin
        out_of_stock = 1'b0;

        case (product_id)
            PRODUCT_WATER: out_of_stock = (stock_water == 4'd0);
            PRODUCT_JUICE: out_of_stock = (stock_juice == 4'd0);
            PRODUCT_CHIPS: out_of_stock = (stock_chips == 4'd0);
            PRODUCT_SODA:  out_of_stock = (stock_soda == 4'd0);
            PRODUCT_CANDY: out_of_stock = (stock_candy == 4'd0);
            default:       out_of_stock = 1'b0;
        endcase
    end

    // Refill restores all products at once. I kept one refill input instead
    // of separate refill buttons because the Basys3 demo already uses most
    // of the visible I/O.
    // TODO: keep per-product refill counts if this is extended into a more
    // realistic vending-machine model.
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            stock_water <= MAX_STOCK;
            stock_juice <= MAX_STOCK;
            stock_chips <= MAX_STOCK;
            stock_soda  <= MAX_STOCK;
            stock_candy <= MAX_STOCK;
        end else if (service_mode && refill) begin
            stock_water <= MAX_STOCK;
            stock_juice <= MAX_STOCK;
            stock_chips <= MAX_STOCK;
            stock_soda  <= MAX_STOCK;
            stock_candy <= MAX_STOCK;
        end else if (dispense_en) begin
            // dispense_en should only arrive after the top FSM checks stock.
            // I still keep the non-zero guard in each case to avoid underflow if
            // this module is reused somewhere else.
            case (product_id)
                PRODUCT_WATER: begin
                    if (stock_water != 4'd0)
                        stock_water <= stock_water - 4'd1;
                end
                PRODUCT_JUICE: begin
                    if (stock_juice != 4'd0)
                        stock_juice <= stock_juice - 4'd1;
                end
                PRODUCT_CHIPS: begin
                    if (stock_chips != 4'd0)
                        stock_chips <= stock_chips - 4'd1;
                end
                PRODUCT_SODA: begin
                    if (stock_soda != 4'd0)
                        stock_soda <= stock_soda - 4'd1;
                end
                PRODUCT_CANDY: begin
                    if (stock_candy != 4'd0)
                        stock_candy <= stock_candy - 4'd1;
                end
                default: begin
                    stock_water <= stock_water;
                    stock_juice <= stock_juice;
                    stock_chips <= stock_chips;
                    stock_soda  <= stock_soda;
                    stock_candy <= stock_candy;
                end
            endcase
        end
    end
endmodule
