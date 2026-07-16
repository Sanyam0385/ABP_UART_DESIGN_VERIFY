`ifndef ENV_SV
`define ENV_SV

import uvm_pkg::*;
`include "uvm_macros.svh"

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
