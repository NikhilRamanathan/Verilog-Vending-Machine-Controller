# Core RTL used by simulation, generic synthesis, and formal checks.
# UART/display modules are kept out of sim unless the FPGA wrapper is built.
CORE_RTL = rtl/input_conditioner.v rtl/coin_handler.v rtl/product_controller.v \
           rtl/inventory_manager.v rtl/vending_machine_top.v
FPGA_RTL = $(CORE_RTL) rtl/sevenseg_driver.v rtl/uart_tx.v \
           rtl/transaction_logger.v rtl/basys3_vending_top.v
TB = tb/vending_machine_tb.v

.PHONY: sim synth formal cover sby-cover basys3-yosys basys3-vivado clean

sim:
	mkdir -p sim
	iverilog -o sim/vending_machine_tb.vvp $(CORE_RTL) $(TB)
	cd sim && vvp vending_machine_tb.vvp

synth:
	yosys synth/run.ys > synth/synthesis_report.txt

formal:
	yosys formal/run_formal.ys > formal/formal_report.txt

cover:
	yosys formal/run_cover.ys > formal/cover_report.txt

sby-cover:
	# Requires SymbiYosys and an SMT solver such as yices.
	cd formal && sby -f vending.sby cover

basys3-yosys:
	yosys synth/run_basys3_yosys.ys > synth/basys3_yosys_report.txt

basys3-vivado:
	vivado -mode batch -source fpga/vivado_basys3.tcl

clean:
	rm -rf sim/*.vvp sim/*.vcd waveform.vcd vivado_build *.jou *.log formal/vending_cover
