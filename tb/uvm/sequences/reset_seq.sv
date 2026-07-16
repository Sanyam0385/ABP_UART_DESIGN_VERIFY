`ifndef RESET_SEQ_SV
`define RESET_SEQ_SV

import uvm_pkg::*;
`include "uvm_macros.svh"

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
