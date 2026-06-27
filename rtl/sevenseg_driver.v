`timescale 1ns/1ps

module sevenseg_driver (
    input  wire       clk,
    input  wire       rst,
    input  wire [7:0] balance,
    input  wire [7:0] change_amount,
    output reg  [6:0] seg,
    output reg        dp,
    output reg  [3:0] an
);
    reg [15:0] refresh_count;
    reg [3:0] digit;
    reg [11:0] balance_bcd;
    reg [11:0] change_bcd;
    integer i;

    // I first wrote this with /10 and %10, but that inferred big dividers.
    // Shift-add-3 is small enough for this little Basys3 display job.
    always @(*) begin
        balance_bcd = 12'd0;
        for (i = 7; i >= 0; i = i - 1) begin
            if (balance_bcd[3:0] >= 4'd5)
                balance_bcd[3:0] = balance_bcd[3:0] + 4'd3;
            if (balance_bcd[7:4] >= 4'd5)
                balance_bcd[7:4] = balance_bcd[7:4] + 4'd3;
            if (balance_bcd[11:8] >= 4'd5)
                balance_bcd[11:8] = balance_bcd[11:8] + 4'd3;
            balance_bcd = {balance_bcd[10:0], balance[i]};
        end

        change_bcd = 12'd0;
        for (i = 7; i >= 0; i = i - 1) begin
            if (change_bcd[3:0] >= 4'd5)
                change_bcd[3:0] = change_bcd[3:0] + 4'd3;
            if (change_bcd[7:4] >= 4'd5)
                change_bcd[7:4] = change_bcd[7:4] + 4'd3;
            if (change_bcd[11:8] >= 4'd5)
                change_bcd[11:8] = change_bcd[11:8] + 4'd3;
            change_bcd = {change_bcd[10:0], change_amount[i]};
        end
    end

    // refresh_count[15:14] gives a simple four-digit scan without a separate
    // clock divider module. I left it approximate because this display only
    // needs to be readable to the eye, not cycle-accurate.
    always @(posedge clk or posedge rst) begin
        if (rst)
            refresh_count <= 16'd0;
        else
            refresh_count <= refresh_count + 16'd1;
    end

    always @(*) begin
        dp = 1'b1;
        an = 4'b1111;
        digit = 4'd0;

        // Lower two digits show change, upper two digits show balance.
        // That was enough for the demo, although a menu/status page would be
        // nicer if I expand the Basys3 version later.
        case (refresh_count[15:14])
            2'b00: begin
                an = 4'b1110;
                digit = change_bcd[3:0];
            end
            2'b01: begin
                an = 4'b1101;
                digit = change_bcd[7:4];
            end
            2'b10: begin
                an = 4'b1011;
                digit = balance_bcd[3:0];
            end
            default: begin
                an = 4'b0111;
                digit = balance_bcd[7:4];
            end
        endcase

        case (digit)
            4'd0: seg = 7'b1000000;
            4'd1: seg = 7'b1111001;
            4'd2: seg = 7'b0100100;
            4'd3: seg = 7'b0110000;
            4'd4: seg = 7'b0011001;
            4'd5: seg = 7'b0010010;
            4'd6: seg = 7'b0000010;
            4'd7: seg = 7'b1111000;
            4'd8: seg = 7'b0000000;
            4'd9: seg = 7'b0010000;
            default: seg = 7'b1111111;
        endcase
    end
endmodule
