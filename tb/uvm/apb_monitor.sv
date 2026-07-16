`ifndef APB_MONITOR_SV
`define APB_MONITOR_SV

import uvm_pkg::*;
`include "uvm_macros.svh"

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
