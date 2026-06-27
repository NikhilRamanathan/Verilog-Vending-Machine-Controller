# Outputs

This directory is intentionally kept for generated reports and logs.
Regenerate outputs locally after installing Icarus Verilog/Yosys/Vivado as needed:

```bash
make sim
make synth
make formal
make cover
make basys3-yosys
```

Do not rely on stale reports after RTL changes.
