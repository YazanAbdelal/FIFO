`timescale 1ns/1ps

package fifo_uvm_pkg;
    import uvm_pkg::*;
    `include "uvm_macros.svh"

    class fifo_item extends uvm_sequence_item;
        rand bit do_write;
        rand bit do_read;
        rand bit [7:0] data;
        bit write_accepted;
        bit read_accepted;
        bit [7:0] data_out;
        bit full;
        bit empty;
        bit reset;
        int unsigned occupancy_before;
        int unsigned occupancy_after;
        int unsigned status;

        `uvm_object_utils_begin(fifo_item)
            `uvm_field_int(do_write, UVM_DEFAULT)
            `uvm_field_int(do_read, UVM_DEFAULT)
            `uvm_field_int(data, UVM_DEFAULT)
            `uvm_field_int(write_accepted, UVM_DEFAULT)
            `uvm_field_int(read_accepted, UVM_DEFAULT)
            `uvm_field_int(data_out, UVM_DEFAULT)
            `uvm_field_int(full, UVM_DEFAULT)
            `uvm_field_int(empty, UVM_DEFAULT)
            `uvm_field_int(reset, UVM_DEFAULT)
            `uvm_field_int(occupancy_before, UVM_DEFAULT)
            `uvm_field_int(occupancy_after, UVM_DEFAULT)
            `uvm_field_int(status, UVM_DEFAULT)
        `uvm_object_utils_end

        function new(string name = "fifo_item");
            super.new(name);
        endfunction
    endclass

    class fifo_sequencer extends uvm_sequencer #(fifo_item);
        `uvm_component_utils(fifo_sequencer)

        function new(string name = "fifo_sequencer", uvm_component parent = null);
            super.new(name, parent);
        endfunction
    endclass

    class fifo_driver extends uvm_driver #(fifo_item);
        `uvm_component_utils(fifo_driver)

        virtual fifo_if vif;

        function new(string name = "fifo_driver", uvm_component parent = null);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            if (!uvm_config_db #(virtual fifo_if)::get(this, "", "vif", vif))
                `uvm_fatal("NOVIF", "Virtual interface was not configured")
        endfunction

        task run_phase(uvm_phase phase);
            vif.reset <= 1'b1;
            vif.write_en <= 1'b0;
            vif.read_en <= 1'b0;
            vif.data_in <= '0;
            repeat (3) @(posedge vif.clk);
            vif.reset <= 1'b0;

            forever begin
                seq_item_port.get_next_item(req);
                @(negedge vif.clk);
                vif.write_en <= req.do_write;
                vif.read_en <= req.do_read;
                vif.data_in <= req.data;
                @(posedge vif.clk);
                #1ps;
                vif.write_en <= 1'b0;
                vif.read_en <= 1'b0;
                seq_item_port.item_done();
            end
        endtask
    endclass

    class fifo_monitor extends uvm_monitor;
        `uvm_component_utils(fifo_monitor)

        uvm_analysis_port #(fifo_item) analysis_port;
        virtual fifo_if vif;
        int unsigned occupancy;

        function new(string name = "fifo_monitor", uvm_component parent = null);
            super.new(name, parent);
            analysis_port = new("analysis_port", this);
            occupancy = 0;
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            if (!uvm_config_db #(virtual fifo_if)::get(this, "", "vif", vif))
                `uvm_fatal("NOVIF", "Virtual interface was not configured")
        endfunction

        task run_phase(uvm_phase phase);
            fifo_item observed_item;

            forever begin
                @(posedge vif.clk);
                observed_item = fifo_item::type_id::create("observed_item");
                observed_item.reset = vif.reset;
                observed_item.do_write = vif.write_en;
                observed_item.do_read = vif.read_en;
                observed_item.data = vif.data_in;
                observed_item.data_out = vif.data_out;
                observed_item.full = vif.full;
                observed_item.empty = vif.empty;
                observed_item.occupancy_before = occupancy;
                observed_item.write_accepted = vif.write_en && !vif.full;
                observed_item.read_accepted = vif.read_en && !vif.empty;
                observed_item.status = vif.empty ? 0 : (vif.full ? 2 : 1);
                #1ps;
                observed_item.data_out = vif.data_out;
                if (vif.reset) begin
                    occupancy = 0;
                end else begin
                    if (observed_item.write_accepted)
                        occupancy++;
                    if (observed_item.read_accepted)
                        occupancy--;
                end
                observed_item.occupancy_after = occupancy;
                analysis_port.write(observed_item);
            end
        endtask
    endclass

    class fifo_scoreboard extends uvm_subscriber #(fifo_item);
        `uvm_component_utils(fifo_scoreboard)

        bit [7:0] expected_queue[$];
        int unsigned accepted_writes;
        int unsigned accepted_reads;

        function new(string name = "fifo_scoreboard", uvm_component parent = null);
            super.new(name, parent);
        endfunction

        function void write(fifo_item observed_item);
            bit [7:0] expected_data;

            if (observed_item.reset) begin
                expected_queue.delete();
                return;
            end

            if (observed_item.write_accepted) begin
                expected_queue.push_back(observed_item.data);
                accepted_writes++;
            end

            if (observed_item.read_accepted) begin
                if (expected_queue.size() == 0) begin
                    `uvm_error("SB_EMPTY", "A read was accepted while the scoreboard queue was empty")
                end else begin
                    expected_data = expected_queue.pop_front();
                    accepted_reads++;
                    if (observed_item.data_out !== expected_data)
                        `uvm_error("SB_DATA", $sformatf("Expected 0x%02x, got 0x%02x", expected_data, observed_item.data_out))
                end
            end
        endfunction

        function void check_phase(uvm_phase phase);
            super.check_phase(phase);
            if (expected_queue.size() != 0)
                `uvm_error("SB_REMAINING", $sformatf("FIFO scoreboard has %0d items remaining", expected_queue.size()))
            `uvm_info("SB_SUMMARY", $sformatf("Accepted writes: %0d, accepted reads: %0d", accepted_writes, accepted_reads), UVM_LOW)
        endfunction
    endclass

    class fifo_coverage extends uvm_subscriber #(fifo_item);
        `uvm_component_utils(fifo_coverage)

        int unsigned occupancy_before;
        int unsigned occupancy_after;
        int unsigned status;
        bit write_en;
        bit read_en;
        bit write_accepted;
        bit read_accepted;
        bit [7:0] write_data;
        bit [7:0] read_data;

        covergroup fifo_cg;
            option.per_instance = 1;
            option.name = "fifo_cg";

            cp_occupancy_before: coverpoint occupancy_before {
                bins level_0 = {0};
                bins level_1 = {1};
                bins level_2 = {2};
                bins level_3 = {3};
                bins level_4 = {4};
                bins level_5 = {5};
                bins level_6 = {6};
                bins level_7 = {7};
                bins level_8 = {8};
            }

            cp_occupancy_after: coverpoint occupancy_after {
                bins level_0 = {0};
                bins level_1 = {1};
                bins level_2 = {2};
                bins level_3 = {3};
                bins level_4 = {4};
                bins level_5 = {5};
                bins level_6 = {6};
                bins level_7 = {7};
                bins level_8 = {8};
            }

            cp_status: coverpoint status {
                bins empty = {0};
                bins available = {1};
                bins full = {2};
            }

            cp_write_attempt: coverpoint write_en {
                bins no_write = {0};
                bins write = {1};
            }

            cp_read_attempt: coverpoint read_en {
                bins no_read = {0};
                bins read = {1};
            }

            cp_write_accept: coverpoint write_accepted {
                bins write_blocked = {0};
                bins write_accepted = {1};
            }

            cp_read_accept: coverpoint read_accepted {
                bins read_blocked = {0};
                bins read_accepted = {1};
            }

            cp_write_data: coverpoint write_data iff (write_accepted) {
                bins zero = {8'h00};
                bins maximum = {8'hff};
                bins other = default;
            }

            cp_read_data: coverpoint read_data iff (read_accepted) {
                bins zero = {8'h00};
                bins maximum = {8'hff};
                bins other = default;
            }

            cross_write_read: cross cp_write_accept, cp_read_accept;
        endgroup

        function new(string name = "fifo_coverage", uvm_component parent = null);
            super.new(name, parent);
            fifo_cg = new();
        endfunction

        function void write(fifo_item observed_item);
            if (observed_item.reset)
                return;
            occupancy_before = observed_item.occupancy_before;
            occupancy_after = observed_item.occupancy_after;
            status = observed_item.status;
            write_en = observed_item.do_write;
            read_en = observed_item.do_read;
            write_accepted = observed_item.write_accepted;
            read_accepted = observed_item.read_accepted;
            write_data = observed_item.data;
            read_data = observed_item.data_out;
            fifo_cg.sample();
        endfunction

        function void report_phase(uvm_phase phase);
            `uvm_info("FIFO_COVERAGE", $sformatf("Functional coverage: %.2f%%", fifo_cg.get_inst_coverage()), UVM_LOW)
        endfunction
    endclass

    class fifo_agent extends uvm_agent;
        `uvm_component_utils(fifo_agent)

        fifo_sequencer sequencer;
        fifo_driver driver;
        fifo_monitor monitor;

        function new(string name = "fifo_agent", uvm_component parent = null);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            sequencer = fifo_sequencer::type_id::create("sequencer", this);
            driver = fifo_driver::type_id::create("driver", this);
            monitor = fifo_monitor::type_id::create("monitor", this);
        endfunction

        function void connect_phase(uvm_phase phase);
            super.connect_phase(phase);
            driver.seq_item_port.connect(sequencer.seq_item_export);
        endfunction
    endclass

    class fifo_env extends uvm_env;
        `uvm_component_utils(fifo_env)

        fifo_agent agent;
        fifo_scoreboard scoreboard;
        fifo_coverage coverage;

        function new(string name = "fifo_env", uvm_component parent = null);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            agent = fifo_agent::type_id::create("agent", this);
            scoreboard = fifo_scoreboard::type_id::create("scoreboard", this);
            coverage = fifo_coverage::type_id::create("coverage", this);
        endfunction

        function void connect_phase(uvm_phase phase);
            super.connect_phase(phase);
            agent.monitor.analysis_port.connect(scoreboard.analysis_export);
            agent.monitor.analysis_port.connect(coverage.analysis_export);
        endfunction
    endclass

    class fifo_sequence extends uvm_sequence #(fifo_item);
        `uvm_object_utils(fifo_sequence)

        function new(string name = "fifo_sequence");
            super.new(name);
        endfunction

        task send_item(bit do_write, bit do_read, bit [7:0] data);
            fifo_item item;

            item = fifo_item::type_id::create("item");
            item.do_write = do_write;
            item.do_read = do_read;
            item.data = data;
            start_item(item);
            finish_item(item);
        endtask

        task body();
            send_item(1'b1, 1'b0, 8'h00);
            send_item(1'b1, 1'b0, 8'hff);
            send_item(1'b1, 1'b0, 8'h55);
            send_item(1'b1, 1'b0, 8'haa);
            send_item(1'b1, 1'b0, 8'h01);
            send_item(1'b1, 1'b0, 8'hfe);
            send_item(1'b1, 1'b0, 8'h7f);
            send_item(1'b1, 1'b0, 8'h80);
            send_item(1'b1, 1'b0, 8'h5a);
            send_item(1'b0, 1'b1, 8'h00);
            send_item(1'b1, 1'b1, 8'ha5);
            repeat (7) send_item(1'b0, 1'b1, 8'h00);
            send_item(1'b0, 1'b1, 8'h00);
            send_item(1'b1, 1'b0, 8'hc3);
            send_item(1'b1, 1'b1, 8'h3c);
            send_item(1'b1, 1'b0, 8'h81);
            send_item(1'b0, 1'b1, 8'h00);

            repeat (2000) begin
                send_item($urandom_range(0, 1) == 1, $urandom_range(0, 1) == 1, 8'($urandom));
            end

            repeat (8) send_item(1'b0, 1'b1, 8'h00);
        endtask
    endclass

    class fifo_test extends uvm_test;
        `uvm_component_utils(fifo_test)

        fifo_env env;

        function new(string name = "fifo_test", uvm_component parent = null);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            env = fifo_env::type_id::create("env", this);
        endfunction

        task run_phase(uvm_phase phase);
            fifo_sequence stimulus;

            phase.raise_objection(this);
            stimulus = fifo_sequence::type_id::create("stimulus");
            stimulus.start(env.agent.sequencer);
            phase.drop_objection(this);
        endtask
    endclass
endpackage
