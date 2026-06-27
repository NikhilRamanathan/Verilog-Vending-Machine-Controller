`timescale 1ns/1ps

module vending_machine_tb;
    reg clk;
    reg rst;
    reg coin_5;
    reg coin_10;
    reg coin_20;
    reg [2:0] product_select;
    reg cancel;
    reg service_mode;
    reg refill;

    wire [7:0] current_balance;
    wire [7:0] change_amount;
    wire [2:0] dispense_product;
    wire dispense_valid;
    wire insufficient_funds;
    wire refund_valid;
    wire out_of_stock;
    wire transaction_done;
    wire error;
    wire [3:0] stock_water;
    wire [3:0] stock_juice;
    wire [3:0] stock_chips;
    wire [3:0] stock_soda;
    wire [3:0] stock_candy;
    wire [3:0] state_debug;

    localparam PRODUCT_WATER = 3'd1;
    localparam PRODUCT_JUICE = 3'd2;
    localparam PRODUCT_CHIPS = 3'd3;
    localparam PRODUCT_SODA  = 3'd4;
    localparam PRODUCT_CANDY = 3'd5;

    integer pass_count;
    integer fail_count;

    // Captured at the transaction_done cycle. Many DUT outputs are one-cycle
    // pulses, so the testbench records them instead of checking them late.
    reg [2:0] last_dispense_product;
    reg [7:0] last_change_amount;
    reg       last_dispense_valid;
    reg       last_refund_valid;
    reg       last_transaction_done;

    vending_machine_top #(
        // Simulation uses a shorter timeout than the FPGA wrapper, but not
        // so short that it races the debounce delay in product-select tests.
        .MAX_STOCK(4'd2),
        .TIMEOUT_MAX(32'd60),
        .DEBOUNCE_MAX(8'd1)
    ) dut (
        .clk(clk),
        .rst(rst),
        .coin_5(coin_5),
        .coin_10(coin_10),
        .coin_20(coin_20),
        .product_select(product_select),
        .cancel(cancel),
        .service_mode(service_mode),
        .refill(refill),
        .current_balance(current_balance),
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

    always #5 clk = ~clk;

    // Global event capture. Some testbench helper tasks hold debounced inputs
    // for several cycles; the DUT can legitimately produce a one-cycle pulse
    // during that hold time. Capturing pulses here avoids missing them just
    // because the next checker task starts a few cycles later.
    always @(negedge clk) begin
        if (dispense_valid == 1'b1) begin
            last_dispense_valid   <= 1'b1;
            last_dispense_product <= dispense_product;
            last_change_amount    <= change_amount;
        end

        if (refund_valid == 1'b1) begin
            last_refund_valid  <= 1'b1;
            last_change_amount <= change_amount;
        end

        if (transaction_done == 1'b1) begin
            last_transaction_done <= 1'b1;
        end
    end

    task clear_inputs;
        begin
            coin_5 = 1'b0;
            coin_10 = 1'b0;
            coin_20 = 1'b0;
            product_select = 3'd0;
            cancel = 1'b0;
            service_mode = 1'b0;
            refill = 1'b0;
        end
    endtask

    task reset_transaction_capture;
        begin
            last_dispense_product = 3'd0;
            last_change_amount = 8'd0;
            last_dispense_valid = 1'b0;
            last_refund_valid = 1'b0;
            last_transaction_done = 1'b0;
        end
    endtask

    task apply_reset;
        begin
            rst = 1'b1;
            clear_inputs();
            repeat (3) @(posedge clk);
            rst = 1'b0;
            repeat (2) @(posedge clk);
        end
    endtask

    task insert_coin;
        input [7:0] value;
        begin
            // A coin can complete a previously under-funded transaction, so
            // clear the event capture before driving the input.
            reset_transaction_capture();
            // Hold the coin input for a few clocks so it survives the small
            // debounce delay used in simulation.
            @(negedge clk);
            coin_5 = (value == 8'd5);
            coin_10 = (value == 8'd10);
            coin_20 = (value == 8'd20);
            repeat (5) @(negedge clk);
            coin_5 = 1'b0;
            coin_10 = 1'b0;
            coin_20 = 1'b0;
            @(negedge clk);
            coin_5 = 1'b0;
            coin_10 = 1'b0;
            coin_20 = 1'b0;
            repeat (5) @(posedge clk);
        end
    endtask

    task select_product;
        input [2:0] product_id;
        begin
            // Product selection can start and complete a transaction, so clear
            // the capture before changing the switch level.
            reset_transaction_capture();
            // Drive the product switch and leave it stable while the watcher
            // task runs. Earlier I held the switch inside this task for many
            // cycles and only started waiting afterwards, which could miss the
            // one-cycle transaction_done pulse.
            @(negedge clk);
            product_select = product_id;
        end
    endtask

    task press_cancel;
        begin
            // Cancel/refund is only a one-cycle pulse after debounce, so start
            // capturing before holding the button.
            reset_transaction_capture();
            @(negedge clk);
            cancel = 1'b1;
            repeat (5) @(negedge clk);
            cancel = 1'b0;
            @(negedge clk);
            cancel = 1'b0;
        end
    endtask

    task refill_machine;
        begin
            // Refill is a service action, not part of a customer transaction.
            // Clear the customer-facing inputs first so a stale product switch
            // cannot start a new check while the refill button is settling.
            reset_transaction_capture();
            @(negedge clk);
            product_select = 3'd0;
            cancel = 1'b0;
            coin_5 = 1'b0;
            coin_10 = 1'b0;
            coin_20 = 1'b0;
            service_mode = 1'b1;
            refill = 1'b1;
            // refill is debounced but service_mode is raw, so keep service_mode
            // high long enough for the delayed refill pulse to arrive.
            repeat (16) @(negedge clk);
            service_mode = 1'b0;
            refill = 1'b0;
            @(negedge clk);
            service_mode = 1'b0;
            refill = 1'b0;
            repeat (8) @(posedge clk);
        end
    endtask

    task check_result;
        input condition;
        input [8*90-1:0] message;
        begin
            if (condition) begin
                pass_count = pass_count + 1;
                $display("TEST PASSED: %0s", message);
            end else begin
                fail_count = fail_count + 1;
                $display("TEST FAILED: %0s", message);
            end
        end
    endtask

    task wait_for_transaction_done;
        integer cycles;
        reg saw_done;
        begin
            // Watchdog stops the testbench from hanging forever if a state
            // transition is broken.  I sample on the falling edge so the DUT's
            // nonblocking assignments from the previous rising edge have settled.
            cycles = 0;
            saw_done = last_transaction_done;

            while (saw_done !== 1'b1 && cycles < 260) begin
                @(negedge clk);
                if (last_transaction_done == 1'b1)
                    saw_done = 1'b1;
                cycles = cycles + 1;
            end

            check_result(saw_done == 1'b1, "transaction_done asserted before watchdog timeout");
            // Release the product switch after the observed transaction. This
            // keeps the testbench from missing short pulses while still letting
            // the bus debounce settle back to 0 before the next test.
            product_select = 3'd0;
            repeat (8) @(posedge clk);
        end
    endtask

    task wait_for_insufficient_funds;
        integer cycles;
        reg saw_insufficient;
        begin
            // insufficient_funds is also a one-cycle registered flag.  Watch for
            // it over a short window instead of assuming it is still high later.
            cycles = 0;
            saw_insufficient = 1'b0;
            while (saw_insufficient !== 1'b1 && cycles < 140) begin
                @(negedge clk);
                if (insufficient_funds == 1'b1)
                    saw_insufficient = 1'b1;
                cycles = cycles + 1;
            end
            check_result(saw_insufficient == 1'b1,
                         "insufficient_funds asserted before watchdog timeout");
        end
    endtask

    task wait_for_error_pulse;
        integer cycles;
        reg saw_error;
        begin
            // error is intentionally a one-cycle pulse, so checking it many
            // cycles later is unreliable. Watch a short window and remember
            // whether the pulse appeared.
            saw_error = 1'b0;
            for (cycles = 0; cycles < 40; cycles = cycles + 1) begin
                @(negedge clk);
                if (error == 1'b1)
                    saw_error = 1'b1;
            end
            check_result(saw_error == 1'b1,
                         "multiple simultaneous coins generate an error pulse");
        end
    endtask

    initial begin
        $dumpfile("waveform.vcd");
        $dumpvars(0, vending_machine_tb);

        clk = 1'b0;
        rst = 1'b0;
        pass_count = 0;
        fail_count = 0;
        reset_transaction_capture();
        clear_inputs();

        $display("Starting 5-product vending machine controller testbench...");

        apply_reset();
        check_result(current_balance == 8'd0, "reset clears current balance");
        check_result(stock_water == 4'd2 && stock_juice == 4'd2 && stock_chips == 4'd2 &&
                     stock_soda == 4'd2 && stock_candy == 4'd2,
                     "reset initializes all five product inventories");

        // Test: exact payment path, no change expected.
        insert_coin(8'd10);
        insert_coin(8'd5);
        select_product(PRODUCT_WATER);
        wait_for_transaction_done();
        check_result(last_dispense_product == PRODUCT_WATER && last_change_amount == 8'd0 &&
                     last_dispense_valid == 1'b1,
                     "exact amount purchase dispenses water with zero change");

        // Test: over-payment path with change return.
        insert_coin(8'd20);
        insert_coin(8'd10);
        select_product(PRODUCT_JUICE);
        wait_for_transaction_done();
        check_result(last_dispense_product == PRODUCT_JUICE && last_change_amount == 8'd5 &&
                     last_dispense_valid == 1'b1,
                     "extra amount purchase dispenses juice and returns change");

        // Test: fourth product decode.
        insert_coin(8'd20);
        insert_coin(8'd10);
        select_product(PRODUCT_SODA);
        wait_for_transaction_done();
        check_result(last_dispense_product == PRODUCT_SODA && last_change_amount == 8'd0 &&
                     last_dispense_valid == 1'b1,
                     "soda purchase works as the fourth product");

        // Test: fifth product decode.
        insert_coin(8'd20);
        insert_coin(8'd20);
        select_product(PRODUCT_CANDY);
        wait_for_transaction_done();
        check_result(last_dispense_product == PRODUCT_CANDY && last_change_amount == 8'd0 &&
                     last_dispense_valid == 1'b1,
                     "candy purchase works as the fifth product");

        // Test: insufficient funds, then user cancellation.
        insert_coin(8'd10);
        select_product(PRODUCT_CHIPS);
        wait_for_insufficient_funds();
        press_cancel();
        wait_for_transaction_done();
        check_result(last_refund_valid == 1'b1 && last_change_amount == 8'd10,
                     "cancel after insufficient funds refunds balance");

        // Test: refund without product selection.
        insert_coin(8'd20);
        press_cancel();
        wait_for_transaction_done();
        check_result(last_refund_valid == 1'b1 && last_change_amount == 8'd20,
                     "cancel after inserting money returns full refund");

        // Test: reset in the middle of a transaction clears the balance.
        insert_coin(8'd20);
        @(negedge clk);
        rst = 1'b1;
        repeat (2) @(posedge clk);
        rst = 1'b0;
        repeat (4) @(posedge clk);
        check_result(current_balance == 8'd0 && transaction_done == 1'b0,
                     "reset during a transaction clears partial state");

        // Test: zero-balance WAIT_COIN should not timeout or create a refund.
        // There is no active transaction yet, so the controller can safely wait.
        repeat (16) @(posedge clk);
        check_result(current_balance == 8'd0 && refund_valid == 1'b0 && transaction_done == 1'b0,
                     "zero-balance wait does not create a timeout refund");

        // Test: timeout after partial payment and no selection. This is the case
        // that would be annoying on a real machine: user inserts money and walks
        // away, so the controller should refund automatically.
        // With zero balance, WAIT_COIN intentionally does not timeout.
        insert_coin(8'd20);
        wait_for_transaction_done();
        check_result(last_refund_valid == 1'b1 && last_change_amount == 8'd20,
                     "timeout refunds partial payment when no product is selected");

        // Test: more coins can be inserted after an under-funded selection.
        insert_coin(8'd20);
        select_product(PRODUCT_CANDY);
        wait_for_insufficient_funds();
        insert_coin(8'd20);
        wait_for_transaction_done();
        check_result(last_dispense_product == PRODUCT_CANDY && last_change_amount == 8'd0 &&
                     last_dispense_valid == 1'b1,
                     "coins after product selection complete an under-funded transaction");

        // Test: repeated cancel presses do not create a second refund.
        insert_coin(8'd20);
        press_cancel();
        wait_for_transaction_done();
        check_result(last_refund_valid == 1'b1 && last_change_amount == 8'd20,
                     "first cancel after refund returns inserted balance");
        press_cancel();
        repeat (12) @(posedge clk);
        check_result(last_refund_valid == 1'b0 && current_balance == 8'd0,
                     "repeated cancel after refund leaves balance cleared");

        // Test: service mode during a transaction clears partial balance.
        insert_coin(8'd20);
        @(negedge clk);
        service_mode = 1'b1;
        repeat (6) @(negedge clk);
        service_mode = 1'b0;
        repeat (6) @(posedge clk);
        check_result(current_balance == 8'd0,
                     "service mode during transaction clears partial balance");

        // Test: inventory reaches zero and out-of-stock path refunds.
        insert_coin(8'd20);
        select_product(PRODUCT_WATER);
        wait_for_transaction_done();
        insert_coin(8'd20);
        select_product(PRODUCT_WATER);
        wait_for_transaction_done();
        check_result(stock_water == 4'd0,
                     "inventory decrements water stock to zero");

        insert_coin(8'd20);
        select_product(PRODUCT_WATER);
        wait_for_transaction_done();
        check_result(last_refund_valid == 1'b1 && last_change_amount == 8'd20,
                     "out-of-stock product refunds inserted balance");

        // Test: service refill restores all counters.
        refill_machine();
        check_result(stock_water == 4'd2 && stock_juice == 4'd2 && stock_chips == 4'd2 &&
                     stock_soda == 4'd2 && stock_candy == 4'd2,
                     "service refill restores all five inventories");

        // Test: simultaneous coins should not be treated as a valid coin.
        // This mostly protects against a stuck/noisy button on the FPGA board.
        @(negedge clk);
        coin_5 = 1'b1;
        coin_10 = 1'b1;
        // Start watching while the bad input is still held; otherwise the
        // one-cycle error pulse can be missed before the check begins.
        wait_for_error_pulse();
        coin_5 = 1'b0;
        coin_10 = 1'b0;
        repeat (4) @(posedge clk);

        $display("--------------------------------------------------");
        $display("Total passed: %0d", pass_count);
        $display("Total failed: %0d", fail_count);
        $display("--------------------------------------------------");

        if (fail_count == 0)
            $display("ALL TESTS PASSED");
        else
            $display("SOME TESTS FAILED");

        $finish;
    end
endmodule
