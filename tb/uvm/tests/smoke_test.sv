`ifndef SMOKE_TEST_SV
`define SMOKE_TEST_SV

import uvm_pkg::*;
`include "uvm_macros.svh"

class smoke_test extends base_test;
  `uvm_component_utils(smoke_test)

  function new(string name = "smoke_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual task run_phase(uvm_phase phase);
    basic_transfer_seq seq;
    phase.raise_objection(this);
    
    `uvm_info("SMOKE_TEST", "Starting smoke_test...", UVM_LOW)
    seq = basic_transfer_seq::type_id::create("seq");
    if (!seq.randomize() with { tx_data_val == 8'hA5; }) begin
      `uvm_fatal("SMOKE_TEST", "Failed to randomize basic sequence")
    end
    seq.start(m_env.agent.sequencer);
    
    `uvm_info("SMOKE_TEST", "smoke_test completed.", UVM_LOW)
    phase.drop_objection(this);
  endtask
endclass

`endif
