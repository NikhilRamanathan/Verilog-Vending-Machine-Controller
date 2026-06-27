`timescale 1ns/1ps

// Vending machine top-level FSM.
//
// I kept the main controller in one top module on purpose. Splitting every
// state action into separate files looked cleaner at first, but it made the
// transaction flow harder to follow in simulation. The smaller helper blocks
// below handle only decoding, conditioning, and inventory.
//
// Ten-state Moore machine:
//   IDLE -> WAIT_COIN -> WAIT_SELECT -> CHECK_STOCK -> CHECK_BALANCE
//        -> DISPENSE  -> RETURN_CHANGE -> IDLE (happy path)
//        -> REFUND (timeout / cancel)
//        -> OUT_OF_STOCK, ERROR_STATE (exceptional paths)
//
// Datapaths are split into a clocked always block (registers) and a
// combinational always block (next-state + combinational outputs).
// Everything that drives downstream logic is a register -- no glitchy
// combinational outputs on the outputs.

module vending_machine_top #(
    parameter [3:0] MAX_STOCK    = 4'd5,
    parameter [31:0] TIMEOUT_MAX = 32'd100,
    parameter [7:0] DEBOUNCE_MAX = 8'd3
) (
    input  wire       clk,
    input  wire       rst,
    // Raw coin inputs -- passed through synchronizer + debounce internally
    input  wire       coin_5,
    input  wire       coin_10,
    input  wire       coin_20,
    // Product select bus (1-5; 0 = no selection)
    input  wire [2:0] product_select,
    // Control inputs
    input  wire       cancel,
    input  wire       service_mode,
    input  wire       refill,
    // Outputs
    output wire [7:0] current_balance,
    output reg  [7:0] change_amount,
    output reg  [2:0] dispense_product,
    output reg        dispense_valid,
    output reg        insufficient_funds,
    output reg        refund_valid,
    output reg        out_of_stock,
    output reg        transaction_done,
    output reg        error,
    output wire [3:0] stock_water,
    output wire [3:0] stock_juice,
    output wire [3:0] stock_chips,
    output wire [3:0] stock_soda,
    output wire [3:0] stock_candy,
    output reg  [3:0] state_debug   // registered copy of state for LED readout
);

    // ----------------------------------------------------------------
    // State encoding
    // ----------------------------------------------------------------
    localparam [3:0]
        IDLE          = 4'd0,
        WAIT_COIN     = 4'd1,
        WAIT_SELECT   = 4'd2,
        CHECK_STOCK   = 4'd3,
        CHECK_BALANCE = 4'd4,
        DISPENSE      = 4'd5,
        RETURN_CHANGE = 4'd6,
        REFUND        = 4'd7,
        OUT_OF_STOCK  = 4'd8,
        ERROR_STATE   = 4'd9;

    localparam [2:0] PRODUCT_NONE = 3'd0;

    // ----------------------------------------------------------------
    // Internal registers
    // ----------------------------------------------------------------
    reg [3:0] state;
    reg [3:0] next_state;
    reg [7:0] balance;
    reg [7:0] selected_price_reg;
    reg [2:0] selected_product;
    reg [31:0] timeout_counter;
    reg       inventory_dispense;     // registered enable to inventory_manager
`ifdef FORMAL
    reg       past_valid;
