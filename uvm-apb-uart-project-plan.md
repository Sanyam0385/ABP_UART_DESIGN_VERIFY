# Project Plan: UVM Verification Environment for an APB UART Peripheral

**Goal:** Design a small register-mapped UART controller with an APB slave interface, then build a proper UVM verification environment around it — driver, monitor, scoreboard, functional coverage, and constrained-random sequences — and use it to catch a real bug.

**Why this project (resume framing):** This is the most job-identical project you can build for a Verification Engineer Intern role — it's literally what day-one work looks like at Silicon Labs. UVM is also the single most resume-recognized verification keyword; recruiters and hiring engineers will immediately understand what you did without explanation, unlike a generic "testbench."

**Target resume bullet (fill in numbers as you go):**
> "Designed an APB-based UART peripheral in SystemVerilog and built a UVM verification environment (driver, monitor, scoreboard, functional coverage) with constrained-random sequences; achieved [N]% functional coverage across [M]+ randomized transactions and caught [X] RTL bugs via self-checking scoreboard and SVA protocol assertions."

---

## 1. Tools You'll Need

| Purpose | Tool | Notes |
|---|---|---|
| RTL + UVM simulation | **EDA Playground** (eda-playground.com) | Free account; use "Aldec Riviera-PRO" or "Cadence Xcelium" simulator option — both support full UVM library for free-tier use. This is the standard path students use for real UVM without a license. |
| Local RTL-only simulation | Icarus Verilog / Verilator | Good for Phase 1 sanity checks before UVM is involved (neither fully supports UVM, so UVM work happens on EDA Playground) |
| Waveform viewing | GTKWave, or EDA Playground's built-in waveform viewer | |
| Fallback if UVM access is limited | **cocotb** (Python-based verification) | Same methodology (driver/monitor/scoreboard/coverage) in Python — a legitimate alternative if you want everything running locally with no online dependency |
| Version control | Git + GitHub | |
| Reference | UVM 1.2 User Guide (Accellera, free PDF) | Keep this open while you write components |

