`timescale 1ns/1ps

interface fifo_if #(
    parameter int DATA_WIDTH = 8,
    parameter int DEPTH = 8
) (
    input logic clk
);
    logic reset;
    logic write_en;
    logic read_en;
    logic [DATA_WIDTH-1:0] data_in;
    logic [DATA_WIDTH-1:0] data_out;
    logic full;
    logic empty;

    modport dut (
        input clk,
        input reset,
        input write_en,
        input read_en,
        input data_in,
        output data_out,
        output full,
        output empty
    );

    modport tb (
        input clk,
        input data_out,
        input full,
        input empty,
        inout reset,
        inout write_en,
        inout read_en,
        inout data_in
    );
endinterface
