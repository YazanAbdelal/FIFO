.PHONY: all run clean wave stats

SIM = obj_dir/Vfifo_tb
TOP = fifo_tb
RTL_FILES = rtl/fifo.sv tb/fifo_tb.sv tb/main.cpp
VERILATOR_FLAGS = --cc --exe --coverage --assert --timing --trace --top-module $(TOP)

all: $(SIM)

$(SIM): $(RTL_FILES)
	verilator $(VERILATOR_FLAGS) $(RTL_FILES)
	make -C obj_dir -f Vfifo_tb.mk

run: all
	./$(SIM)

clean:
	rm -rf obj_dir

wave: run
	./$(SIM) +vcd

stats:
	./$(SIM) --trace --trace-depth 5
