`ifndef VERILATOR
module testbench;
  reg [4095:0] vcdfile;
  reg clock;
`else
module testbench(input clock, output reg genclock);
  initial genclock = 1;
`endif
  reg genclock = 1;
  reg [31:0] cycle = 0;
  wire [0:0] PI_clk = clock;
  reg [0:0] PI_refill;
  reg [0:0] PI_cancel;
  reg [0:0] PI_coin_5;
  reg [2:0] PI_product_select;
  reg [0:0] PI_rst;
  reg [0:0] PI_coin_10;
  reg [0:0] PI_coin_20;
  reg [0:0] PI_service_mode;
  vending_machine_top UUT (
    .clk(PI_clk),
    .refill(PI_refill),
    .cancel(PI_cancel),
    .coin_5(PI_coin_5),
    .product_select(PI_product_select),
    .rst(PI_rst),
    .coin_10(PI_coin_10),
    .coin_20(PI_coin_20),
    .service_mode(PI_service_mode)
  );
`ifndef VERILATOR
  initial begin
    if ($value$plusargs("vcd=%s", vcdfile)) begin
      $dumpfile(vcdfile);
      $dumpvars(0, testbench);
    end
    #5 clock = 0;
    while (genclock) begin
      #5 clock = 0;
      #5 clock = 1;
    end
  end
`endif
  initial begin
`ifndef VERILATOR
    #1;
`endif
    // UUT.$auto$async2sync.\cc:107:execute$1097  = 1'b0;
    // UUT.$auto$async2sync.\cc:116:execute$1095  = 1'b1;
    // UUT.$auto$async2sync.\cc:116:execute$1101  = 1'b1;
    // UUT.$auto$async2sync.\cc:116:execute$1107  = 1'b1;
    // UUT.$auto$async2sync.\cc:116:execute$1113  = 1'b1;
    UUT._witness_.anyinit_procdff_817 = 8'b10000000;
    UUT._witness_.anyinit_procdff_820 = 3'b000;
    UUT._witness_.anyinit_procdff_823 = 1'b0;
    UUT._witness_.anyinit_procdff_826 = 1'b0;
    UUT._witness_.anyinit_procdff_829 = 1'b0;
    UUT._witness_.anyinit_procdff_832 = 1'b1;
    UUT._witness_.anyinit_procdff_835 = 1'b0;
    UUT._witness_.anyinit_procdff_838 = 1'b0;
    UUT._witness_.anyinit_procdff_841 = 4'b0000;
    UUT._witness_.anyinit_procdff_844 = 4'b0000;
    UUT._witness_.anyinit_procdff_847 = 8'b00000000;
    UUT._witness_.anyinit_procdff_850 = 8'b00000000;
    UUT._witness_.anyinit_procdff_853 = 3'b000;
    UUT._witness_.anyinit_procdff_856 = 32'b00000000000000000000000000000000;
    UUT._witness_.anyinit_procdff_859 = 1'b0;
    UUT._witness_.anyinit_procdff_865 = 3'b000;
    UUT._witness_.anyinit_procdff_868 = 3'b000;
    UUT._witness_.anyinit_procdff_871 = 3'b000;
    UUT._witness_.anyinit_procdff_874 = 3'b000;
    UUT._witness_.anyinit_procdff_877 = 8'b00000000;
    UUT.inv._witness_.anyinit_procdff_783 = 4'b0000;
    UUT.inv._witness_.anyinit_procdff_786 = 4'b0000;
    UUT.inv._witness_.anyinit_procdff_789 = 4'b0000;
    UUT.inv._witness_.anyinit_procdff_792 = 4'b0000;
    UUT.inv._witness_.anyinit_procdff_795 = 4'b0000;
    UUT.sync_cancel._witness_.anyinit_procdff_765 = 1'b0;
    UUT.sync_cancel._witness_.anyinit_procdff_768 = 1'b0;
    UUT.sync_cancel._witness_.anyinit_procdff_771 = 1'b0;
    UUT.sync_cancel._witness_.anyinit_procdff_774 = 1'b1;
    UUT.sync_cancel._witness_.anyinit_procdff_777 = 1'b0;
    UUT.sync_cancel._witness_.anyinit_procdff_780 = 8'b00000000;
    UUT.sync_coin10._witness_.anyinit_procdff_765 = 1'b0;
    UUT.sync_coin10._witness_.anyinit_procdff_768 = 1'b0;
    UUT.sync_coin10._witness_.anyinit_procdff_771 = 1'b0;
    UUT.sync_coin10._witness_.anyinit_procdff_774 = 1'b1;
    UUT.sync_coin10._witness_.anyinit_procdff_777 = 1'b0;
    UUT.sync_coin10._witness_.anyinit_procdff_780 = 8'b00000000;
    UUT.sync_coin20._witness_.anyinit_procdff_765 = 1'b0;
    UUT.sync_coin20._witness_.anyinit_procdff_768 = 1'b0;
    UUT.sync_coin20._witness_.anyinit_procdff_771 = 1'b0;
    UUT.sync_coin20._witness_.anyinit_procdff_774 = 1'b1;
    UUT.sync_coin20._witness_.anyinit_procdff_777 = 1'b0;
    UUT.sync_coin20._witness_.anyinit_procdff_780 = 8'b00000000;
    UUT.sync_coin5._witness_.anyinit_procdff_765 = 1'b0;
    UUT.sync_coin5._witness_.anyinit_procdff_768 = 1'b0;
    UUT.sync_coin5._witness_.anyinit_procdff_771 = 1'b0;
    UUT.sync_coin5._witness_.anyinit_procdff_774 = 1'b1;
    UUT.sync_coin5._witness_.anyinit_procdff_777 = 1'b0;
    UUT.sync_coin5._witness_.anyinit_procdff_780 = 8'b00000000;
    UUT.sync_refill._witness_.anyinit_procdff_765 = 1'b0;
    UUT.sync_refill._witness_.anyinit_procdff_768 = 1'b0;
    UUT.sync_refill._witness_.anyinit_procdff_771 = 1'b0;
    UUT.sync_refill._witness_.anyinit_procdff_774 = 1'b1;
    UUT.sync_refill._witness_.anyinit_procdff_777 = 1'b0;
    UUT.sync_refill._witness_.anyinit_procdff_780 = 8'b00000000;

    // state 0
    PI_refill = 1'b0;
    PI_cancel = 1'b0;
    PI_coin_5 = 1'b0;
    PI_product_select = 3'b000;
    PI_rst = 1'b0;
    PI_coin_10 = 1'b0;
    PI_coin_20 = 1'b0;
    PI_service_mode = 1'b0;
  end
  always @(posedge clock) begin
    // state 1
    if (cycle == 0) begin
      PI_refill <= 1'b0;
      PI_cancel <= 1'b0;
      PI_coin_5 <= 1'b0;
      PI_product_select <= 3'b000;
      PI_rst <= 1'b0;
      PI_coin_10 <= 1'b0;
      PI_coin_20 <= 1'b0;
      PI_service_mode <= 1'b0;
    end

    genclock <= cycle < 1;
    cycle <= cycle + 1;
  end
endmodule
