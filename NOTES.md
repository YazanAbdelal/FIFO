# UVM FIFO Testbench Explanation

## Purpose

This testbench verifies the FIFO design in `rtl/fifo.sv`. The FIFO RTL is the **design under test** (DUT). The UVM code generates inputs, observes the FIFO outputs, checks the results, and measures functional coverage.

The main testbench flow is:

```text
fifo_sequence
      |
      v
fifo_sequencer
      |
      v
fifo_driver ---------> FIFO DUT
                              |
                              v
                        fifo_monitor
                              |
                +-------------+-------------+
                |                           |
                v                           v
         fifo_scoreboard              fifo_coverage
```

The files involved are:

| File | Role |
|---|---|
| `rtl/fifo.sv` | Existing FIFO RTL under test |
| `tb/fifo_if.sv` | Interface containing the FIFO signals |
| `tb/fifo_uvm_pkg.sv` | UVM transaction, driver, monitor, scoreboard, coverage, sequence, environment, and test |
| `tb/fifo_tb.sv` | Top-level clock, DUT, virtual-interface setup, and UVM entry point |
| `Makefile` | Verilator build, lint, simulation, and coverage targets |
| `README.md` | Setup and usage summary |

The old `tb/main.cpp` is not part of the current UVM build. The new build uses Verilator's `--binary` mode, which generates its own simulation executable.

---

## 1. Basic UVM concepts

### DUT

DUT means **Design Under Test**. In this project, the DUT is instantiated at `tb/fifo_tb.sv:10` as:

```systemverilog
fifo dut (...);
```

The DUT is the actual FIFO implementation in `rtl/fifo.sv`.

### Testbench

A testbench is verification code that:

1. drives inputs into the DUT,
2. observes outputs from the DUT,
3. predicts what the outputs should be,
4. compares expected and actual results,
5. records which situations were tested.

### Transaction

A transaction is one piece of verification information. In this testbench, a transaction can describe one operation such as:

- write one byte,
- read one byte,
- write and read at the same time,
- whether the write or read was accepted,
- what data was observed.

The transaction class is `fifo_item` at `tb/fifo_uvm_pkg.sv:7`.

### Component

A UVM component is a class that occupies a position in the UVM hierarchy. Examples include:

- `fifo_driver`
- `fifo_monitor`
- `fifo_scoreboard`
- `fifo_env`
- `fifo_test`

Components have a name and usually a parent component.

### UVM phases

UVM organizes simulation work into phases:

```text
build_phase
connect_phase
run_phase
check_phase
report_phase
```

Their general purposes are:

- `build_phase`: create objects,
- `connect_phase`: connect objects,
- `run_phase`: perform time-consuming simulation activity,
- `check_phase`: perform final checks,
- `report_phase`: print summaries and coverage results.

---

## 2. The FIFO interface

The interface is defined in `tb/fifo_if.sv`.

### Interface declaration

At `tb/fifo_if.sv:3`:

```systemverilog
interface fifo_if #(
    parameter int DATA_WIDTH = 8,
    parameter int DEPTH = 8
) (
    input logic clk
);
```

The interface groups all signals that connect the testbench and DUT.

The parameters define the FIFO configuration:

- `DATA_WIDTH = 8`: each data item is 8 bits,
- `DEPTH = 8`: the FIFO has eight storage locations.

The clock is an input to the interface because the testbench generates it.

### Interface signals

The signals at `tb/fifo_if.sv:9` are:

```systemverilog
logic reset;
logic write_en;
logic read_en;
logic [DATA_WIDTH-1:0] data_in;
logic [DATA_WIDTH-1:0] data_out;
logic full;
logic empty;
```

| Signal | Meaning |
|---|---|
| `reset` | Resets the FIFO |
| `write_en` | Requests a write |
| `read_en` | Requests a read |
| `data_in` | Data presented to the FIFO for writing |
| `data_out` | Data returned by the FIFO for reading |
| `full` | The FIFO cannot accept another write |
| `empty` | The FIFO has no data to read |

