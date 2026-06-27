# Verilog Vending Machine Controller

## Overview

This is a Verilog HDL vending machine controller built around a finite state machine. I used it as a small front-end digital design project: coin inputs are conditioned, product selection is decoded, inventory is checked, the balance is tracked, and the controller handles dispense, change, cancel/refund, service refill, and basic error cases.

## Features

- Five products: water, juice, chips, soda, and candy
- Three accepted coin inputs: 5, 10, and 20
- 3-bit product selection for five valid products plus no-selection state
- Input synchronizer/debounce stage for coin, cancel, refill, and the product-select bus
- FSM-based transaction control
- Balance tracking and selected price comparison
- Exact payment and excess change handling
- Insufficient funds detection
- Cancel/refund operation
- Inventory tracking and out-of-stock handling for all products
- Service refill mode
- Directed Verilog testbench with waveform generation
- 26 formal assertions guarded by `FORMAL` for Yosys bounded SAT checking (`seq=80`)
- UART 8N1 transaction logger: emits an ASCII line to a serial terminal after each transaction
- Generic Yosys synthesis script; Xilinx xc7 synthesis targeting Artix-7
- Basys3 FPGA wrapper, XDC constraints, seven-segment display driver, and Vivado TCL flow

## Product Prices

| Product | Select Code | Price |
| --- | --- | --- |
| Water | `3'd1` | 15 |
| Juice | `3'd2` | 25 |
| Chips | `3'd3` | 35 |
| Soda | `3'd4` | 30 |
| Candy | `3'd5` | 40 |

## Main Inputs

| Signal | Description |
| --- | --- |
| `clk` | System clock |
| `rst` | Asynchronous reset |
| `coin_5`, `coin_10`, `coin_20` | Coin insertion inputs |
| `product_select[2:0]` | Product selection |
| `cancel` | Refund request |
| `service_mode` | Enables refill operation |
| `refill` | Restocks all products in service mode |

The coin, cancel, and refill inputs pass through synchronizer/debounce modules before the FSM uses them. Coin, cancel, and refill are consumed as pulses. Product select is synchronized and debounced as a 3-bit bus, then consumed as a stable level because it is usually driven by switches on an FPGA board.

## Main Outputs

| Signal | Description |
| --- | --- |
| `current_balance` | Inserted balance |
| `change_amount` | Returned change or refund amount |
| `dispense_product[2:0]` | Product being dispensed |
| `dispense_valid` | Dispense pulse |
| `insufficient_funds` | Indicates balance is too low |
| `refund_valid` | Refund pulse |
| `out_of_stock` | Selected product is unavailable |
| `transaction_done` | Transaction completion pulse |
| `error` | Invalid input condition |
| `stock_water`, `stock_juice`, `stock_chips`, `stock_soda`, `stock_candy` | Inventory counters |

## FSM States

The controller uses these states:

```text
IDLE
WAIT_COIN
WAIT_SELECT
CHECK_STOCK
CHECK_BALANCE
DISPENSE
RETURN_CHANGE
REFUND
OUT_OF_STOCK
ERROR_STATE
```

Typical purchase flow:

```text
IDLE -> WAIT_COIN -> WAIT_SELECT -> CHECK_STOCK -> CHECK_BALANCE
     -> DISPENSE -> RETURN_CHANGE -> IDLE
```

Cancel/refund flow:

```text
WAIT_COIN or WAIT_SELECT -> REFUND -> IDLE
```

Out-of-stock flow:

```text
CHECK_STOCK -> OUT_OF_STOCK -> REFUND -> IDLE
```

## File Structure

```text
rtl/
  input_conditioner.v
  coin_handler.v
  product_controller.v
  inventory_manager.v
  uart_tx.v
  transaction_logger.v
  vending_machine_top.v
  sevenseg_driver.v
  basys3_vending_top.v

tb/
  vending_machine_tb.v

formal/
  run_formal.ys
  run_cover.ys
  vending.sby

synth/
  run.ys
  run_basys3_yosys.ys

fpga/
  basys3_vending.xdc
  vivado_basys3.tcl
```

## Simulation

Run using Icarus Verilog:

```bash
make sim
```

The testbench writes a waveform file:

```text
sim/waveform.vcd
```

Open it using GTKWave:

```bash
gtkwave sim/waveform.vcd
```

## Synthesis

Run using Yosys:

```bash
make synth
```

For a Basys3-oriented Xilinx 7-series synthesis through Yosys:

```bash
make basys3-yosys
```

This produces Xilinx primitive utilization in `synth/basys3_yosys_report.txt`. It is not a replacement for Vivado implementation timing closure.

## Formal Checks

The top module includes 26 assertions under `ifdef FORMAL`. After running `make formal`, the checked properties should include:

