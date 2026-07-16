`ifndef RANDOM_STRESS_TEST_SV
`define RANDOM_STRESS_TEST_SV

import uvm_pkg::*;
`include "uvm_macros.svh"

class random_stress_test extends base_test;
  `uvm_component_utils(random_stress_test)

  function new(string name = "random_stress_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual task run_phase(uvm_phase phase);
    random_stress_seq seq;
    phase.raise_objection(this);
    
    `uvm_info("STRESS_TEST", "Starting random_stress_test...", UVM_LOW)
    seq = random_stress_seq::type_id::create("seq");
    seq.num_trans = 50; // Run 50 transactions to stress the design
    seq.start(m_env.agent.sequencer);
    
    `uvm_info("STRESS_TEST", "random_stress_test completed.", UVM_LOW)
    phase.drop_objection(this);
  endtask
endclass

`endif
