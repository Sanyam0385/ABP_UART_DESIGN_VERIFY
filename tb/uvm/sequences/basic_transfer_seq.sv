`ifndef BASIC_TRANSFER_SEQ_SV
`define BASIC_TRANSFER_SEQ_SV

import uvm_pkg::*;
`include "uvm_macros.svh"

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