`endif

    // ----------------------------------------------------------------
    // Debounced / synchronised input pulses from input_conditioner
    // ----------------------------------------------------------------
    wire coin5_pulse, coin10_pulse, coin20_pulse, cancel_pulse, refill_pulse;
    wire coin5_level, coin10_level, coin20_level, cancel_level, refill_level;

    reg [2:0] product_sync0;
    reg [2:0] product_sync1;
    reg [2:0] product_level;
    reg [2:0] product_candidate;
    reg [7:0] product_debounce_count;
    wire [2:0] product_select_stable = product_level;

    input_conditioner #(.DEBOUNCE_MAX(DEBOUNCE_MAX)) sync_coin5 (
        .clk(clk), .rst(rst),
        .async_in(coin_5),
        .pulse_out(coin5_pulse), .level_out(coin5_level)
    );
    input_conditioner #(.DEBOUNCE_MAX(DEBOUNCE_MAX)) sync_coin10 (
        .clk(clk), .rst(rst),
        .async_in(coin_10),
        .pulse_out(coin10_pulse), .level_out(coin10_level)
    );
    input_conditioner #(.DEBOUNCE_MAX(DEBOUNCE_MAX)) sync_coin20 (
        .clk(clk), .rst(rst),
        .async_in(coin_20),
        .pulse_out(coin20_pulse), .level_out(coin20_level)
    );
    input_conditioner #(.DEBOUNCE_MAX(DEBOUNCE_MAX)) sync_cancel (
        .clk(clk), .rst(rst),
        .async_in(cancel),
        .pulse_out(cancel_pulse), .level_out(cancel_level)
    );
    input_conditioner #(.DEBOUNCE_MAX(DEBOUNCE_MAX)) sync_refill (
        .clk(clk), .rst(rst),
        .async_in(refill),
        .pulse_out(refill_pulse), .level_out(refill_level)
    );

    // Product select is a 3-bit switch bus, so debounce it as a bus instead
    // of bit-by-bit.  I tried thinking of this as three independent buttons,
    // but that can briefly create codes like 3'd7 while a user is moving the
    // switches. Waiting for the whole bus to settle is safer for the FPGA demo.
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            product_sync0          <= 3'd0;
            product_sync1          <= 3'd0;
            product_level          <= 3'd0;
            product_candidate      <= 3'd0;
            product_debounce_count <= 8'd0;
        end else begin
            product_sync0 <= product_select;
            product_sync1 <= product_sync0;

            if (product_sync1 == product_level) begin
                product_debounce_count <= 8'd0;
                product_candidate      <= product_sync1;
            end else if (product_sync1 != product_candidate) begin
                product_candidate      <= product_sync1;
                product_debounce_count <= 8'd0;
            end else if (product_debounce_count >= DEBOUNCE_MAX) begin
                product_level          <= product_candidate;
                product_debounce_count <= 8'd0;
            end else begin
                product_debounce_count <= product_debounce_count + 8'd1;
            end
        end
    end

    // ----------------------------------------------------------------
    // Coin decoder
    // ----------------------------------------------------------------
    wire [7:0] coin_value;
    wire       coin_valid;
    wire       invalid_coin;

    coin_handler coins (
        .coin_5(coin5_pulse),
        .coin_10(coin10_pulse),
        .coin_20(coin20_pulse),
        .coin_value(coin_value),
        .coin_valid(coin_valid),
        .invalid_coin(invalid_coin)
    );

    // ----------------------------------------------------------------
    // Product decoder (purely combinational)
    // ----------------------------------------------------------------
    wire [7:0] selected_price;
    wire       product_valid;

    product_controller #(
        .PRICE_WATER(8'd15),
        .PRICE_JUICE(8'd25),
        .PRICE_CHIPS(8'd35),
        .PRICE_SODA (8'd30),
        .PRICE_CANDY(8'd40)
    ) products (
        .product_select(product_select_stable),
        .selected_price(selected_price),
        .product_valid(product_valid)
    );

    // ----------------------------------------------------------------
    // Inventory manager
    // ----------------------------------------------------------------
    wire inv_out_of_stock;

    inventory_manager #(.MAX_STOCK(MAX_STOCK)) inv (
        .clk(clk), .rst(rst),
        .service_mode(service_mode),
        .refill(refill_pulse),
        .dispense_en(inventory_dispense),
        .product_id(selected_product),
        .out_of_stock(inv_out_of_stock),
        .stock_water(stock_water),
        .stock_juice(stock_juice),
        .stock_chips(stock_chips),
        .stock_soda(stock_soda),
        .stock_candy(stock_candy)
    );

    // ----------------------------------------------------------------
    // Balance overflow guard.
    // Use subtraction instead of (balance + coin_value > 250), because an
    // 8-bit addition can wrap before the comparison.  For example, 240 + 20
    // becomes 4 in 8 bits.  The expression below avoids that overflow.
    wire balance_would_overflow = coin_valid &&
                                  (balance > (8'd250 - coin_value));

    assign current_balance = balance;

    // ----------------------------------------------------------------
    // Clocked state register + datapath
    // ----------------------------------------------------------------
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            state              <= IDLE;
            balance            <= 8'd0;
            selected_product   <= PRODUCT_NONE;
            selected_price_reg <= 8'd0;
            change_amount      <= 8'd0;
            dispense_product   <= PRODUCT_NONE;
            dispense_valid     <= 1'b0;
            refund_valid       <= 1'b0;
            insufficient_funds <= 1'b0;
            out_of_stock       <= 1'b0;
            transaction_done   <= 1'b0;
            error              <= 1'b0;
            inventory_dispense <= 1'b0;
            timeout_counter    <= 32'd0;
            state_debug        <= IDLE;
`ifdef FORMAL
            past_valid         <= 1'b0;