**Recommendation:** Do the real thing on EDA Playground first (it's what the industry actually uses), and optionally port the sequences to a local cocotb testbench afterward if you want an offline copy in your repo.

---

## 2. Core Concept You're Implementing

**The DUT:** A UART controller with:
- **APB slave interface** (`PSEL`, `PENABLE`, `PWRITE`, `PADDR`, `PWDATA`, `PRDATA`, `PREADY`) for CPU register access
- **Register map:**
  | Offset | Register | Description |
  |---|---|---|
  | 0x00 | `CTRL` | enable, tx_en, rx_en |
  | 0x04 | `BAUD_DIV` | baud rate divisor |
  | 0x08 | `TX_DATA` | write byte to transmit |
  | 0x0C | `RX_DATA` | read received byte |
  | 0x10 | `STATUS` | tx_busy, rx_valid, overrun |
- **UART TX/RX serial engines** driving/sampling a `tx`/`rx` serial line at the configured baud rate

**The verification environment (UVM):**
```
uvm_test
 └─ uvm_env
     ├─ apb_agent (active)
     │   ├─ apb_sequencer
     │   ├─ apb_driver     — drives APB signals per sequence_item
     │   └─ apb_monitor    — passively observes bus, publishes transactions
     ├─ uart_serial_agent (passive)
     │   └─ uart_monitor   — samples the serial tx/rx line independently
     └─ scoreboard         — compares APB-side writes/reads against expected UART behavior
```
The key verification insight: your scoreboard checks two independent views of the DUT (the register interface and the actual serial line) against each other — that's what makes this a real functional check, not just a register read-back test.

---

## 3. Repo Structure

```
uvm-apb-uart-project/
├── README.md
├── rtl/
│   ├── apb_uart.sv            # top-level DUT
│   ├── apb_slave_fsm.sv        # APB protocol handling + register file
│   ├── uart_tx.sv              # UART transmit engine
│   └── uart_rx.sv              # UART receive engine
├── tb/
│   ├── directed/
│   │   └── tb_directed.sv      # Phase 2: plain SV sanity testbench
│   └── uvm/
│       ├── apb_seq_item.sv
│       ├── apb_sequencer.sv
│       ├── apb_driver.sv
│       ├── apb_monitor.sv
│       ├── apb_agent.sv
│       ├── uart_monitor.sv
│       ├── scoreboard.sv
│       ├── coverage_collector.sv
│       ├── env.sv
│       ├── sequences/
│       │   ├── reset_seq.sv
│       │   ├── config_seq.sv
│       │   ├── basic_transfer_seq.sv
│       │   └── random_stress_seq.sv
│       ├── tests/
│       │   ├── base_test.sv
│       │   ├── smoke_test.sv
│       │   └── random_stress_test.sv
│       └── tb_top.sv
├── formal/
│   └── apb_protocol_assertions.sv   # SVA for APB protocol compliance
├── bug_report/
│   └── found_bugs.md            # documented bugs your env actually caught
├── coverage/
│   └── coverage_report.txt (or screenshot)
└── scripts/
    └── run_regression.md        # commands/steps used on EDA Playground
```

---

## 4. Step-by-Step Build Plan

### Phase 0 — Setup (Day 1)
- [ ] Create an EDA Playground account, start a new SystemVerilog + UVM testbench template project
- [ ] Confirm you can compile and run a trivial UVM "hello world" test (uvm_test printing a message) before touching the real DUT
- [ ] Init your git repo with the structure above

### Phase 1 — Design the DUT: APB UART (Days 2-5)
Build this in plain SystemVerilog first, verify it with simple directed tests, *before* UVM enters the picture.

```systemverilog
module apb_uart (
  input  logic        pclk,
  input  logic        presetn,
  input  logic        psel,
  input  logic        penable,
  input  logic        pwrite,
  input  logic [7:0]  paddr,
  input  logic [31:0] pwdata,
  output logic [31:0] prdata,
  output logic        pready,
  output logic         tx,
  input  logic         rx
);
  // TODO: instantiate apb_slave_fsm, uart_tx, uart_rx
  // register map handled inside apb_slave_fsm
endmodule
```
- [ ] Implement `apb_slave_fsm.sv`: standard 2-state APB slave (SETUP → ACCESS), register read/write decode
- [ ] Implement `uart_tx.sv`: shifts out start bit + 8 data bits + stop bit at the configured baud rate
- [ ] Implement `uart_rx.sv`: samples the line, detects start bit, shifts in 8 bits, sets `rx_valid`
- [ ] Connect TX output back to RX input in your testbench (loopback) so you can self-check without a UART analyzer

### Phase 2 — Directed Testbench Sanity Check (Days 6-7)
Before building the full UVM environment, prove the DUT works with a simple directed test:
- [ ] Write `CTRL` to enable tx/rx
- [ ] Write `BAUD_DIV` for a known baud rate
- [ ] Write a byte to `TX_DATA`, wait, read it back via loopback from `RX_DATA`
- [ ] Confirm `STATUS.tx_busy` and `STATUS.rx_valid` toggle correctly
- [ ] This gives you a working reference before UVM complexity is layered on top

### Phase 3 — UVM Environment Skeleton (Days 8-11)
Build components bottom-up. Start each one as a near-empty shell that compiles, then fill in logic.

**Sequence item:**
```systemverilog
class apb_seq_item extends uvm_sequence_item;
  rand bit        pwrite;
  rand bit [7:0]  paddr;
  rand bit [31:0] pwdata;
       bit [31:0] prdata;
  `uvm_object_utils_begin(apb_seq_item)
    `uvm_field_int(pwrite, UVM_ALL_ON)
    `uvm_field_int(paddr,  UVM_ALL_ON)
    `uvm_field_int(pwdata, UVM_ALL_ON)
  `uvm_object_utils_end
  function new(string name = "apb_seq_item"); super.new(name); endfunction
endclass
```

- [ ] `apb_driver`: pulls items from sequencer, drives the APB SETUP/ACCESS handshake
- [ ] `apb_monitor`: passively watches the bus, packages observed transactions, broadcasts via analysis port
- [ ] `apb_agent`: bundles driver + sequencer + monitor
- [ ] `uart_monitor`: independently watches the serial `tx`/`rx` line, decodes bits back into bytes (this is your second, independent view of DUT behavior)
- [ ] `scoreboard`: connects to both monitors' analysis ports, compares "byte written via APB" against "byte actually seen on the serial line" and flags mismatches
- [ ] `env`: instantiates agent + uart_monitor + scoreboard + coverage_collector
- [ ] `tb_top`: instantiates DUT + interface + starts `run_test()`

- [ ] Get the whole skeleton compiling and running an empty/no-op test before writing real sequences

### Phase 4 — Sequences (Days 12-13)
- [ ] `reset_seq`: applies reset, checks default register values
- [ ] `config_seq`: writes `CTRL` and `BAUD_DIV` with legal values
- [ ] `basic_transfer_seq`: single byte tx → rx loopback, directed values
- [ ] `random_stress_seq`: randomized byte values, randomized back-to-back transfers, randomized baud rate reconfiguration mid-stream — this is where constrained-random actually earns its keep

### Phase 5 — Functional Coverage (Days 14-15)
```systemverilog
covergroup apb_cg with function sample(apb_seq_item item);
  addr_cp : coverpoint item.paddr {
    bins ctrl   = {8'h00};
    bins baud   = {8'h04};
    bins txdata = {8'h08};
    bins rxdata = {8'h0C};
    bins status = {8'h10};
  }
  rw_cp   : coverpoint item.pwrite;
  data_cp : coverpoint item.pwdata[7:0] { bins low = {[0:127]}; bins high = {[128:255]}; }
  cross addr_cp, rw_cp;
endgroup
```
- [ ] Wire this into `coverage_collector`, sampled from the monitor's analysis port
- [ ] Add coverage for baud rate values used, and back-to-back transfer patterns
- [ ] Target: run enough randomized sequences to close coverage to 90%+ on all bins

### Phase 6 — SVA Protocol Assertions (Days 16-17)
Independent of the scoreboard, add assertions that check APB protocol *rules* are never violated by your driver/DUT:
```systemverilog
// PSEL must be stable through SETUP into ACCESS
// PENABLE must only assert one cycle after PSEL
// PREADY must eventually go high (no permanent stall)
property no_stall;
  @(posedge pclk) disable iff (!presetn)
  (psel && penable) |-> ##[0:10] pready;
endproperty
assert property (no_stall);
```
- [ ] Bind these into your testbench, confirm they pass under both directed and random sequences

### Phase 7 — Regression & Bug Hunting (Days 18-19)
- [ ] Run the random_stress_test with several different seeds (at least 10 runs)
- [ ] Deliberately look for and document at least one real bug your environment catches — good candidates to seed intentionally if none appear naturally:
  - Off-by-one in baud rate divider causing bit sampling drift
  - Missing `rx_valid` clear-on-read causing stale data re-read
  - APB write to `TX_DATA` while `tx_busy` is high, silently corrupting the in-flight transmission
- [ ] Write up the bug in `bug_report/found_bugs.md`: how the scoreboard/assertion caught it, what the root cause was, how you fixed it — this is your best interview story from this project

### Phase 8 — Coverage Closure & Report (Day 20)
- [ ] Generate a final coverage report, screenshot or export it
- [ ] If any bins are still uncovered, write one more directed sequence specifically targeting them (this shows you understand coverage-driven verification, not just "run more randoms and hope")

### Phase 9 — Documentation (Days 21-22)
- [ ] `README.md`: block diagram of the UVM environment, how to run it on EDA Playground, coverage summary, bug summary
- [ ] Include a screenshot of the coverage report and one waveform showing the bug reproducing
- [ ] Push to GitHub with clean, incremental commits

### Phase 10 — Resume & Interview Prep (Day 23)
- [ ] Fill in your resume bullet with real numbers
- [ ] Prepare a 60-90 second walkthrough: what APB is, why you built two independent monitors, what the scoreboard actually compares, what bug you found and how
- [ ] Prepare for likely follow-ups: "Why UVM instead of a directed testbench?" "What's the difference between your scoreboard and your assertions — why have both?" "How would you extend this to AXI instead of APB?"

---

## 5. Suggested Timeline
- **Week 1:** Phases 0–2 (DUT designed and sanity-checked with a directed testbench)
- **Week 2:** Phases 3–4 (UVM skeleton compiling, sequences running)
- **Week 3:** Phases 5–7 (coverage, assertions, bug found and documented)
- **Week 4:** Phases 8–10 (coverage closure, docs, resume polish)

Total: ~4 weeks part-time. This is a bigger project than the CDC FIFO — budget accordingly, and it's fine to compress if you already understand APB and UVM basics.

---

## 6. Key Things to Get Right (common mistakes to avoid)
- Don't let your driver and monitor share state — the monitor must be a **passive** observer only, never driving signals, or your coverage/scoreboard results become meaningless.
- Don't make the scoreboard just re-implement the DUT's logic and compare against itself — that proves nothing. Compare two genuinely **independent** views (register interface vs. actual serial line, as designed above).
- Don't skip Phase 2 (directed testbench). Debugging a broken DUT *and* a broken UVM environment at the same time is much harder than debugging them one at a time.
- Coverage without bug-hunting is a hollow metric — make sure Phase 7 actually finds something, even if you have to seed a bug intentionally to prove the environment works.
- Keep sequence and test classes thin — put stimulus logic in sequences, not in the test class; this is standard UVM style and reviewers notice when it's not followed.

## 7. Stretch Goals (only if time permits)
- Add a second physical interface (e.g. SPI) reusing the same scoreboard architecture, to show your environment generalizes
- Convert the register interface from APB to AXI-Lite as a variant, since AXI also appears explicitly in your target JDs
- Add a UVM register model (`uvm_reg`) on top of the register map for automatic read/write/reset checking

---

## 8. How to Use This With an Agent
If you're handing this to a coding agent (e.g. Claude Code) to help you build it:
1. Give it this file as the spec, and tell it explicitly: "Build Phase 1 and Phase 2 first, do not start UVM until the directed testbench passes."
2. Once Phase 2 passes, hand it the UVM skeleton structure from Phase 3 and build components one at a time — driver, then monitor, then scoreboard — testing compilation after each.
3. Ask it to explain the difference between what the driver, monitor, and scoreboard each do before you accept the code — you need to defend this project verbally in an interview.
4. When you get to Phase 7, explicitly ask the agent to help you find or seed a real bug — don't skip this step even under time pressure, since it's the part that makes this project a genuine story rather than a checkbox.
