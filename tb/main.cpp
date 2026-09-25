#include "Vfifo_tb.h"
#include "Vfifo_tb___024root.h"
#include "verilated.h"

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    Verilated::traceEverOn(true);
    Vfifo_tb top("TOP");
    for (int i = 0; i < 50000 && !Verilated::gotFinish(); i++) {
        top.eval();
        top.rootp->fifo_tb__DOT__clk = 0;
        top.eval();
        top.rootp->fifo_tb__DOT__clk = 1;
        top.eval();
    }
    return 0;
}
