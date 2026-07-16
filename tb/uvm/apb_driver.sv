`ifndef APB_DRIVER_SV
`define APB_DRIVER_SV

import uvm_pkg::*;
`include "uvm_macros.svh"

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
