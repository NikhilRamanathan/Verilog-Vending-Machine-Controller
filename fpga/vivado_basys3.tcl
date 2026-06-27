create_project vending_machine_basys3 ./vivado_build -part xc7a35tcpg236-1 -force
add_files {
    rtl/input_conditioner.v
    rtl/coin_handler.v
    rtl/product_controller.v
    rtl/inventory_manager.v
    rtl/vending_machine_top.v
    rtl/sevenseg_driver.v
    rtl/basys3_vending_top.v
}
add_files -fileset constrs_1 fpga/basys3_vending.xdc
set_property top basys3_vending_top [current_fileset]
update_compile_order -fileset sources_1
launch_runs synth_1 -jobs 4
wait_on_run synth_1
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
open_run impl_1
report_utilization -file fpga/basys3_utilization.rpt
report_timing_summary -file fpga/basys3_timing_summary.rpt
write_bitstream -force fpga/vending_machine_basys3.bit
