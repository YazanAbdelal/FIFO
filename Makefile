SHELL := /bin/bash

VERILATOR ?= verilator
COVERAGE_TOOL ?= verilator_coverage
UVM_HOME ?= $(HOME)/src/1800.2-2020.3.2/src
UVM_PKG := $(UVM_HOME)/uvm_pkg.sv
TOP := fifo_tb
SIM := obj_dir/V$(TOP)
SOURCES := rtl/fifo.sv tb/fifo_if.sv tb/fifo_uvm_pkg.sv tb/fifo_tb.sv
UVM_TESTNAME ?= fifo_test
COVERAGE_DIR ?= coverage
COVERAGE_FILE ?= $(COVERAGE_DIR)/$(UVM_TESTNAME).cov
JOBS ?= 0

VERILATOR_FLAGS := --binary --timing --timescale 1ns/1ps --assert --coverage --coverage-user --trace --top-module $(TOP) -j $(JOBS) +incdir+$(UVM_HOME) +define+UVM_NO_DPI -Wno-fatal
LINT_FLAGS := --lint-only --timing --timescale 1ns/1ps --assert --coverage --coverage-user --top-module $(TOP) +incdir+$(UVM_HOME) +define+UVM_NO_DPI -Wno-fatal

.PHONY: all run coverage lint clean

all: $(SIM)

$(SIM): $(SOURCES) $(UVM_PKG) Makefile
	@test -f "$(UVM_PKG)" || { printf 'UVM_PKG not found: %s\n' "$(UVM_PKG)" >&2; exit 1; }
	$(VERILATOR) $(VERILATOR_FLAGS) $(UVM_PKG) $(SOURCES)

run: $(SIM)
	@mkdir -p "$(COVERAGE_DIR)"
	"$(SIM)" +UVM_TESTNAME=$(UVM_TESTNAME) +verilator+coverage+file+$(COVERAGE_FILE)

coverage: run
	@mkdir -p "$(COVERAGE_DIR)"
	$(COVERAGE_TOOL) --annotate "$(COVERAGE_DIR)/annotated" "$(COVERAGE_FILE)"
	$(COVERAGE_TOOL) --rank "$(COVERAGE_FILE)" > "$(COVERAGE_DIR)/ranking.txt"

lint:
	@test -f "$(UVM_PKG)" || { printf 'UVM_PKG not found: %s\n' "$(UVM_PKG)" >&2; exit 1; }
	$(VERILATOR) $(LINT_FLAGS) $(UVM_PKG) $(SOURCES)

clean:
	rm -rf obj_dir coverage fifo.vcd
