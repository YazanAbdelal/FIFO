# FIFO

UVM-based verification testbench for the parameterized FIFO in `rtl/fifo.sv`.

## Requirements

- Verilator 5.052 or later
- Accellera UVM 2020-3.2 source tree (the directory containing `uvm_pkg.sv`; not vendored in this repository)
- GNU Make and a C++ compiler

## Configuration

Set `UVM_HOME` to the directory containing UVM's `uvm_pkg.sv`, for example:

```bash
export UVM_HOME=/path/to/uvm/src
```

The Makefile defaults to `$(HOME)/src/1800.2-2020.3.2/src`, and uses `verilator` and `verilator_coverage` from `PATH`. Any of these can be overridden without editing files:

```bash
make UVM_HOME=/path/to/uvm/src \
     VERILATOR=/path/to/verilator \
     COVERAGE_TOOL=/path/to/verilator_coverage \
     run
```

## Targets

```bash
make lint
make all
make run
make coverage
make clean
```

`make run` uses `UVM_TESTNAME=fifo_test` by default; `fifo_test` is currently the only registered test. Set `UVM_TESTNAME` to select a different test if one is added later.

`make coverage` writes the Verilator database and reports under `coverage/`, including the annotated source and ranking report. Build outputs are written to `obj_dir/` and VCD waveforms to `*.vcd`; all of these artifacts are gitignored.

## Verified behavior

The `fifo_test` test completes with 939 accepted writes, 939 accepted reads, zero UVM errors or fatals, and 100% functional covergroup coverage. Verilator reports 100% toggle coverage; line and branch percentages include generated UVM code and are not used as the pass criterion.

Verilator and UVM may emit nonfatal width, DPI, and name-check warnings. The testbench uses `get_inst_coverage()` because Verilator 5.052 does not implement the type-level `get_coverage()` result.

## Structure

- `rtl/fifo.sv`: FIFO RTL and SVA assertions
- `tb/fifo_if.sv`: DUT interface
- `tb/fifo_uvm_pkg.sv`: driver, monitor, scoreboard, sequence, and coverage
- `tb/fifo_tb.sv`: clock, DUT, virtual-interface configuration, and UVM test entry point
- `Makefile`: lint, build, simulation, and coverage targets