- `balance` stays at or below 250 at all times
- All five stock counters stay within `[0, MAX_STOCK]`
- `dispense_valid` and `refund_valid` are mutually exclusive
- When dispensing, the product ID is in range and that product has non-zero stock
- After a refund (`$past(refund_valid)`), the captured balance was zero
- After any completed transaction (`$past(transaction_done)`), the captured balance was zero
- `dispense_valid` is a single-cycle pulse (never asserted two cycles in a row)
- Stock counters only decrease from a non-zero value

The `$past`-based post-conditions check values from the same clock cycle the signal fired: `$past(x)` at posedge N reads the value registered at posedge N-1, so all three `$past` references in a condition are temporally consistent.

Run the SAT proof (seq=80 bounded model check, covers stripped):

```bash
make formal
```

Cover reachability (`cover(dispense_valid)`, `cover(refund_valid)`, etc.) is kept as separate source annotations. Plain Yosys SAT cannot drive `$cover` cells; `make cover` only runs a compilation and satisfiability check. Full cover-witness checking is provided through SymbiYosys:

```bash
make cover
make sby-cover
```

## UART Transaction Logger

After every completed transaction the `transaction_logger` module serializes a short ASCII line at 115200 8N1 over the `uart_txd` output:

| Event | Format | Example |
| --- | --- | --- |
| Dispense with change | `D:X,C:HH\n` | `D:1,C:0A\n` (product 1, 10 cents change) |
| Refund | `R:HH\n` | `R:14\n` (20 cents refunded) |

`HH` is the change or refund amount in two hex digits. Wire `uart_txd` (Basys3 JA pmod pin V11) to a 3.3 V USB-UART adapter and open a serial terminal at 115200 baud.

The logger is built from two modules: `uart_tx` (a shift-register 8N1 transmitter parameterized by `CLK_DIV = clk_freq / baud_rate`) and `transaction_logger` (a 4-state FSM that captures signals on the one cycle they are valid, assembles the ASCII message, and feeds bytes to `uart_tx` one at a time).

## Basys3 FPGA Target

The project includes a simple Basys3 wrapper:

```text
rtl/basys3_vending_top.v
fpga/basys3_vending.xdc
fpga/vivado_basys3.tcl
```

Suggested demo mapping:

| Board Control | Function |
| --- | --- |
| `sw[2:0]` | Product select |
| `sw[14]` | Reset |
| `sw[15]` | Service mode |
| `btnU` | Insert 5 |
| `btnL` | Insert 10 |
| `btnR` | Insert 20 |
| `btnD` | Cancel |
| `btnC` | Refill |
| LEDs `[2:0]` | Dispensed product ID |
| LEDs `[8:3]` | Status flags (dispense, insufficient funds, refund, out-of-stock, done, error) |
| LEDs `[12:9]` | FSM state (4 bits) |
| LEDs `[15:13]` | Water/juice/chips in stock |
| 7-segment display | Balance and change |
| JA pmod pin 1 (V11) | UART TX — connect to USB-UART adapter |

The seven-segment driver uses shift-add-3 binary-to-BCD conversion instead of `/10` and `%10`. I avoided divider/modulo hardware here because the display only needs small decimal values.

Run Vivado implementation on a machine with Vivado installed:

```bash
make basys3-vivado
```

That flow writes utilization, timing summary, and bitstream outputs under `fpga/` and `vivado_build/`.

## Test Cases Covered

- Reset behavior
- Exact amount purchase
- Extra amount purchase with change
- Fourth and fifth product purchases
- Insufficient funds
- Cancel/refund
- Reset during transaction
- Coins inserted after product selection
- Repeated cancel presses
- Service mode during a partial transaction
- Inventory decrement
- Out-of-stock refund
- Service refill for all five products
- Invalid simultaneous coin input
- Zero-balance WAIT_COIN does not create a false timeout/refund
- Timeout/refund after partial payment with no further activity

## Timeout value note

The core timeout counter is 32-bit. The Basys3 wrapper sets `TIMEOUT_MAX` to `32'd100_000_000`, which is about one second with the 100 MHz board clock. The simulation testbench overrides it with `32'd8` so timeout cases finish quickly in simulation.

## Limitations

- The input conditioner is a simple digital debounce model, not a complete coin-acceptor protocol.
- The controller handles one transaction at a time.
- With zero balance and no product selected, `WAIT_COIN` intentionally waits indefinitely. The timeout starts only after money has been inserted or a selected under-funded transaction is pending.
- Product prices and maximum stock are compile-time parameters.
- Physical coin validation hardware is outside the scope of this RTL project.
- Basys3 constraints and Vivado scripts are included, but timing closure must be run on a Vivado-installed machine.
- Cover witness checking (`cover(dispense_valid)` etc.) requires SymbiYosys; `make cover` only runs a compilation and satisfiability check with plain Yosys, while `make sby-cover` runs the witness-oriented flow.
- Soda and candy stock status are tracked internally but are not shown on Basys3 LEDs. I used the remaining LEDs for status/state debug instead; a second display page would be a reasonable future addition.