The RTL uses the same signals. For example, a write is accepted at `rtl/fifo.sv:35` only when `write_en && !full`, and a read is accepted at `rtl/fifo.sv:40` only when `read_en && !empty`.

### Modports

The modports at `tb/fifo_if.sv:17` and `tb/fifo_if.sv:28` document signal directions from different viewpoints.

The DUT modport says:

```systemverilog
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
```

From the DUT's perspective, the control signals and input data are inputs, while the output data and status flags are outputs.

The testbench modport says:

```systemverilog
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
```

The testbench drives the request signals and observes the DUT outputs. The current top-level connections do not explicitly select these modport names, but the modports describe the intended directions.

---

## 3. The UVM transaction: `fifo_item`

The transaction is defined at `tb/fifo_uvm_pkg.sv:7`.

```systemverilog
class fifo_item extends uvm_sequence_item;
```

`fifo_item` extends `uvm_sequence_item`, which is the UVM base class for transactions.

### Stimulus fields

At `tb/fifo_uvm_pkg.sv:8`:

```systemverilog
rand bit do_write;
rand bit do_read;
rand bit [7:0] data;
```

These fields describe the requested operation:

- `do_write`: request a write,
- `do_read`: request a read,
- `data`: byte to write.

`rand` means that the fields can participate in UVM randomization. The current sequence uses directed assignments and `$urandom`, but the class is structured so that constrained randomization could be added later.

`bit` is a two-state type. It represents `0` or `1`. `logic` is a four-state type and can also represent unknown values such as `X`.

### Observed fields

At `tb/fifo_uvm_pkg.sv:11`:

```systemverilog
bit write_accepted;
bit read_accepted;
bit [7:0] data_out;
bit full;
bit empty;
bit reset;
int unsigned occupancy_before;
int unsigned occupancy_after;
int unsigned status;
```

These fields are populated by the monitor after observing the DUT.

For example:

- `write_accepted` is true only if a write was requested while the FIFO was not full,
- `read_accepted` is true only if a read was requested while the FIFO was not empty,
- `data_out` is the value observed after a read,
- `full` and `empty` are the observed FIFO status flags,
- `occupancy_before` and `occupancy_after` describe the monitor's software occupancy model.

The same class is used for both sequence requests and monitor observations. This is common in a small testbench. Larger projects sometimes use separate request and response transaction classes.

### UVM field macros

At `tb/fifo_uvm_pkg.sv:21`:

```systemverilog
`uvm_object_utils_begin(fifo_item)
    `uvm_field_int(do_write, UVM_DEFAULT)
    ...
`uvm_object_utils_end
```

These macros register the class with the UVM factory and provide field automation.

The field macros help UVM perform operations such as:

- printing,
- copying,
- comparing,
- reporting,
- randomization,
- field-level automation.

For example:

```systemverilog
`uvm_field_int(data, UVM_DEFAULT)
```

tells UVM that `data` is an integer-like field.

### Constructor

At `tb/fifo_uvm_pkg.sv:36`:

```systemverilog
function new(string name = "fifo_item");
    super.new(name);
endfunction
```

Every UVM object has a name. The constructor passes the name to the base UVM object.

---

## 4. The sequencer

The sequencer is defined at `tb/fifo_uvm_pkg.sv:41`:

```systemverilog
class fifo_sequencer extends uvm_sequencer #(fifo_item);
```

The parameter `#(fifo_item)` says that this sequencer carries `fifo_item` transactions.

A sequencer does not directly drive the DUT. It is a transaction channel:

```text
fifo_sequence -> fifo_sequencer -> fifo_driver
```

The sequence creates transactions. The driver receives them and converts them into signal activity.

---

## 5. The driver

The driver is defined at `tb/fifo_uvm_pkg.sv:49`:

```systemverilog
class fifo_driver extends uvm_driver #(fifo_item);
```

The driver converts abstract transactions into actual FIFO input signals.

It contains a virtual interface at `tb/fifo_uvm_pkg.sv:52`:

```systemverilog
virtual fifo_if vif;
```

A virtual interface is a reference to the interface instance created in the top module. It is not a second copy of the interface.

