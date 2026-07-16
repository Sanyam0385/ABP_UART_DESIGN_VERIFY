# UVM Verification Environment for an APB UART Peripheral

This repository contains a full SystemVerilog implementation of a register-mapped UART controller with an APB slave interface, along with a complete UVM 1.2 verification environment.

---

## Directory Structure

```
uvm-apb-uart/
├── README.md                  # Project overview & running instructions
├── rtl/
│   ├── apb_uart.sv            # Top-level DUT wrapper
│   ├── apb_slave_fsm.sv        # APB protocol register file & slave interface
│   ├── uart_tx.sv              # UART transmit engine
│   └── uart_rx.sv              # UART receive engine
├── tb/
│   ├── directed/
│   │   └── tb_directed.sv      # Directed sanity check testbench
│   └── uvm/
│       ├── apb_if.sv           # APB interface
│       ├── uart_if.sv          # UART serial interface
│       ├── apb_seq_item.sv     # APB transaction item
│       ├── apb_sequencer.sv    # APB sequencer
│       ├── apb_driver.sv       # APB driver
│       ├── apb_monitor.sv      # APB bus monitor
│       ├── apb_agent.sv        # APB agent
│       ├── uart_monitor.sv     # UART serial monitor
│       ├── scoreboard.sv       # Self-checking scoreboard
│       ├── coverage_collector.sv # Functional coverage collector
│       ├── env.sv              # Verification environment
│       ├── tests/
│       │   ├── base_test.sv    # Base test class
│       │   ├── smoke_test.sv   # Basic single-byte smoke test
│       │   └── random_stress_test.sv # Constrained-random stress test
│       └── tb_top.sv           # Testbench top module
├── formal/
│   └── apb_protocol_assertions.sv # SystemVerilog assertions (SVA) for APB
├── bug_report/
│   └── found_bugs.md          # Details of the seeded stuck rx_valid bug
└── scripts/
    └── run_directed.bat        # Local simulation script (Icarus Verilog)
```

---

## Architectural Block Diagram

```
                              +---------------------------------------+
                              |               uvm_test                |
                              +---------------------------------------+
                                                  |
                                                  v
                              +---------------------------------------+
                              |                uvm_env                |
                              +---------------------------------------+
                                  /               |               \
                                 /                |                \
  +---------------------------------+             |              +--------------------+
  |            apb_agent            |             |              |    uart_monitor    |
  | (sequencer, driver, monitor)    |             |              |  (Passive Monitor) |
  +---------------------------------+             |              +--------------------+
                  | (APB Vis)                     | (APB Vis)              | (Serial Vis)
                  v                               v                        v
            +------------+                +---------------+        +------------+
            |  apb_if    |<-------------->|  Scoreboard   |<-------|  uart_if   |
            +------------+                +---------------+        +------------+
                  |                                                        |
                  v                                                        v
  +-----------------------------------------------------------------------------------+
  |                                 apb_uart (DUT)                                    |
  +-----------------------------------------------------------------------------------+
```

---

## Register Map

| Offset | Register | Access | Description |
|---|---|---|---|
| `0x00` | `CTRL` | R/W | `[0]` block enable, `[1]` tx enable, `[2]` rx enable |
| `0x04` | `BAUD_DIV` | R/W | Baud rate divisor value (number of clocks per bit) |
| `0x08` | `TX_DATA` | Write-Only | Data byte to transmit |
| `0x0C` | `RX_DATA` | Read-Only | Received data byte (Reading clears `STATUS.rx_valid`) |
| `0x10` | `STATUS` | Read-Only | `[0]` tx_busy, `[1]` rx_valid, `[2]` overrun |

---

## SVA assertions (APB Protocol Compliance)

The file `formal/apb_protocol_assertions.sv` implements:
1. `psel_stable`: Ensures `psel` remains stable throughout the Setup and Access phases.
2. `penable_rose_after_psel`: Confirms `penable` asserts exactly one clock cycle after `psel`.
3. `pready_no_stall`: Guarantees the slave returns `pready` within 10 cycles.
4. Stability checks for control lines (`pwrite`, `paddr`, `pwdata`) during the Setup-to-Access transition.

---

## Running the Verification

### 1. Locally (Directed Sanity Check)
Prerequisites: Icarus Verilog (`iverilog`) and `vvp` must be installed.

To run the local directed simulation and generate waveforms:
```cmd
.\scripts\run_directed.bat
```
This runs the sanity check testbench. The output will print `[SUCCESS] All directed tests passed successfully!`.

### 2. On EDA Playground (Full UVM TB & Coverage)
Since local simulators like Icarus Verilog do not support the UVM library, the UVM testbench is designed to compile and run on EDA Playground (using Aldec Riviera-PRO or Cadence Xcelium):

1. Go to [edaplayground.com](https://www.edaplayground.com).
2. Set the Language/Tool to **SystemVerilog/Verilog**.
3. Set the Simulator to **Aldec Riviera-PRO** or **Cadence Xcelium**.
4. In the options, check **Use UVM** and select version **1.2**.
5. Upload the RTL files (`rtl/`) and UVM testbench files (`tb/uvm/`).
6. Copy `tb_top.sv` contents to the `testbench.sv` tab and `apb_uart.sv` top level wrapper to the `design.sv` tab.
7. Run the test with:
   - Smoke Test: `+UVM_TESTNAME=smoke_test`
   - Stress Test: `+UVM_TESTNAME=random_stress_test`
8. View code coverage and assertions.

---

## Seeding & Hunting Bugs

We have implemented a compile switch in the RTL FSM (`rtl/apb_slave_fsm.sv`) to seed a real bug:
- **Compile Flag**: `+define+SEED_BUG_RX_CLEAR`
- **Behavior**: Disables the assertion of `rx_clear` when `RX_DATA` is read. The `rx_valid` flag remains stuck high.
- **Verification Result**: The scoreboard detects that `rx_valid` is still high after reading `RX_DATA` and flags a validation mismatch.
