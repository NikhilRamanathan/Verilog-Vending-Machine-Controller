`timescale 1ns/1ps

module basys3_vending_top (
    input  wire        clk,
    input  wire        btnC,
    input  wire        btnU,
    input  wire        btnL,
    input  wire        btnR,
    input  wire        btnD,
    input  wire [15:0] sw,
    output wire [15:0] led,
    output wire [6:0]  seg,
    output wire        dp,
    output wire [3:0]  an,
    output wire        uart_txd  // JA pmod pin 1 -- connect to USB-UART cable
);
    wire [7:0] balance;
    wire [7:0] change_amount;
    wire [2:0] dispense_product;
    wire dispense_valid;
    wire insufficient_funds;
    wire refund_valid;
    wire out_of_stock;
    wire transaction_done;
    wire error;
    wire [3:0] state_debug;
    // Stock wires -- previously left unconnected.  Now wired to LEDs so
    // you can see inventory at a glance during a board demo.
    wire [3:0] stock_water;
    wire [3:0] stock_juice;
    wire [3:0] stock_chips;
    wire [3:0] stock_soda;
    wire [3:0] stock_candy;

    // Basys3 mapping used for a small demo. I chose switches for product select
    // because they hold a stable product code, and buttons for coins because coin
    // insertion is naturally a pulse.
    // sw[2:0] selects product, sw[15] enables service mode,
    // btnU/btnL/btnR insert 5/10/20, btnD cancels, btnC refills or resets.
    vending_machine_top #(
        .MAX_STOCK(4'd5),
        // 100 MHz Basys3 clock: 100,000,000 cycles is about one second.
        // The simulation testbench overrides this with a much smaller value.
        .TIMEOUT_MAX(32'd100_000_000),
        .DEBOUNCE_MAX(8'd20)
    ) dut (
        .clk(clk),
        // sw[14] is reset instead of btnC because btnC is reused as refill
        // during service mode. This avoids reset/refill fighting each other.
        .rst(sw[14]),
        .coin_5(btnU),
        .coin_10(btnL),
        .coin_20(btnR),
        .product_select(sw[2:0]),
        .cancel(btnD),
        .service_mode(sw[15]),
        .refill(btnC),
        .current_balance(balance),
        .change_amount(change_amount),
        .dispense_product(dispense_product),
        .dispense_valid(dispense_valid),
        .insufficient_funds(insufficient_funds),
        .refund_valid(refund_valid),
        .out_of_stock(out_of_stock),
        .transaction_done(transaction_done),
        .error(error),
        .stock_water(stock_water),
        .stock_juice(stock_juice),
        .stock_chips(stock_chips),
        .stock_soda(stock_soda),
        .stock_candy(stock_candy),
        .state_debug(state_debug)
    );

    sevenseg_driver display_unit (
        .clk(clk),
        .rst(sw[14]),
        .balance(balance),
        .change_amount(change_amount),
        .seg(seg),
        .dp(dp),
        .an(an)
    );

    // The Basys3 only has 16 LEDs but we have 5 stock signals plus status.
    // For the board demo I only show in-stock bits for water/juice/chips;
    // the full 4-bit stock counts are still available in the core.
    // TODO: add a second 7-seg display page for soda/candy stock if I keep
    // expanding the FPGA demo.
    // LED map:
    //  [2:0]  -- dispensed product ID (lit during a transaction)
    //  [3]    -- dispense_valid pulse
    //  [4]    -- insufficient_funds
    //  [5]    -- refund_valid
    //  [6]    -- out_of_stock
    //  [7]    -- transaction_done
    //  [8]    -- error
    //  [12:9] -- FSM state (4 bits, handy with a Verilog waveform next to the board)
    //  [13]   -- water in stock
    //  [14]   -- juice in stock
    //  [15]   -- chips in stock
    //  (soda and candy are tracked internally but not mapped to LEDs yet)
    assign led[2:0]   = dispense_product;
    assign led[3]     = dispense_valid;
    assign led[4]     = insufficient_funds;
    assign led[5]     = refund_valid;
    assign led[6]     = out_of_stock;
    assign led[7]     = transaction_done;
    assign led[8]     = error;
    assign led[12:9]  = state_debug;
    assign led[13]    = (stock_water != 4'd0);
    assign led[14]    = (stock_juice != 4'd0);
    assign led[15]    = (stock_chips != 4'd0);

    // UART logger -- sends a short ASCII line after every transaction so you
    // can watch the machine's activity in a terminal without a logic analyzer.
    // Wire uart_txd to a JA pmod pin and connect a 3.3 V USB-UART adapter.
    transaction_logger #(
        .CLK_DIV(868)  // 100 MHz / 115200 baud
    ) logger (
        .clk(clk),
        .rst(sw[14]),
        .transaction_done(transaction_done),
        .dispense_valid(dispense_valid),
        .dispense_product(dispense_product),
        .refund_valid(refund_valid),
        .change_amount(change_amount),
        .uart_txd(uart_txd)
    );
endmodule
