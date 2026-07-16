`ifndef APB_SEQ_ITEM_SV
`define APB_SEQ_ITEM_SV

import uvm_pkg::*;
`include "uvm_macros.svh"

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
