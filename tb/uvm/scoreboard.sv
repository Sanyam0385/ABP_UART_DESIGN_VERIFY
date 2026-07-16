`ifndef SCOREBOARD_SV
`define SCOREBOARD_SV

import uvm_pkg::*;
`include "uvm_macros.svh"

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