### Getting the interface

At `tb/fifo_uvm_pkg.sv:58`:

```systemverilog
if (!uvm_config_db #(virtual fifo_if)::get(this, "", "vif", vif))
    `uvm_fatal("NOVIF", "Virtual interface was not configured")
```

The top-level testbench stores the interface in the UVM configuration database. The driver retrieves it during `build_phase`.

The `""` context and path mean the lookup is local to the component hierarchy. The key is `"vif"`.

If the interface is not found, `uvm_fatal` stops the simulation and identifies the configuration problem.

### Initializing and resetting the FIFO

At `tb/fifo_uvm_pkg.sv:65`:

```systemverilog
vif.reset <= 1'b1;
vif.write_en <= 1'b0;
vif.read_en <= 1'b0;
vif.data_in <= '0;
```

The driver initializes the interface:

- asserts reset,
- disables write requests,
- disables read requests,
- sets input data to zero.

It waits for three rising edges:

```systemverilog
repeat (3) @(posedge vif.clk);
```

Then deasserts reset:

```systemverilog
vif.reset <= 1'b0;
```

This gives the DUT time to initialize before normal operations begin.

### Receiving a transaction

At `tb/fifo_uvm_pkg.sv:72`:

```systemverilog
forever begin
    seq_item_port.get_next_item(req);
```

`get_next_item()` waits for the sequencer to provide a transaction.

`req` is inherited from `uvm_driver #(fifo_item)`. It is the request object supplied by the sequence.

### Driving the DUT

At `tb/fifo_uvm_pkg.sv:74`:

```systemverilog
@(negedge vif.clk);
vif.write_en <= req.do_write;
vif.read_en <= req.do_read;
vif.data_in <= req.data;
```

The driver waits for the falling edge before changing inputs. This gives the values time to become stable before the next rising edge, when the DUT samples them.

At the rising edge:

```systemverilog
@(posedge vif.clk);
```

the DUT processes the operation.

After a small delay:

```systemverilog
#1ps;
vif.write_en <= 1'b0;
vif.read_en <= 1'b0;
```

the driver removes the request.

Finally:

```systemverilog
seq_item_port.item_done();
```

tells the sequencer that the transaction is complete.

---

## 6. The monitor

The monitor is defined at `tb/fifo_uvm_pkg.sv:87`.

The monitor watches the DUT pins. It does not decide what stimulus to send. Instead, it reports what happened.

It contains an analysis port at `tb/fifo_uvm_pkg.sv:90`:

```systemverilog
uvm_analysis_port #(fifo_item) analysis_port;
```

The analysis port broadcasts observed transactions to the scoreboard and coverage collector.

### Occupancy model

At `tb/fifo_uvm_pkg.sv:92`:

```systemverilog
int unsigned occupancy;
```

This is a software model of how many items are currently in the FIFO.

It is calculated by observing accepted operations. It is not an output signal from the DUT.

### Capturing an operation

The monitor waits for every rising clock edge:

```systemverilog
@(posedge vif.clk);
```

It creates a new transaction:

```systemverilog
observed_item = fifo_item::type_id::create("observed_item");
```

`type_id::create()` is the UVM factory method for creating registered objects.

The monitor copies the interface values at `tb/fifo_uvm_pkg.sv:112`:

```systemverilog
observed_item.reset = vif.reset;
observed_item.do_write = vif.write_en;
observed_item.do_read = vif.read_en;
observed_item.data = vif.data_in;
observed_item.data_out = vif.data_out;
observed_item.full = vif.full;
observed_item.empty = vif.empty;
```

### Determining accepted operations

At `tb/fifo_uvm_pkg.sv:120`:

```systemverilog
observed_item.write_accepted = vif.write_en && !vif.full;
observed_item.read_accepted = vif.read_en && !vif.empty;
```

A write is accepted only when both conditions are true:

```text
write request is high
FIFO is not full
```

A read is accepted only when both conditions are true:

```text
read request is high
FIFO is not empty
```

This matches the RTL implementation.

### Status encoding

