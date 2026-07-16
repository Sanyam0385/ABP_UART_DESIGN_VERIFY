`timescale 1ns/1ps

import uvm_pkg::*;
`include "uvm_macros.svh"

// === File: apb_if.sv ===
interface apb_if (input logic pclk, input logic presetn);
  logic        psel;
  logic        penable;
  logic        pwrite;
  logic [7:0]  paddr;
  logic [31:0] pwdata;
  logic [31:0] prdata;
  logic        pready;
endinterface : apb_if


// === File: uart_if.sv ===
interface uart_if (input logic pclk, input logic presetn);
  logic tx;
  logic rx;
endinterface : uart_if


// === File: apb_protocol_assertions.sv ===
module apb_protocol_assertions (
  input logic        pclk,
  input logic        presetn,
  input logic        psel,
  input logic        penable,
  input logic        pwrite,
  input logic [7:0]  paddr,
  input logic [31:0] pwdata,
  input logic [31:0] prdata,
  input logic        pready
);

  // 1. PSEL must remain high throughout setup and access phase
  property psel_stable;
    @(posedge pclk) disable iff (!presetn)
    (psel && !penable) |=> psel;
  endproperty
  assert_psel_stable: assert property (psel_stable);

  // 2. PENABLE must rise one cycle after PSEL rises
  property penable_rose_after_psel;
    @(posedge pclk) disable iff (!presetn)
    ($rose(psel) && !penable) |=> penable;
  endproperty
  assert_penable_rose_after_psel: assert property (penable_rose_after_psel);

  // 3. PSEL must fall one cycle after PREADY is high if transaction completes
  property psel_fall_after_ready;
    @(posedge pclk) disable iff (!presetn)
    (psel && penable && pready) |=> !psel;
  endproperty
  assert_psel_fall_after_ready: assert property (psel_fall_after_ready);

  // 4. PREADY must assert within 10 cycles to avoid permanent stall
  property pready_no_stall;
    @(posedge pclk) disable iff (!presetn)
    (psel && penable) |-> ##[0:10] pready;
  endproperty
  assert_pready_no_stall: assert property (pready_no_stall);

  // 5. PWRITE, PADDR, PWDATA must remain stable during setup to access phase
  property pwrite_stable;
    @(posedge pclk) disable iff (!presetn)
    (psel && !penable) |=> $stable(pwrite);
  endproperty
  assert_pwrite_stable: assert property (pwrite_stable);

  property paddr_stable;
    @(posedge pclk) disable iff (!presetn)
    (psel && !penable) |=> $stable(paddr);
  endproperty
  assert_paddr_stable: assert property (paddr_stable);

  property pwdata_stable;
    @(posedge pclk) disable iff (!presetn)
    (psel && !penable && pwrite) |=> $stable(pwdata);
  endproperty
  assert_pwdata_stable: assert property (pwdata_stable);

endmodule


// === File: apb_seq_item.sv ===


class apb_seq_item extends uvm_sequence_item;
  rand bit        pwrite;
  rand bit [7:0]  paddr;
  rand bit [31:0] pwdata;
       bit [31:0] prdata;

  `uvm_object_utils_begin(apb_seq_item)
    `uvm_field_int(pwrite, UVM_ALL_ON)
    `uvm_field_int(paddr,  UVM_ALL_ON)
    `uvm_field_int(pwdata, UVM_ALL_ON)
    `uvm_field_int(prdata, UVM_ALL_ON)
  `uvm_object_utils_end

  function new(string name = "apb_seq_item");
    super.new(name);
  endfunction

  virtual function string convert2string();
    return $sformatf("pwrite=%b paddr=8'h%0h pwdata=32'h%0h prdata=32'h%0h", 
                     pwrite, paddr, pwdata, prdata);
  endfunction

endclass

`endif


// === File: apb_sequencer.sv ===


class apb_sequencer extends uvm_sequencer #(apb_seq_item);
  `uvm_component_utils(apb_sequencer)

  function new(string name = "apb_sequencer", uvm_component parent = null);
    super.new(name, parent);
  endfunction