`endif
        end else begin
            state       <= next_state;
            state_debug <= state;   // one-cycle lag -- useful on LEDs so you can
                                    // see which state caused the transition
`ifdef FORMAL
            past_valid  <= 1'b1;
`endif

            // Clear all single-cycle outputs at the top, set them in their
            // respective state cases below.  This is the Moore / registered-output
            // pattern: outputs are updated on the CLOCK after the state register
            // changes, so they never glitch. I used this style because it makes
            // pulses such as dispense_valid/refund_valid easy to check in the TB.
            dispense_valid     <= 1'b0;
            refund_valid       <= 1'b0;
            transaction_done   <= 1'b0;
            insufficient_funds <= 1'b0;
            out_of_stock       <= 1'b0;
            error              <= 1'b0;
            inventory_dispense <= 1'b0;

            case (state)
                IDLE: begin
                    balance            <= 8'd0;
                    change_amount      <= 8'd0;
                    dispense_product   <= PRODUCT_NONE;
                    selected_product   <= PRODUCT_NONE;
                    selected_price_reg <= 8'd0;
                    timeout_counter    <= 32'd0;
                    if (service_mode) balance <= 8'd0;
                end

                WAIT_COIN: begin
                    // Accept coins while waiting for a product selection.  If a
                    // product was already selected but the balance was too low,
                    // this state also accepts more coins and then re-checks the
                    // same selected item. I only let the timeout run after money
                    // exists; with zero balance there is nothing to refund.
                    if (coin_valid && !invalid_coin && !balance_would_overflow) begin
                        balance         <= balance + coin_value;
                        timeout_counter <= 32'd0;
                    end else if (balance != 8'd0) begin
                        timeout_counter <= timeout_counter + 32'd1;
                    end else begin
                        timeout_counter <= 32'd0;
                    end
                end

                WAIT_SELECT: begin
                    // The timeout counter starts from zero when we arrive here.
                    // If the user doesn't pick a product within TIMEOUT_MAX cycles
                    // (they left their coins in), the machine refunds automatically.
                    timeout_counter <= timeout_counter + 32'd1;
                    if (coin_valid && !invalid_coin && !balance_would_overflow) begin
                        balance         <= balance + coin_value;
                        timeout_counter <= 32'd0;
                    end
                    if (product_valid) begin
                        selected_product   <= product_select_stable;
                        selected_price_reg <= selected_price;
                        timeout_counter    <= 32'd0;
                    end
                end

                CHECK_STOCK: begin
                    // One state dedicated to the stock check so there is
                    // no combinational path from inv_out_of_stock to the balance
                    // registers (which have enough fanout already).
                    if (inv_out_of_stock)
                        out_of_stock <= 1'b1;
                end

                CHECK_BALANCE: begin
                    // If the balance is insufficient we loop back to WAIT_COIN
                    // and keep the selected product latched.  Additional coins
                    // then re-enter CHECK_BALANCE for the same product.
                    if (balance < selected_price_reg)
                        insufficient_funds <= 1'b1;
                end

                DISPENSE: begin
                    // Keep dispense_valid and inventory_dispense separate.
                    // dispense_valid is for external status/logging;
                    // inventory_dispense is the one-cycle write-enable for stock.
                    dispense_product   <= selected_product;
                    dispense_valid     <= 1'b1;
                    inventory_dispense <= 1'b1;
                    if (balance > selected_price_reg)
                        change_amount <= balance - selected_price_reg;
                    else
                        change_amount <= 8'd0;
                    balance            <= 8'd0;
                end

                RETURN_CHANGE: begin
                    // change_amount was set in DISPENSE; we hold it here for one
                    // more cycle so the 7-seg driver can show the value, then we
                    // signal transaction_done and go back to IDLE.
                    transaction_done <= 1'b1;
                    balance          <= 8'd0;
                end

                REFUND: begin
                    change_amount      <= balance;
                    refund_valid       <= 1'b1;
                    transaction_done   <= 1'b1;
                    balance            <= 8'd0;
                    selected_product   <= PRODUCT_NONE;
                    selected_price_reg <= 8'd0;
                end

                OUT_OF_STOCK: begin
                    // Hold the out_of_stock flag for one cycle so the display
                    // can show "no stock", then refund.
                end

                ERROR_STATE: begin
                    error <= 1'b1;
                end
            endcase
        end
    end

    // ----------------------------------------------------------------
    // Combinational next-state logic
    // ----------------------------------------------------------------
    always @(*) begin
        next_state = state;
        case (state)
            IDLE:
                next_state = service_mode ? IDLE : WAIT_COIN;

            WAIT_COIN: begin
                if (service_mode)
                    next_state = (balance != 8'd0) ? REFUND : IDLE;
                else if (cancel_pulse && balance != 8'd0)
                    next_state = REFUND;
                else if (invalid_coin || balance_would_overflow)
                    next_state = ERROR_STATE;
                else if (selected_product != PRODUCT_NONE && coin_valid)
                    next_state = CHECK_BALANCE;
                else if (product_valid && balance != 8'd0 && selected_product == PRODUCT_NONE)
                    // Ignore product switches while no money is inserted, and
                    // also ignore the still-held switch after an under-funded
                    // selection has already been latched. Otherwise the FSM can
                    // keep re-entering CHECK_BALANCE and miss a short cancel or
                    // coin pulse while bouncing through CHECK_STOCK/CHECK_BALANCE.
                    next_state = WAIT_SELECT;
                else if (balance != 8'd0 && timeout_counter >= TIMEOUT_MAX)
                    next_state = REFUND;
            end

            WAIT_SELECT: begin
                if (service_mode)
                    next_state = (balance != 8'd0) ? REFUND : IDLE;
                else if (cancel_pulse && balance != 8'd0)
                    next_state = REFUND;
                else if (invalid_coin || balance_would_overflow)
                    next_state = ERROR_STATE;
                else if (product_valid)
                    next_state = CHECK_STOCK;
                else if (timeout_counter >= TIMEOUT_MAX)
                    next_state = REFUND;
            end

            CHECK_STOCK:
                next_state = inv_out_of_stock ? OUT_OF_STOCK : CHECK_BALANCE;

            CHECK_BALANCE:
                // Insufficient funds: go back to WAIT_COIN so the user can
                // add more money while the selected product remains latched.
                next_state = (balance < selected_price_reg) ? WAIT_COIN : DISPENSE;

            DISPENSE:
                next_state = RETURN_CHANGE;

            RETURN_CHANGE:
                next_state = IDLE;

            REFUND:
                next_state = IDLE;

            OUT_OF_STOCK:
                next_state = REFUND;

            ERROR_STATE:
                // For this student/demo version I just flag the error for one
                // cycle and recover to IDLE. A real coin acceptor would probably
                // lock out or log the fault until service clears it.
                next_state = IDLE;

            default:
                next_state = IDLE;
        endcase
    end

    // ----------------------------------------------------------------
    // Formal verification properties
    // Wrapped in `ifdef FORMAL so synthesis tools see no assert() cells.
    // Activated by: yosys read_verilog -formal
    // ----------------------------------------------------------------
