`ifndef BASE_TEST_SV
`define BASE_TEST_SV

import uvm_pkg::*;
`include "uvm_macros.svh"

class base_test extends uvm_test;
  `uvm_component_utils(base_test)

  env m_env;

  function new(string name = "base_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  virtual function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    m_env = env::type_id::create("m_env", this);
    
    // Set safety timeout (e.g., 5ms)
    uvm_top.set_timeout(5ms);
  endfunction

  virtual function void report_phase(uvm_phase phase);
    uvm_report_server server;
    super.report_phase(phase);
    
    server = uvm_report_server::get_server();
    if (server.get_severity_count(UVM_ERROR) > 0 || server.get_severity_count(UVM_FATAL) > 0) begin
      `uvm_info("BASE_TEST", "---------------------------------------", UVM_LOW)
      `uvm_info("BASE_TEST", "          TEST STATUS: FAILED          ", UVM_LOW)
      `uvm_info("BASE_TEST", "---------------------------------------", UVM_LOW)
    end else begin
      `uvm_info("BASE_TEST", "---------------------------------------", UVM_LOW)
      `uvm_info("BASE_TEST", "          TEST STATUS: PASSED          ", UVM_LOW)
      `uvm_info("BASE_TEST", "---------------------------------------", UVM_LOW)
    end
  endfunction

endclass

`endif
