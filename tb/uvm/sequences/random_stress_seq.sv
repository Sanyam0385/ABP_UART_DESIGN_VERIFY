`ifndef RANDOM_STRESS_SEQ_SV
`define RANDOM_STRESS_SEQ_SV

import uvm_pkg::*;
`include "uvm_macros.svh"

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
