module fifo_tb;

    logic clk;
    logic reset;
    logic write_en;
    logic read_en;
    logic [7:0] data_in;
    logic [7:0] data_out;
    logic full;
    logic empty;

    logic [7:0] expected_queue[$];
    logic [7:0] failed;
    logic [7:0] passed;
    logic [7:0] next;
    logic do_write;
    logic do_read;
    logic [7:0] random_data;

    fifo dut (
        .clk(clk),
        .reset(reset),
        .write_en(write_en),
        .read_en(read_en),
        .data_in(data_in),
        .data_out(data_out),
        .full(full),
        .empty(empty)
    );

    initial clk = 0;
    always #5 clk = ~clk;

    task write(input logic [7:0] data);
        data_in = data;
        expected_queue.push_back(data);
        write_en = 1;
        @(posedge clk);
        write_en = 0;
    endtask

    task read_check();
        read_en = 1;
        @(posedge clk);
        read_en = 0;
        next = expected_queue.pop_front();
        if (data_out !== next) begin
            $error("FAIL: Expected %0d, got %0d", next, data_out);
            failed = failed + 1;
        end else begin
            $display("PASS: Got %0d", data_out);
            passed = passed + 1;
        end
    endtask

    task check_full();
        if (!full) begin
            $error("FAIL: FIFO should be full");
            failed = failed + 1;
        end else begin
            $display("PASS: FIFO is full");
            passed = passed + 1;
        end
    endtask

    task check_empty();
        if (!empty) begin
            $error("FAIL: FIFO should be empty");
            failed = failed + 1;
        end else begin
            $display("PASS: FIFO is empty");
            passed = passed + 1;
        end
    endtask

    task reset_dut();
        reset = 1;
        write_en = 0;
        read_en = 0;
        @(posedge clk);
        reset = 0;
        @(posedge clk);
        expected_queue.delete();
    endtask

    task test_basic();
        $display("=== Test: Basic Write/Read ===");
        write(10);
        write(20);
        write(30);
        read_check();
        read_check();
        read_check();
        check_empty();
    endtask

    task test_full();
        $display("=== Test: FIFO Full ===");
        write(10);
        write(20);
        write(30);
        write(40);
        write(50);
        write(60);
        write(70);
        write(80);
        check_full();
    endtask

    task test_simultaneous();
        $display("=== Test: Simultaneous Read/Write ===");
        expected_queue.delete();
        write(10);
        write(20);
        write(30);
        read_en = 1;
        data_in = 40;
        expected_queue.push_back(40);
        write_en = 1;
        @(posedge clk);
        write_en = 0;
        read_en = 0;
        next = expected_queue.pop_front();
        if (data_out !== next) begin
            $error("FAIL: Expected %0d, got %0d", next, data_out);
            failed = failed + 1;
        end else begin
            $display("PASS: Got %0d", data_out);
            passed = passed + 1;
        end
        read_check();
        read_check();
        read_check();
        check_empty();
    endtask

    task test_randomized();
        $display("=== Test: Randomized ===");
        repeat (5000) begin
            do_write = ($urandom_range(0, 1) == 1);
            do_read = ($urandom_range(0, 1) == 1);

            if (do_write && !full) begin
                random_data = 8'($urandom_range(0, 255));
                data_in = random_data;
                expected_queue.push_back(random_data);
                write_en = 1;
                @(posedge clk);
                write_en = 0;
            end else if (do_read && !empty) begin
                read_en = 1;
                next = expected_queue.pop_front();
                @(posedge clk);
                read_en = 0;
                if (data_out !== next) begin
                    $error("FAIL: Expected %0d, got %0d", next, data_out);
                    failed = failed + 1;
                end else begin
                    $display("PASS: Got %0d", data_out);
                    passed = passed + 1;
                end
            end else begin
                @(posedge clk);
            end
        end
    endtask

    // --------------------------
    // EDGE CASE TESTS
    // --------------------------

    task test_reset_mid_operation();
        $display("=== Test: Reset Mid-Operation ===");
        write(10);
        write(20);
        write(30);
        // FIFO has 3 items, now reset
        reset = 1;
        @(posedge clk);
        reset = 0;
        @(posedge clk);
        expected_queue.delete();
        check_empty();
        write(42);
        read_check();
        check_empty();
    endtask

    task test_all_zeros();
        $display("=== Test: All Zeros ===");
        write(8'h00);
        read_check();
        check_empty();
    endtask

    task test_all_ones();
        $display("=== Test: All Ones ===");
        write(8'hFF);
        read_check();
        check_empty();
    endtask

    task test_back_to_back_writes_until_full();
        $display("=== Test: Back-to-Back Writes Until Full ===");
        expected_queue.delete();
        repeat (8) begin
            write(8'hAA);
        end
        check_full();
        // Try to write one more
        data_in = 8'h55;
        write_en = 1;
        @(posedge clk);
        write_en = 0;
        if (full) begin
            $display("PASS: FIFO still full after extra write");
            passed = passed + 1;
        end else begin
            $error("FAIL: FIFO should still be full");
            failed = failed + 1;
        end
        // Read back all 8 items and verify they're 0xAA
        repeat (8) read_check();
        check_empty();
    endtask

    task test_back_to_back_reads_until_empty();
        $display("=== Test: Back-to-Back Reads Until Empty ===");
        expected_queue.delete();
        repeat (8) begin
            write(8'hBB);
        end
        check_full();
        repeat (8) begin
            read_check();
        end
        check_empty();
        // Try to read one more
        read_en = 1;
        @(posedge clk);
        read_en = 0;
        if (empty) begin
            $display("PASS: FIFO still empty after extra read");
            passed = passed + 1;
        end else begin
            $error("FAIL: FIFO should still be empty");
            failed = failed + 1;
        end
    endtask

    task test_write_while_full();
        $display("=== Test: Write While Full ===");
        expected_queue.delete();
        repeat (8) begin
            write(8'hCC);
        end
        check_full();
        // Try to write 0xDD while full
        data_in = 8'hDD;
        write_en = 1;
        @(posedge clk);
        write_en = 0;
        if (full) begin
            $display("PASS: FIFO still full after write-while-full");
            passed = passed + 1;
        end else begin
            $error("FAIL: FIFO should still be full");
            failed = failed + 1;
        end
        // Read back and verify all are 0xCC, not 0xDD
        repeat (8) read_check();
        check_empty();
    endtask

    task test_read_while_empty();
        $display("=== Test: Read While Empty ===");
        expected_queue.delete();
        check_empty();
        // Try to read while empty
        read_en = 1;
        @(posedge clk);
        read_en = 0;
        if (empty) begin
            $display("PASS: FIFO still empty after read-while-empty");
            passed = passed + 1;
        end else begin
            $error("FAIL: FIFO should still be empty");
            failed = failed + 1;
        end
    endtask

    initial begin
        $dumpfile("fifo.vcd");
        $dumpvars;

        reset_dut();
        test_basic();
        reset_dut();
        test_full();
        reset_dut();
        test_simultaneous();
        reset_dut();
        test_randomized();
        reset_dut();
        test_reset_mid_operation();
        reset_dut();
        test_all_zeros();
        reset_dut();
        test_all_ones();
        reset_dut();
        test_back_to_back_writes_until_full();
        reset_dut();
        test_back_to_back_reads_until_empty();
        reset_dut();
        test_write_while_full();
        reset_dut();
        test_read_while_empty();

        $display("========== SUMMARY ==========");
        $display("PASSED: %0d", passed);
        $display("FAILED: %0d", failed);
        if (failed == 0) $display("ALL TESTS PASSED");
        else $display("SOME TESTS FAILED");
        $finish;
    end

endmodule