`ifdef FORMAL
    always @(posedge clk) begin
        if (!rst) begin
            // Invariants: values stay in legal ranges at all times
            assert(balance <= 8'd250);
            assert(stock_water <= MAX_STOCK);
            assert(stock_juice <= MAX_STOCK);
            assert(stock_chips <= MAX_STOCK);
            assert(stock_soda <= MAX_STOCK);
            assert(stock_candy <= MAX_STOCK);

            // A dispense and a refund cannot happen in the same cycle
            assert(!(refund_valid && dispense_valid));

            // When dispensing, the product ID is in-range and that product
            // must still have stock (inventory_manager decrements on dispense_en,
            // not dispense_valid, so the stock check is valid here)
            if (dispense_valid) begin
                assert(dispense_product >= 3'd1 && dispense_product <= 3'd5);
                if (dispense_product == 3'd1) assert(stock_water != 4'd0);
                if (dispense_product == 3'd2) assert(stock_juice != 4'd0);
                if (dispense_product == 3'd3) assert(stock_chips != 4'd0);
                if (dispense_product == 3'd4) assert(stock_soda != 4'd0);
                if (dispense_product == 3'd5) assert(stock_candy != 4'd0);
            end

            // When refund_valid fired on the previous clock, the registered
            // state had already returned to IDLE and the balance was zero.
            // Check the previous-cycle snapshot so a new IDLE coin on the next
            // transaction cannot falsely trip the post-condition.
            if (past_valid && !$past(rst)) begin
                if ($past(refund_valid))
                    assert($past(state) == IDLE && $past(balance) == 8'd0);
            end

            // Any completed transaction must leave balance at zero.
            // Same $past reasoning: check balance from the same cycle as
            // transaction_done, not one cycle later when IDLE can accept coins.
            if (past_valid && $past(transaction_done) && !$past(rst))
                assert($past(balance) == 8'd0);

            // dispense_valid and insufficient_funds are mutually exclusive:
            // CHECK_BALANCE only asserts one of them per cycle
            assert(!(dispense_valid && insufficient_funds));

            // dispense_valid is a one-cycle pulse: CHECK_BALANCE is only
            // occupied for one cycle before transitioning to DISPENSE or WAIT_COIN
            if (past_valid && !$past(rst)) begin
                assert(!(dispense_valid && $past(dispense_valid)));

                // Stock can only decrease when the previous stock was non-zero
                // (inventory_manager has its own guard, this cross-checks it)
                if (stock_water < $past(stock_water)) assert($past(stock_water) != 4'd0);
                if (stock_juice < $past(stock_juice)) assert($past(stock_juice) != 4'd0);
                if (stock_chips < $past(stock_chips)) assert($past(stock_chips) != 4'd0);
                if (stock_soda  < $past(stock_soda))  assert($past(stock_soda)  != 4'd0);
                if (stock_candy < $past(stock_candy)) assert($past(stock_candy) != 4'd0);
            end

            // Cover properties: source annotations for reachability witnesses.
            // I keep these next to the asserts because they document the
            // behaviours I expect to be reachable, not just the bad cases I want
            // to prevent. The Yosys assert script strips these; SymbiYosys can
            // drive them and generate witnesses.
            cover(dispense_valid);
            cover(refund_valid);
            cover(out_of_stock);
            cover(transaction_done && change_amount > 8'd0);
        end
    end
`endif

endmodule
