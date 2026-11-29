`timescale 1ns/1ps

module fifo_tb;
    import uvm_pkg::*;
    import fifo_uvm_pkg::*;

    logic clk;
    fifo_if #(.DATA_WIDTH(8), .DEPTH(8)) fifo_bus(clk);

    fifo dut (
        .clk(clk),
        .reset(fifo_bus.reset),
        .write_en(fifo_bus.write_en),
        .read_en(fifo_bus.read_en),
        .data_in(fifo_bus.data_in),
        .data_out(fifo_bus.data_out),
        .full(fifo_bus.full),
        .empty(fifo_bus.empty)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    initial begin
        uvm_config_db #(virtual fifo_if)::set(null, "*", "vif", fifo_bus);
        run_test();
    end
endmodule
