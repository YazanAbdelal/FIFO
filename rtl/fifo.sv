module fifo #(
    parameter int DATA_WIDTH = 8,
    parameter int DEPTH = 8
) (
    input logic clk,
    input logic reset,

    input logic write_en, // enable write
    input logic read_en, // enable read

    input logic [DATA_WIDTH-1:0] data_in,
    output logic [DATA_WIDTH-1:0] data_out,

    output logic full,
    output logic empty
);

    logic [DATA_WIDTH-1:0] memory [DEPTH-1:0];

    logic [$clog2(DEPTH)-1:0] write_ptr;
    logic [$clog2(DEPTH)-1:0] read_ptr;

    localparam CNT_W = $clog2(DEPTH) + 1;
    logic [CNT_W-1:0] count;

    always_ff @( posedge clk ) begin
        if (reset) begin
            write_ptr <= 0;
            read_ptr <= 0;
            count <= 0;
            data_out <= '0;
        end
        else begin
            
            if (write_en && !full) begin
                memory[write_ptr] <= data_in;
                write_ptr <= write_ptr + 1;
            end

            if (read_en && !empty) begin
                data_out <= memory[read_ptr];
                read_ptr <= read_ptr + 1;
            end

            case ({write_en && !full, read_en && !empty})
                2'b10: count <= count + 1;
                2'b01: count <= count - 1;
                default: count <= count;
            endcase
        end
    end

    assign empty = (count == '0);
    assign full = (count == CNT_W'(DEPTH));

    // SVA Assertions
    // this property checks that when empty is set to 1, the count is 0.
    // we disable it when reset = 1 because the effect of the reset does not necessarily happen immediately.
    property p_empty_implies_count_zero;
        @(posedge clk) disable iff (reset) empty |-> count == '0; // |-> means if-then.
    endproperty
    assert property (p_empty_implies_count_zero)
        else $error("ASSERTION FAILED: empty but count != 0");

    // this property checks that when full is set to 1, the count is equal to the depth.
    property p_full_implies_count_depth;
        @(posedge clk) disable iff (reset) full |-> count == CNT_W'(DEPTH);
    endproperty
    assert property (p_full_implies_count_depth)
        else $error("ASSERTION FAILED: full but count != DEPTH");
    
endmodule
