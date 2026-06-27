# Regenerating reports

This source package does not include generated reports because the RTL was changed after the earlier report files were produced. Regenerate them locally before submitting or pushing the project:

```bash
make sim
make synth
make formal
make cover
make basys3-yosys
```

If SymbiYosys is installed, run cover-witness checking with:

```bash
make sby-cover
```

The generated files will be written back to `synth/` and `formal/` by the Makefile. Keep the real logs from your own run instead of copying old output from another revision.
