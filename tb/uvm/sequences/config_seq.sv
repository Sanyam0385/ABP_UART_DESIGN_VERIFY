`ifndef CONFIG_SEQ_SV
`define CONFIG_SEQ_SV

import uvm_pkg::*;
`include "uvm_macros.svh"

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
