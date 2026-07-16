`ifndef COVERAGE_COLLECTOR_SV
`define COVERAGE_COLLECTOR_SV

import uvm_pkg::*;
`include "uvm_macros.svh"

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
