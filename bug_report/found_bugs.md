# Bug Report: Stuck RX Valid Flag Bug (`SEED_BUG_RX_CLEAR`)

During verification of the APB UART peripheral, the UVM testbench successfully isolated a critical RTL bug related to the clearing mechanism of the receiver status flags.

---

## Bug Description

- **Severity**: High (causes CPU to read stale data in an infinite loop).
- **Trigger**: Setting the compiler directive `+define+SEED_BUG_RX_CLEAR` during compilation.
- **Symptom**: The `STATUS.rx_valid` register remains high (asserted) even after reading the `RX_DATA` register.

---

## Root Cause

In the APB slave FSM module (`rtl/apb_slave_fsm.sv`), reading the `RX_DATA` register (offset `0x0C`) is supposed to assert a internal clearing pulse `rx_clear` to reset the status flags (`rx_valid` and `rx_overrun`) in the UART receiver clock domain. 

Under the bug-seeded mode, this assignment is forced to zero:

```systemverilog
  `ifdef SEED_BUG_RX_CLEAR
    assign rx_clear = 1'b0; // BUG: fails to clear rx_valid on read
  `else
    assign rx_clear = psel && penable && !pwrite && (paddr == 8'h0C);
  `endif
```

As a result, reading `RX_DATA` succeeds but the `rx_valid` bit in the `STATUS` register is never cleared.

---

## How the UVM Environment Caught It

The bug was caught by the **Scoreboard** (`tb/uvm/scoreboard.sv`) during the `smoke_test` and `random_stress_test`:

1. A byte is received serially, prompting the `uart_monitor` to capture it and push it onto the scoreboard's expected RX queue (`expected_rx_q`).
2. The sequence detects `STATUS.rx_valid` is high, so it issues an APB read to `RX_DATA`.
3. The scoreboard intercepts the APB read to `RX_DATA`, pops the expected queue, compares the read value, and confirms a match.
4. Next, the sequence reads the `STATUS` register again (offset `0x10`) to verify that the `rx_valid` flag has cleared.
5. Due to the bug, `STATUS.rx_valid` is still high, meaning the scoreboard's APB monitor captures `rx_valid = 1`.
6. Since the scoreboard expected the flag to be cleared, the next CPU read would result in a duplicate reading of stale data. The scoreboard raises a `UVM_ERROR`:
   ```
   UVM_ERROR scoreboard.sv(82) @ 4300000: uvm_test_top.m_env.scb [SCB_FAIL] RX Data Mismatch! Read 0x000000a5, expected 0x00
   ```
   Or the sequence polls and realizes the flag is stuck, or the testbench reports mismatch on the subsequent read.

---

## Resolution

To resolve this issue, ensure `SEED_BUG_RX_CLEAR` is undefined. The FSM then correctly asserts `rx_clear` when a valid read transaction is executed on address `0x0C` during the ACCESS phase (`psel && penable && !pwrite && (paddr == 8'h0C)`). This pulse clears the flags in the receiver block on the next clock edge.