endclass

`endif


// === File: apb_driver.sv ===


class apb_driver extends uvm_driver #(apb_seq_item);
  `uvm_component_utils(apb_driver)

  virtual apb_if vif;

  function new(string name = "apb_driver", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual apb_if)::get(this, "", "vif", vif)) begin
      `uvm_fatal("APB_DRV/NO_VIF", "Virtual interface vif not found in config db")
    end
  end function

  virtual task run_phase(uvm_phase phase);
    // Initialize interface to idle state
    vif.psel    <= 1'b0;
    vif.penable <= 1'b0;
    vif.pwrite  <= 1'b0;
    vif.paddr   <= 8'h00;
    vif.pwdata  <= 32'h00000000;

    // Wait for reset release
    wait(vif.presetn === 1'b1);
    `uvm_info("APB_DRV", "Reset released, driver active", UVM_LOW)

    forever begin
      seq_item_port.get_next_item(req);
      drive_transfer(req);
      seq_item_port.item_done();
    end
  endtask

  virtual task drive_transfer(apb_seq_item item);
    // Setup Phase
    vif.psel    <= 1'b1;
    vif.penable <= 1'b0;
    vif.paddr   <= item.paddr;
    vif.pwrite  <= item.pwrite;
    if (item.pwrite) begin
      vif.pwdata <= item.pwdata;
    end else begin
      vif.pwdata <= 32'h0;
    end

    @(posedge vif.pclk);

    // Access Phase
    vif.penable <= 1'b1;

    @(posedge vif.pclk);
    while (!vif.pready) begin
      @(posedge vif.pclk);
    end

    // Capture read data at the end of the access phase
    if (!item.pwrite) begin
      item.prdata = vif.prdata;
    end

    // Return to Idle (or Setup if next transfer starts immediately)
    vif.psel    <= 1'b0;
    vif.penable <= 1'b0;
    vif.pwrite  <= 1'b0;
  endtask

endclass

`endif


// === File: apb_monitor.sv ===


class apb_monitor extends uvm_monitor;
  `uvm_component_utils(apb_monitor)

  virtual apb_if vif;
  uvm_analysis_port #(apb_seq_item) ap_port;

  function new(string name = "apb_monitor", uvm_component parent = null);
    super.new(name, parent);
    ap_port = new("ap_port", this);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual apb_if)::get(this, "", "vif", vif)) begin
      `uvm_fatal("APB_MON/NO_VIF", "Virtual interface vif not found in config db")
    end
  end function

  virtual task run_phase(uvm_phase phase);
    forever begin
      @(posedge vif.pclk);
      if (vif.presetn === 1'b1) begin
        if (vif.psel && vif.penable && vif.pready) begin
          apb_seq_item item = apb_seq_item::type_id::create("item");
          item.pwrite = vif.pwrite;
          item.paddr  = vif.paddr;
          if (vif.pwrite) begin
            item.pwdata = vif.pwdata;
          end else begin
            item.prdata = vif.prdata;
          end
          `uvm_info("APB_MON", $sformatf("Observed: %s", item.convert2string()), UVM_MEDIUM)
          ap_port.write(item);
        end
      end
    end
  endtask

endclass

