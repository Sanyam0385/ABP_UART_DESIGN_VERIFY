`ifndef UART_MONITOR_SV
`define UART_MONITOR_SV

import uvm_pkg::*;
`include "uvm_macros.svh"

// Define the transaction class for decoded serial bytes
class uart_transaction extends uvm_sequence_item;
  rand bit [7:0] data;
  rand bit       is_tx; // 1 = TX (from DUT), 0 = RX (to DUT)

  `uvm_object_utils_begin(uart_transaction)
    `uvm_field_int(data,  UVM_ALL_ON)
    `uvm_field_int(is_tx, UVM_ALL_ON)
  `uvm_object_utils_end

  function new(string name = "uart_transaction");
    super.new(name);
  endfunction

  virtual function string convert2string();
    return $sformatf("direction=%s data=8'h%0h", is_tx ? "TX" : "RX", data);
  endfunction
endclass


class uart_monitor extends uvm_monitor;
  `uvm_component_utils(uart_monitor)

  virtual uart_if vif;
  uvm_analysis_port #(uart_transaction) ap_port;

  function new(string name = "uart_monitor", uvm_component parent = null);
    super.new(name, parent);
    ap_port = new("ap_port", this);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual uart_if)::get(this, "", "vif", vif)) begin
      `uvm_fatal("UART_MON/NO_VIF", "Virtual interface vif not found in config db")
    end
  end function

  // Retrieve the current baud rate divisor hierarchically from the DUT
  virtual function int get_baud_div();
    // Fallback to top-level DUT hierarchical path.
    // If compiling on a simulator that doesn't resolve hierarchical references at compile time,
    // this can be overridden or mapped to a package variable.
    return tb_top.dut.u_apb_slave.baud_div_reg;
  endfunction

  virtual task run_phase(uvm_phase phase);
    wait(vif.presetn === 1'b1);
    `uvm_info("UART_MON", "Reset released, monitor active", UVM_LOW)

    fork
      monitor_tx();
      monitor_rx();
    join
  endtask

  task monitor_tx();
    forever begin
      @(negedge vif.tx);
      begin
        int div = get_baud_div();
        // Wait for middle of start bit (div / 2)
        repeat (div / 2) @(posedge vif.pclk);
        if (vif.tx === 1'b0) begin
          uart_transaction tr = uart_transaction::type_id::create("tr_tx");
          tr.is_tx = 1'b1;
          for (int i = 0; i < 8; i++) begin
            repeat (div) @(posedge vif.pclk);
            tr.data[i] = vif.tx;
          end
          // Wait for middle of stop bit
          repeat (div) @(posedge vif.pclk);
          if (vif.tx === 1'b1) begin
            `uvm_info("UART_MON", $sformatf("Observed TX Serial Byte: 0x%h", tr.data), UVM_MEDIUM)
            ap_port.write(tr);
          end else begin
            `uvm_warning("UART_MON", "TX Framing Error (Stop bit not 1)")
          end
        end
      end
    end
  endtask

  task monitor_rx();
    forever begin
      @(negedge vif.rx);
      begin
        int div = get_baud_div();
        // Wait for middle of start bit (div / 2)
        repeat (div / 2) @(posedge vif.pclk);
        if (vif.rx === 1'b0) begin
          uart_transaction tr = uart_transaction::type_id::create("tr_rx");
          tr.is_tx = 1'b0;
          for (int i = 0; i < 8; i++) begin
            repeat (div) @(posedge vif.pclk);
            tr.data[i] = vif.rx;
          end
          // Wait for middle of stop bit
          repeat (div) @(posedge vif.pclk);
          if (vif.rx === 1'b1) begin
            `uvm_info("UART_MON", $sformatf("Observed RX Serial Byte: 0x%h", tr.data), UVM_MEDIUM)
            ap_port.write(tr);
          end else begin
            `uvm_warning("UART_MON", "RX Framing Error (Stop bit not 1)")
          end
        end
      end
    end
  endtask

endclass

`endif