At `tb/fifo_uvm_pkg.sv:122`:

```systemverilog
observed_item.status = vif.empty ? 0 : (vif.full ? 2 : 1);
```

The encoding is:

| Value | Meaning |
|---:|---|
| `0` | Empty |
| `1` | Available |
| `2` | Full |

### Capturing nonblocking output updates

The FIFO RTL uses nonblocking assignments in its clocked block. The monitor waits a small amount of time:

```systemverilog
#1ps;
observed_item.data_out = vif.data_out;
```

This gives the RTL's `data_out` update time to become visible before the monitor publishes the transaction.

The monitor then updates its occupancy model:

```systemverilog
if (vif.reset) begin
    occupancy = 0;
end else begin
    if (observed_item.write_accepted)
        occupancy++;
    if (observed_item.read_accepted)
        occupancy--;
end
```

The observed transaction is sent to subscribers at `tb/fifo_uvm_pkg.sv:134`:

```systemverilog
analysis_port.write(observed_item);
```

---

## 7. The scoreboard

The scoreboard is defined at `tb/fifo_uvm_pkg.sv:139`.

A scoreboard predicts the expected behavior and compares that prediction with what the DUT produced.

### Expected FIFO queue

At `tb/fifo_uvm_pkg.sv:142`:

```systemverilog
bit [7:0] expected_queue[$];
```

The `$` suffix makes this a dynamic queue.

The oldest expected data is at the front:

```text
[oldest, ..., newest]
```

For example:

```text
write 0x11  -> [11]
write 0x22  -> [11, 22]
read       -> expects 11
             queue becomes [22]
```

### The subscriber callback

The scoreboard extends `uvm_subscriber`, so UVM calls its `write()` function whenever the monitor publishes a transaction.

At `tb/fifo_uvm_pkg.sv:150`:

```systemverilog
function void write(fifo_item observed_item);
```

### Reset handling

At `tb/fifo_uvm_pkg.sv:153`:

```systemverilog
if (observed_item.reset) begin
    expected_queue.delete();
    return;
end
```

Reset clears the expected queue because the contents of the physical FIFO are no longer valid.

### Accepted write

At `tb/fifo_uvm_pkg.sv:158`:

```systemverilog
if (observed_item.write_accepted) begin
    expected_queue.push_back(observed_item.data);
    accepted_writes++;
end
```

Only accepted writes enter the expected queue. A write attempted while the FIFO is full must not change the expected contents.

### Accepted read

At `tb/fifo_uvm_pkg.sv:163`:

```systemverilog
if (observed_item.read_accepted) begin
```

The oldest expected data is removed:

```systemverilog
expected_data = expected_queue.pop_front();
```

The scoreboard then compares it with the observed output:

```systemverilog
if (observed_item.data_out !== expected_data)
    `uvm_error("SB_DATA", ...)
```

The `!==` operator performs a four-state comparison. It also detects `X` or `Z`, unlike the normal `!=` operator.

If an unexpected read is accepted from an empty model, the scoreboard reports an `SB_EMPTY` error.

### Simultaneous read/write behavior

If both operations are accepted, the scoreboard:

1. pushes the new write into the queue,
2. pops the old read from the queue.

That models standard FIFO behavior: a simultaneous read returns the old item while the new item remains for a later read.

### End-of-test checks

At `tb/fifo_uvm_pkg.sv:175`:

```systemverilog
function void check_phase(uvm_phase phase);
```

The scoreboard checks that no expected data remains:

```systemverilog
if (expected_queue.size() != 0)
    `uvm_error("SB_REMAINING", ...)
```

It prints a summary at `tb/fifo_uvm_pkg.sv:179`:

