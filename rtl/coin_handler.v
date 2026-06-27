`timescale 1ns/1ps

// Stateless coin decoder: raw switch/button inputs (debounced upstream) -> coin value.
// If two coin buttons are hit together I treat it as invalid instead of
// guessing which coin the user meant.
// TODO: add a service alert to count how often this fires; repeated hits
// probably mean a stuck button or a noisy coin input, not a normal user case.

module coin_handler (
    input  wire       coin_5,
    input  wire       coin_10,
    input  wire       coin_20,
    output wire [7:0] coin_value,
    output wire       coin_valid,
    output wire       invalid_coin   // two or more inputs asserted simultaneously
);
    // 3'b000 idle case: all zeros -- coin_valid stays 0. The top FSM checks
    // invalid_coin before accepting coin_value, so the priority expression below
    // is safe even though it technically picks coin_5 first.
    assign coin_valid   = coin_5 | coin_10 | coin_20;
    assign invalid_coin = (coin_5 & coin_10) | (coin_5 & coin_20) |
                          (coin_10 & coin_20);
    assign coin_value   = coin_5  ? 8'd5  :
                          coin_10 ? 8'd10 :
                          coin_20 ? 8'd20 : 8'd0;
endmodule