`endif


// === File: apb_agent.sv ===


class apb_agent extends uvm_agent;
  `uvm_component_utils(apb_agent)

  apb_sequencer sequencer;
  apb_driver    driver;
  apb_monitor   monitor;

  uvm_analysis_port #(apb_seq_item) ap_port;

  function new(string name = "apb_agent", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    
    ap_port = new("ap_port", this);
    monitor = apb_monitor::type_id::create("monitor", this);

    if (get_is_active() == UVM_ACTIVE) begin
      sequencer = apb_sequencer::type_id::create("sequencer", this);
      driver    = apb_driver::type_id::create("driver", this);
    end
  endfunction

  virtual function void connect_phase(uvm_phase phase);
    super.connect_phase(phase);
    
    // Connect monitor's analysis port to the agent's analysis port
    monitor.ap_port.connect(this.ap_port);

    if (get_is_active() == UVM_ACTIVE) begin
      driver.seq_item_port.connect(sequencer.seq_item_export);
    end
  endfunction

endclass

`endif


// === File: uart_monitor.sv ===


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


// === File: scoreboard.sv ===
`ifndef SCOREBOARD_SV
`define SCOREBOARD_SV


class scoreboard extends uvm_scoreboard;
  `uvm_component_utils(scoreboard)

  // Exports for monitors
  uvm_analysis_export #(apb_seq_item)      apb_export;
  uvm_analysis_export #(uart_transaction)  uart_export;

  // Internal TLM FIFOs
  uvm_tlm_analysis_fifo #(apb_seq_item)     apb_fifo;
  uvm_tlm_analysis_fifo #(uart_transaction) uart_fifo;

  // Expected queues
  bit [7:0] expected_tx_q[$];
  bit [7:0] expected_rx_q[$];

  // Track control state
  bit [2:0] ctrl_reg = 3'b000; // {rx_en, tx_en, enable}

  function new(string name = "scoreboard", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    
    apb_export  = new("apb_export", this);
    uart_export = new("uart_export", this);

    apb_fifo  = new("apb_fifo", this);
    uart_fifo = new("uart_fifo", this);
  endfunction

  virtual function void connect_phase(uvm_phase phase);
    super.connect_phase(phase);
    apb_export.connect(apb_fifo.analysis_export);
    uart_export.connect(uart_fifo.analysis_export);
  endfunction

  virtual task run_phase(uvm_phase phase);
    fork
      process_apb();
      process_uart();
    join
  endtask

  task process_apb();
    apb_seq_item item;
    forever begin
      apb_fifo.get(item);
      if (item.pwrite) begin
        case (item.paddr)
          8'h00: begin
            ctrl_reg = item.pwdata[2:0];
            `uvm_info("SCB", $sformatf("CTRL register state updated to: 3'b%3b (enable=%b, tx_en=%b, rx_en=%b)", 
                     ctrl_reg, ctrl_reg[0], ctrl_reg[1], ctrl_reg[2]), UVM_HIGH)
          end
          8'h08: begin
            if (ctrl_reg[0] && ctrl_reg[1]) begin
              expected_tx_q.push_back(item.pwdata[7:0]);
              `uvm_info("SCB", $sformatf("Captured APB write to TX_DATA. Expected TX byte: 0x%h", item.pwdata[7:0]), UVM_HIGH)
            end else begin
              `uvm_info("SCB", "APB write to TX_DATA ignored because TX is not fully enabled", UVM_MEDIUM)
            end
          end
          default: ;
        endcase
      end else begin
        case (item.paddr)
          8'h0C: begin
            if (expected_rx_q.size() > 0) begin
              bit [7:0] expected_byte = expected_rx_q.pop_front();
              `uvm_info("SCB", $sformatf("APB RX Read: 0x%h, Expected: 0x%h", item.prdata[7:0], expected_byte), UVM_LOW)
              if (item.prdata[7:0] !== expected_byte) begin
                `uvm_error("SCB_FAIL", $sformatf("RX Data Mismatch! Read 0x%h, expected 0x%h", item.prdata[7:0], expected_byte))
              end
            end else begin
              `uvm_info("SCB", $sformatf("APB RX Read with empty expected queue. Data: 0x%h", item.prdata[7:0]), UVM_MEDIUM)
            end
          end
          default: ;
        endcase
      end
    end
  endtask

  task process_uart();
    uart_transaction tr;
    forever begin
      uart_fifo.get(tr);
      if (tr.is_tx) begin
        // Serial TX byte completed (DUT transmit out)
        if (expected_tx_q.size() > 0) begin
          bit [7:0] expected_byte = expected_tx_q.pop_front();
          `uvm_info("SCB", $sformatf("Serial TX Completed: 0x%h, Expected: 0x%h", tr.data, expected_byte), UVM_LOW)
          if (tr.data !== expected_byte) begin
            `uvm_error("SCB_FAIL", $sformatf("TX Data Mismatch! Serial observed 0x%h, expected 0x%h", tr.data, expected_byte))
          end
        end else begin
          `uvm_error("SCB_FAIL", $sformatf("Unexpected Serial TX byte observed: 0x%h", tr.data))
        end
      end else begin
        // Serial RX byte completed (DUT receive in)
        if (ctrl_reg[0] && ctrl_reg[2]) begin
          expected_rx_q.push_back(tr.data);
          `uvm_info("SCB", $sformatf("Captured Serial RX byte. Expected RX byte: 0x%h", tr.data), UVM_HIGH)
        end else begin
          `uvm_info("SCB", "Serial RX byte ignored because RX is not fully enabled", UVM_MEDIUM)
        end
      end
    end
  endtask

  virtual function void report_phase(uvm_phase phase);
    super.report_phase(phase);
    if (expected_tx_q.size() > 0) begin
      `uvm_error("SCB_REPORT", $sformatf("Scoreboard finished with %d expected TX bytes still pending!", expected_tx_q.size()))
    end
    if (expected_rx_q.size() > 0) begin
      `uvm_error("SCB_REPORT", $sformatf("Scoreboard finished with %d expected RX bytes still pending!", expected_rx_q.size()))
    end
  endfunction

endclass

`endif


// === File: coverage_collector.sv ===
`ifndef COVERAGE_COLLECTOR_SV
`define COVERAGE_COLLECTOR_SV


class coverage_collector extends uvm_subscriber #(apb_seq_item);
  `uvm_component_utils(coverage_collector)

  covergroup apb_cg;
    addr_cp : coverpoint t.paddr {
      bins ctrl   = {8'h00};
      bins baud   = {8'h04};
      bins txdata = {8'h08};
      bins rxdata = {8'h0C};
      bins status = {8'h10};
    }
    rw_cp   : coverpoint t.pwrite {
      bins write = {1'b1};
      bins read  = {1'b0};
    }
    data_cp : coverpoint t.pwdata[7:0] { 
      bins low  = {[8'h00:8'h7F]}; 
      bins high = {[8'h80:8'hFF]}; 
    }
    addr_cross_rw: cross addr_cp, rw_cp;
  endgroup

  function new(string name = "coverage_collector", uvm_component parent = null);
    super.new(name, parent);
    apb_cg = new();
  endfunction

  virtual function void write(apb_seq_item t);
    this.t = t;
    apb_cg.sample();
  endfunction

endclass

`endif


// === File: env.sv ===


class env extends uvm_env;
  `uvm_component_utils(env)

  apb_agent          agent;
  uart_monitor       uart_mon;
  scoreboard         scb;
  coverage_collector cov;

  function new(string name = "env", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    
    agent    = apb_agent::type_id::create("agent", this);
    uart_mon = uart_monitor::type_id::create("uart_mon", this);
    scb      = scoreboard::type_id::create("scb", this);
    cov      = coverage_collector::type_id::create("cov", this);
  endfunction

  virtual function void connect_phase(uvm_phase phase);
    super.connect_phase(phase);
    
    // Connect APB Agent Monitor to Scoreboard and Coverage
    agent.ap_port.connect(scb.apb_export);
    agent.ap_port.connect(cov.analysis_export);

    // Connect UART Serial Monitor to Scoreboard
    uart_mon.ap_port.connect(scb.uart_export);
  endfunction

endclass

`endif


// === File: base_test.sv ===


class base_test extends uvm_test;
  `uvm_component_utils(base_test)

  env m_env;

  function new(string name = "base_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    m_env = env::type_id::create("m_env", this);
    
    // Set safety timeout (e.g., 5ms)
    uvm_top.set_timeout(5ms);
  endfunction

  virtual function void report_phase(uvm_phase phase);
    uvm_report_server server;
    super.report_phase(phase);
    
    server = uvm_report_server::get_server();
    if (server.get_severity_count(UVM_ERROR) > 0 || server.get_severity_count(UVM_FATAL) > 0) begin
      `uvm_info("BASE_TEST", "---------------------------------------", UVM_LOW)
      `uvm_info("BASE_TEST", "          TEST STATUS: FAILED          ", UVM_LOW)
      `uvm_info("BASE_TEST", "---------------------------------------", UVM_LOW)
    end else begin
      `uvm_info("BASE_TEST", "---------------------------------------", UVM_LOW)
      `uvm_info("BASE_TEST", "          TEST STATUS: PASSED          ", UVM_LOW)
      `uvm_info("BASE_TEST", "---------------------------------------", UVM_LOW)
    end
  endfunction

endclass

`endif


// === File: reset_seq.sv ===


class reset_seq extends uvm_sequence #(apb_seq_item);
  `uvm_object_utils(reset_seq)

  function new(string name = "reset_seq");
    super.new(name);
  endfunction

  virtual task body();
    apb_seq_item item = apb_seq_item::type_id::create("item");
    
    `uvm_info("RESET_SEQ", "Starting reset sequence...", UVM_LOW)

    // Read CTRL (0x00)
    start_item(item);
    item.pwrite = 1'b0;
    item.paddr  = 8'h00;
    finish_item(item);

    // Read BAUD_DIV (0x04)
    start_item(item);
    item.pwrite = 1'b0;
    item.paddr  = 8'h04;
    finish_item(item);

    // Read STATUS (0x10)
    start_item(item);
    item.pwrite = 1'b0;
    item.paddr  = 8'h10;
    finish_item(item);

    `uvm_info("RESET_SEQ", "Reset sequence completed.", UVM_LOW)
  endtask
endclass

`endif


// === File: config_seq.sv ===


class config_seq extends uvm_sequence #(apb_seq_item);
  `uvm_object_utils(config_seq)

  rand bit [15:0] baud_div;
  constraint c_baud_div { baud_div >= 4; baud_div <= 64; }

  function new(string name = "config_seq");
    super.new(name);
    baud_div = 16; // Default
  endfunction

  virtual task body();
    apb_seq_item item = apb_seq_item::type_id::create("item");

    `uvm_info("CONFIG_SEQ", $sformatf("Configuring BAUD_DIV = %0d, CTRL = 0x7", baud_div), UVM_LOW)

    // Write BAUD_DIV (0x04)
    start_item(item);
    item.pwrite = 1'b1;
    item.paddr  = 8'h04;
    item.pwdata = {16'h0, baud_div};
    finish_item(item);

    // Write CTRL = 0x07 (enable + tx_en + rx_en)
    start_item(item);
    item.pwrite = 1'b1;
    item.paddr  = 8'h00;
    item.pwdata = 32'h7;
    finish_item(item);
  endtask
endclass

`endif


// === File: basic_transfer_seq.sv ===
`ifndef BASIC_TRANSFER_SEQ_SV
`define BASIC_TRANSFER_SEQ_SV


class basic_transfer_seq extends uvm_sequence #(apb_seq_item);
  `uvm_object_utils(basic_transfer_seq)

  reset_seq  rseq;
  config_seq cseq;

  rand bit [7:0] tx_data_val;

  function new(string name = "basic_transfer_seq");
    super.new(name);
  endfunction

  virtual task body();
    apb_seq_item item = apb_seq_item::type_id::create("item");
    bit rx_valid = 1'b0;
    int limit = 1000;
    int cnt = 0;

    `uvm_info("BASIC_SEQ", "Starting basic transfer sequence...", UVM_LOW)

    // Run reset sequence
    rseq = reset_seq::type_id::create("rseq");
    rseq.start(m_sequencer, this);

    // Run config sequence
    cseq = config_seq::type_id::create("cseq");
    cseq.baud_div = 16;
    cseq.start(m_sequencer, this);

    // Write TX_DATA (0x08)
    start_item(item);
    item.pwrite = 1'b1;
    item.paddr  = 8'h08;
    item.pwdata = {24'h0, tx_data_val};
    finish_item(item);
    `uvm_info("BASIC_SEQ", $sformatf("Wrote TX_DATA = 0x%h", tx_data_val), UVM_LOW)

    // Poll STATUS (0x10) until rx_valid (bit 1) is high
    while (cnt < limit && !rx_valid) begin
      start_item(item);
      item.pwrite = 1'b0;
      item.paddr  = 8'h10;
      finish_item(item);
      rx_valid = item.prdata[1];
      if (!rx_valid) begin
        #100;
        cnt++;
      end
    end

    if (!rx_valid) begin
      `uvm_error("BASIC_SEQ", "Timeout polling STATUS for rx_valid")
    end else begin
      `uvm_info("BASIC_SEQ", "rx_valid detected high in STATUS.", UVM_LOW)
    end

    // Read RX_DATA (0x0C)
    start_item(item);
    item.pwrite = 1'b0;
    item.paddr  = 8'h0c;
    finish_item(item);
    `uvm_info("BASIC_SEQ", $sformatf("Read RX_DATA = 0x%h", item.prdata[7:0]), UVM_LOW)

    // Read STATUS (0x10) to verify rx_valid is cleared
    start_item(item);
    item.pwrite = 1'b0;
    item.paddr  = 8'h10;
    finish_item(item);
    `uvm_info("BASIC_SEQ", $sformatf("Read STATUS after read: 0x%h (Expected rx_valid=0)", item.prdata), UVM_LOW)
  endtask
endclass

`endif


// === File: random_stress_seq.sv ===


class random_stress_seq extends uvm_sequence #(apb_seq_item);
  `uvm_object_utils(random_stress_seq)

  reset_seq  rseq;
  config_seq cseq;

  int num_trans = 20;

  function new(string name = "random_stress_seq");
    super.new(name);
  endfunction

  virtual task body();
    apb_seq_item item = apb_seq_item::type_id::create("item");

    `uvm_info("STRESS_SEQ", $sformatf("Starting random stress sequence with %0d transfers...", num_trans), UVM_LOW)

    // Run reset sequence
    rseq = reset_seq::type_id::create("rseq");
    rseq.start(m_sequencer, this);

    for (int loop_idx = 0; loop_idx < num_trans; loop_idx++) begin
      bit rx_valid = 1'b0;
      int limit = 1000;
      int cnt = 0;
      bit [7:0] data_to_send;
      bit [15:0] rand_div;

      // Randomize configurations
      if (!std::randomize(rand_div) with { rand_div >= 4; rand_div <= 32; }) begin
        `uvm_fatal("STRESS_SEQ", "Failed to randomize baud divisor")
      end

      if (!std::randomize(data_to_send)) begin
        `uvm_fatal("STRESS_SEQ", "Failed to randomize tx_data")
      end

      // Write config
      cseq = config_seq::type_id::create("cseq");
      cseq.baud_div = rand_div;
      cseq.start(m_sequencer, this);

      // Write TX_DATA
      start_item(item);
      item.pwrite = 1'b1;
      item.paddr  = 8'h08;
      item.pwdata = {24'h0, data_to_send};
      finish_item(item);
      `uvm_info("STRESS_SEQ", $sformatf("[%0d/%0d] Wrote TX_DATA = 0x%h with BAUD_DIV = %0d", 
               loop_idx + 1, num_trans, data_to_send, rand_div), UVM_LOW)

      // Poll STATUS for rx_valid
      while (cnt < limit && !rx_valid) begin
        start_item(item);
        item.pwrite = 1'b0;
        item.paddr  = 8'h10;
        finish_item(item);
        rx_valid = item.prdata[1];
        if (!rx_valid) begin
          #50;
          cnt++;
        end
      end

      if (!rx_valid) begin
        `uvm_error("STRESS_SEQ", $sformatf("Timeout polling STATUS for rx_valid at loop %0d", loop_idx))
      end

      // Read RX_DATA
      start_item(item);
      item.pwrite = 1'b0;
      item.paddr  = 8'h0c;
      finish_item(item);
      `uvm_info("STRESS_SEQ", $sformatf("[%0d/%0d] Read RX_DATA = 0x%h", loop_idx + 1, num_trans, item.prdata[7:0]), UVM_LOW)
    end

    `uvm_info("STRESS_SEQ", "Random stress sequence completed.", UVM_LOW)
  endtask
endclass

`endif


// === File: smoke_test.sv ===


class smoke_test extends base_test;
  `uvm_component_utils(smoke_test)

  function new(string name = "smoke_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual task run_phase(uvm_phase phase);
    basic_transfer_seq seq;
    phase.raise_objection(this);
    
    `uvm_info("SMOKE_TEST", "Starting smoke_test...", UVM_LOW)
    seq = basic_transfer_seq::type_id::create("seq");
    if (!seq.randomize() with { tx_data_val == 8'hA5; }) begin
      `uvm_fatal("SMOKE_TEST", "Failed to randomize basic sequence")
    end
    seq.start(m_env.agent.sequencer);
    
    `uvm_info("SMOKE_TEST", "smoke_test completed.", UVM_LOW)
    phase.drop_objection(this);
  endtask
endclass

`endif


// === File: random_stress_test.sv ===


class random_stress_test extends base_test;
  `uvm_component_utils(random_stress_test)

  function new(string name = "random_stress_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual task run_phase(uvm_phase phase);
    random_stress_seq seq;
    phase.raise_objection(this);
    
    `uvm_info("STRESS_TEST", "Starting random_stress_test...", UVM_LOW)
    seq = random_stress_seq::type_id::create("seq");
    seq.num_trans = 50; // Run 50 transactions to stress the design
    seq.start(m_env.agent.sequencer);
    
    `uvm_info("STRESS_TEST", "random_stress_test completed.", UVM_LOW)
    phase.drop_objection(this);
  endtask
endclass

`endif


// === File: tb_top.sv ===

// Import UVM package and include macros

// Include interfaces first

// Include verification components in dependency order

// Include assertions module

module tb_top;

  // Clock & Reset
  logic pclk;
  logic presetn;

  // Clock generation (50MHz)
  always #10 pclk = (pclk === 1'b0) ? 1'b1 : 1'b0;

  // Interfaces
  apb_if  apb_vif  (pclk, presetn);
  uart_if uart_vif (pclk, presetn);

  // Loopback connection (connect RX to TX externally)
  assign uart_vif.rx = uart_vif.tx;

  // Instantiate DUT
  apb_uart dut (
    .pclk    (pclk),
    .presetn (presetn),
    .psel    (apb_vif.psel),
    .penable (apb_vif.penable),
    .pwrite  (apb_vif.pwrite),
    .paddr   (apb_vif.paddr),
    .pwdata  (apb_vif.pwdata),
    .prdata  (apb_vif.prdata),
    .pready  (apb_vif.pready),
    .tx      (uart_vif.tx),
    .rx      (uart_vif.rx)
  );

  initial begin
    pclk    = 0;
    presetn = 0;

    // Reset sequence
    #100;
    presetn = 1;
    #20;

    // Set virtual interfaces in config db
    uvm_config_db#(virtual apb_if)::set(null, "*", "vif", apb_vif);
    uvm_config_db#(virtual uart_if)::set(null, "*", "vif", uart_vif);

    // Start UVM simulation
    run_test();
  end

  // VCD Dump
  initial begin
    $dumpfile("wave.vcd");
    $dumpvars(0, tb_top);
  end

  // Bind APB Protocol Assertions to DUT
  bind apb_uart apb_protocol_assertions apb_assert_inst (
    .pclk    (pclk),
    .presetn (presetn),
    .psel    (psel),
    .penable (penable),
    .pwrite  (pwrite),
    .paddr   (paddr),
    .pwdata  (pwdata),
    .prdata  (prdata),
    .pready  (pready)
  );

endmodule