```systemverilog
`uvm_info("SB_SUMMARY", ...)
```

This produces output such as:

```text
Accepted writes: 939, accepted reads: 939
```

---

## 8. Functional coverage

The coverage component is defined at `tb/fifo_uvm_pkg.sv:183`.

Coverage answers:

```text
What types of FIFO situations did the test exercise?
```

This is different from scoreboard checking:

```text
Was the output correct?
```

### Coverage sample variables

At `tb/fifo_uvm_pkg.sv:186`:

```systemverilog
int unsigned occupancy_before;
int unsigned occupancy_after;
int unsigned status;
bit write_en;
bit read_en;
bit write_accepted;
bit read_accepted;
bit [7:0] write_data;
bit [7:0] read_data;
```

These values are copied from each observed transaction and then sampled by the covergroup.

### Covergroup

At `tb/fifo_uvm_pkg.sv:196`:

```systemverilog
covergroup fifo_cg;
```

The covergroup name is `fifo_cg`.

At `tb/fifo_uvm_pkg.sv:197`:

```systemverilog
option.per_instance = 1;
```

This requests per-instance coverage.

At `tb/fifo_uvm_pkg.sv:198`:

```systemverilog
option.name = "fifo_cg";
```

This gives the coverage instance a readable name in reports.

### Occupancy coverage

The first coverpoint is at `tb/fifo_uvm_pkg.sv:200`:

```systemverilog
cp_occupancy_before: coverpoint occupancy_before {
    bins level_0 = {0};
    bins level_1 = {1};
    ...
    bins level_8 = {8};
}
```

It records the FIFO occupancy before an operation.

The second coverpoint at `tb/fifo_uvm_pkg.sv:212` records occupancy after the operation.

Together, these coverpoints have 18 bins for levels zero through eight.

### Status coverage

At `tb/fifo_uvm_pkg.sv:224`:

```systemverilog
cp_status: coverpoint status {
    bins empty = {0};
    bins available = {1};
    bins full = {2};
}
```

This records whether the FIFO was empty, available, or full.

### Request and acceptance coverage

At `tb/fifo_uvm_pkg.sv:230` and `tb/fifo_uvm_pkg.sv:235`:

```systemverilog
cp_write_attempt: coverpoint write_en
cp_read_attempt: coverpoint read_en
```

These record whether a write or read was requested.

At `tb/fifo_uvm_pkg.sv:240` and `tb/fifo_uvm_pkg.sv:245`:

```systemverilog
cp_write_accept: coverpoint write_accepted
cp_read_accept: coverpoint read_accepted
```

These distinguish attempted operations from operations the FIFO actually accepted.

### Data coverage

At `tb/fifo_uvm_pkg.sv:250`:

```systemverilog
cp_write_data: coverpoint write_data iff (write_accepted) {
    bins zero = {8'h00};
    bins maximum = {8'hff};
    bins other = default;
}
```

The `iff (write_accepted)` condition means this coverpoint samples only when a write was accepted.

It has three bins:

- zero,
- maximum,
- any other value.

The read-data coverpoint at `tb/fifo_uvm_pkg.sv:256` has the same structure.

### Cross coverage

At `tb/fifo_uvm_pkg.sv:262`:

```systemverilog
cross_write_read: cross cp_write_accept, cp_read_accept;
```

This records combinations of accepted write and read operations:

1. neither accepted,
2. write accepted only,
3. read accepted only,
4. both accepted.

The total number of covergroup bins is:

```text
9 + 9 + 3 + 2 + 2 + 2 + 2 + 3 + 3 + 4 = 39
```

That is why the verified report shows `39/39`.

### Sampling and reporting

At `tb/fifo_uvm_pkg.sv:270`:

```systemverilog
function void write(fifo_item observed_item);
```

The coverage component copies the transaction values and calls:

```systemverilog
fifo_cg.sample();
```

Reset transactions are skipped at `tb/fifo_uvm_pkg.sv:271`.

At `tb/fifo_uvm_pkg.sv:285`:

```systemverilog
function void report_phase(uvm_phase phase);
```

the coverage percentage is printed using:

```systemverilog
fifo_cg.get_inst_coverage()
```

`get_inst_coverage()` is used because Verilator 5.052 does not provide a useful type-level result for `get_coverage()`.

---

## 9. The agent

The agent is defined at `tb/fifo_uvm_pkg.sv:290`.

An agent groups the components that verify one interface:

```systemverilog
fifo_sequencer sequencer;
fifo_driver driver;
fifo_monitor monitor;
```

They are created in `build_phase` at `tb/fifo_uvm_pkg.sv:301`.

The driver and sequencer are connected at `tb/fifo_uvm_pkg.sv:308`:

```systemverilog
driver.seq_item_port.connect(sequencer.seq_item_export);
```

This enables the path:

```text
fifo_sequence -> fifo_sequencer -> fifo_driver
```

---

## 10. The environment

The environment is defined at `tb/fifo_uvm_pkg.sv:314`.

It contains:

```systemverilog
fifo_agent agent;
fifo_scoreboard scoreboard;
fifo_coverage coverage;
```

The objects are created at `tb/fifo_uvm_pkg.sv:325`.

The monitor output is connected to both subscribers at `tb/fifo_uvm_pkg.sv:332`:

```systemverilog
agent.monitor.analysis_port.connect(scoreboard.analysis_export);
agent.monitor.analysis_port.connect(coverage.analysis_export);
```

The UVM hierarchy is approximately:

```text
uvm_test_top
└── env
    ├── agent
    │   ├── sequencer
    │   ├── driver
    │   └── monitor
    ├── scoreboard
    └── coverage
```

---

## 11. The sequence

The sequence is defined at `tb/fifo_uvm_pkg.sv:339`:

```systemverilog
class fifo_sequence extends uvm_sequence #(fifo_item);
```

A sequence describes reusable stimulus.

### Sending one item

At `tb/fifo_uvm_pkg.sv:346`:

```systemverilog
task send_item(bit do_write, bit do_read, bit [7:0] data);
```

A new transaction is created:

```systemverilog
item = fifo_item::type_id::create("item");
```

The request fields are filled:

```systemverilog
item.do_write = do_write;
item.do_read = do_read;
item.data = data;
```

Then the item is sent through the UVM sequence mechanism:

```systemverilog
start_item(item);
finish_item(item);
```

### Directed stimulus

The beginning of `body()` at `tb/fifo_uvm_pkg.sv:357` sends directed writes:

```systemverilog
send_item(1'b1, 1'b0, 8'h00);
send_item(1'b1, 1'b0, 8'hff);
...
```

The FIFO depth is eight, but nine writes are attempted. Therefore, the ninth write is attempted while the FIFO is full. This intentionally exercises the blocked-write behavior.

The sequence then performs:

- a read,
- a simultaneous write and read,
- reads to drain the FIFO,
- additional directed write/read operations,
- more reads to finish the test cleanly.

The simultaneous operation at `tb/fifo_uvm_pkg.sv:368` is important:

```systemverilog
send_item(1'b1, 1'b1, 8'ha5);
```

The scoreboard models this as a new write entering the back of the queue while the oldest item leaves through the read.

### Random stimulus

At `tb/fifo_uvm_pkg.sv:376`:

```systemverilog
repeat (2000) begin
    send_item($urandom_range(0, 1) == 1,
              $urandom_range(0, 1) == 1,
              8'($urandom));
end
```

This sends 2,000 pseudo-random operations.

Each operation randomly selects the direction of the write and read requests, and the data is an 8-bit random value.

The cast:

```systemverilog
8'($urandom)
```

keeps the result at 8 bits.

The final eight reads at `tb/fifo_uvm_pkg.sv:380` drain any remaining FIFO contents.

This is simpler than a fully constraint-based UVM random test. It is useful for this compact example, although a larger project would normally use explicit constraints, seeds, and reusable virtual sequences.

---

## 12. The test class

The test is defined at `tb/fifo_uvm_pkg.sv:384`:

```systemverilog
class fifo_test extends uvm_test;
```

This is the root test class.

It creates the environment at `tb/fifo_uvm_pkg.sv:393`:

```systemverilog
env = fifo_env::type_id::create("env", this);
```

The `this` argument makes the environment a child of the test.

### Running the sequence

At `tb/fifo_uvm_pkg.sv:398`:

```systemverilog
task run_phase(uvm_phase phase);
    fifo_sequence stimulus;

    phase.raise_objection(this);
    stimulus = fifo_sequence::type_id::create("stimulus");
    stimulus.start(env.agent.sequencer);
    phase.drop_objection(this);
endtask
```

The objection keeps the simulation alive while the sequence runs:

```systemverilog
phase.raise_objection(this);
```

The sequence is started on the agent's sequencer:

```systemverilog
stimulus.start(env.agent.sequencer);
```

After the sequence completes, the objection is removed:

```systemverilog
phase.drop_objection(this);
```

The simulation can then finish normally.

---

## 13. The top-level testbench

The new top module is `tb/fifo_tb.sv`.

### Imports

At `tb/fifo_tb.sv:4`:

```systemverilog
import uvm_pkg::*;
import fifo_uvm_pkg::*;
```

This makes UVM and the custom FIFO classes available inside the top module.

### Interface instance

At `tb/fifo_tb.sv:8`:

```systemverilog
fifo_if #(.DATA_WIDTH(8), .DEPTH(8)) fifo_bus(clk);
```

This creates the interface used by both the DUT and the UVM components.

### DUT connection

At `tb/fifo_tb.sv:10`, the FIFO is connected to the interface.

For example:

```systemverilog
.reset(fifo_bus.reset)
```

connects the DUT reset signal to the interface reset.

### Clock generation

At `tb/fifo_tb.sv:21`:

```systemverilog
initial clk = 1'b0;
always #5 clk = ~clk;
```

The clock toggles every five time units, giving a ten-unit clock period. The timescale is one nanosecond per time unit, so the period is 10 ns.

### Configuration database

At `tb/fifo_tb.sv:25`:

```systemverilog
uvm_config_db #(virtual fifo_if)::set(null, "*", "vif", fifo_bus);
```

This stores the virtual interface in the UVM configuration database.

The `"*"` path means any component requesting `"vif"` can receive it. Both the driver and monitor use this mechanism.

### Starting the UVM test

At `tb/fifo_tb.sv:26`:

```systemverilog
run_test();
```

This starts UVM and selects the test using the `+UVM_TESTNAME` plusarg.

The Makefile supplies:

```text
+UVM_TESTNAME=fifo_test
```

Therefore, UVM creates and runs `fifo_test`.

---

## 14. The Makefile

The `Makefile` controls the tools and build flow.

### Tool variables

At `Makefile:3`:

```makefile
VERILATOR ?= verilator
COVERAGE_TOOL ?= verilator_coverage
```

The `?=` operator means the value is a default that can be overridden from the command line or environment.

For example:

```bash
make all VERILATOR=/path/to/verilator
```

uses the specified Verilator executable.

### UVM path

At `Makefile:5`:

```makefile
UVM_HOME ?= $(HOME)/src/1800.2-2020.3.2/src
```

This points to the directory containing the UVM source.

At `Makefile:6`:

```makefile
UVM_PKG := $(UVM_HOME)/uvm_pkg.sv
```

This identifies the UVM package that must be compiled.

### Source files

At `Makefile:9`:

```makefile
SOURCES := rtl/fifo.sv tb/fifo_if.sv tb/fifo_uvm_pkg.sv tb/fifo_tb.sv
```

The UVM package is added separately before the project sources.

### Verilator flags

At `Makefile:15`:

```makefile
VERILATOR_FLAGS := --binary --timing --timescale 1ns/1ps --assert --coverage --coverage-user --trace --top-module $(TOP) -j $(JOBS) +incdir+$(UVM_HOME) +define+UVM_NO_DPI -Wno-fatal
```

The important flags are:

- `--binary`: build a complete C++ simulation executable,
- `--timing`: support delays and timed tasks,
- `--timescale 1ns/1ps`: set the simulation time units,
- `--assert`: enable SystemVerilog assertions,
- `--coverage`: collect structural and code coverage,
- `--coverage-user`: collect user-defined covergroups,
- `--trace`: enable tracing support,
- `--top-module fifo_tb`: select the top module,
- `+incdir+...`: locate UVM include files,
- `+define+UVM_NO_DPI`: use UVM's no-DPI mode,
- `-Wno-fatal`: allow warnings without stopping the build.

### Build target

At `Makefile:20`:

```makefile
all: $(SIM)
```

This builds the executable at `obj_dir/Vfifo_tb`.

### Run target

At `Makefile:26`:

```makefile
run: $(SIM)
```

The run command passes the test name and coverage output file:

```makefile
"$(SIM)" +UVM_TESTNAME=$(UVM_TESTNAME) +verilator+coverage+file+$(COVERAGE_FILE)
```

The `+UVM_TESTNAME=fifo_test` argument selects the UVM test. The coverage argument tells the Verilator executable where to write coverage data.

### Coverage target

At `Makefile:30`:

```makefile
coverage: run
```

This target first runs the simulation, then:

1. annotates the source using `verilator_coverage`,
2. writes a ranking report.

### Lint target

At `Makefile:35`:

```makefile
lint:
```

Lint checks and elaborates the design without running the test.

### Clean target

At `Makefile:39`:

```makefile
clean:
    rm -rf obj_dir coverage fifo.vcd
```

This removes generated build, coverage, and waveform files.

---

## 15. What changed from the old testbench?

The previous `tb/fifo_tb.sv` directly contained tasks and test cases for:

- reset,
- basic writes and reads,
- full FIFO behavior,
- simultaneous read/write,
- random operations,
- reset during operation,
- all-zero and all-one data,
- writes while full,
- reads while empty.

The UVM version moves those responsibilities into separate classes:

| Old procedural code | New UVM responsibility |
|---|---|
| `write()` task | `fifo_sequence` and `fifo_driver` |
| `read_check()` task | `fifo_monitor` and `fifo_scoreboard` |
| `expected_queue` | `fifo_scoreboard.expected_queue` |
| Basic and edge-case tests | Directed parts of `fifo_sequence.body()` |
| Random test | Random loop in `fifo_sequence.body()` |
| Pass/fail counters | UVM reports and scoreboard checks |
| `$dumpvars` | Verilator tracing support |
| `tb/main.cpp` | No longer needed with `--binary` |

The new structure is more reusable because stimulus generation, DUT driving, observation, checking, and coverage are separated.

---

## 16. How to run the test

Set the local tool paths:

```bash
export UVM_HOME=/home/yz/src/1800.2-2020.3.2/src
export VERILATOR=/home/yz/.local/bin/verilator
export COVERAGE_TOOL=/home/yz/.local/bin/verilator_coverage
```

Then run:

```bash
make lint
make run
make coverage
```

The verified functional results are:

```text
Accepted writes: 939, accepted reads: 939
Functional coverage: 100.00%
UVM_ERROR : 0
UVM_FATAL : 0
covergroup : 100.0% (39/39)
```

The line and branch percentages are lower because Verilator includes generated UVM code and infrastructure in those metrics. The FIFO functional covergroup is the relevant pass criterion for this testbench.

---

## 17. Limitations and possible future improvements

This is a compact but functional UVM testbench. Possible improvements include:

- use UVM constraints instead of calling `$urandom` directly,
- add a reproducible random seed,
- add a sequence that resets the FIFO during active traffic,
- add a separate configuration or base sequence for different FIFO depths,
- add reference-model checks for occupancy and status,
- add protocol assertions for reset and request timing,
- add a regression list containing multiple UVM tests,
- add a `.gitignore` for `obj_dir/` and `coverage/` if generated artifacts should remain untracked.

`UVM_NO_DPI` is used because it is compatible with the current Verilator flow. It disables some UVM component-name checks and therefore produces warnings during the run.

---

## Recommended reading order

For a beginner, read the testbench in this order:

```text
tb/fifo_tb.sv
    -> tb/fifo_if.sv
    -> fifo_item
    -> fifo_sequence
    -> fifo_driver
    -> fifo_monitor
    -> fifo_scoreboard
    -> fifo_coverage
    -> fifo_agent and fifo_env
    -> fifo_test
    -> Makefile
```

This order follows the simulation path from the top-level connection through stimulus, DUT activity, observation, checking, and coverage.
