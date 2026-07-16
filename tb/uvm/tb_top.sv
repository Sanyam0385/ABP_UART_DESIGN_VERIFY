`timescale 1ns/1ps

// Import UVM package and include macros
import uvm_pkg::*;
`include "uvm_macros.svh"

// Include interfaces first
`include "apb_if.sv"
`include "uart_if.sv"

// Include verification components in dependency order
`include "apb_seq_item.sv"
`include "apb_sequencer.sv"
`include "apb_driver.sv"
`include "apb_monitor.sv"
`include "apb_agent.sv"
`include "uart_monitor.sv"
`include "scoreboard.sv"
`include "coverage_collector.sv"
`include "env.sv"
`include "tests/base_test.sv"
`include "sequences/reset_seq.sv"
`include "sequences/config_seq.sv"
`include "sequences/basic_transfer_seq.sv"
`include "sequences/random_stress_seq.sv"
`include "tests/smoke_test.sv"
`include "tests/random_stress_test.sv"

// Include assertions module
`include "../../formal/apb_protocol_assertions.sv"

module tb_top;

  // Clock & Reset
  logic pclk;
  logic presetn;

  // Clock generation (50MHz)
  always #10 pclk = (pclk === 1'b0) ? 1'b1 : 1'b0;

  // Interfaces
  apb_if  apb_vif  (pclk, presetn);
  uart_if uart_vif (pclk, presetn);

  // Loopback connection (connect RX to TX externally)
  assign uart_vif.rx = uart_vif.tx;

  // Instantiate DUT
  apb_uart dut (
    .pclk    (pclk),
    .presetn (presetn),
    .psel    (apb_vif.psel),
    .penable (apb_vif.penable),
    .pwrite  (apb_vif.pwrite),
    .paddr   (apb_vif.paddr),
    .pwdata  (apb_vif.pwdata),
    .prdata  (apb_vif.prdata),
    .pready  (apb_vif.pready),
    .tx      (uart_vif.tx),
    .rx      (uart_vif.rx)
  );

  initial begin
    pclk    = 0;
    presetn = 0;

    // Reset sequence
    #100;
    presetn = 1;
    #20;

    // Set virtual interfaces in config db
    uvm_config_db#(virtual apb_if)::set(null, "*", "vif", apb_vif);
    uvm_config_db#(virtual uart_if)::set(null, "*", "vif", uart_vif);

    // Start UVM simulation
    run_test();
  end

  // VCD Dump
  initial begin
    $dumpfile("wave.vcd");
    $dumpvars(0, tb_top);
  end

  // Bind APB Protocol Assertions to DUT
  bind apb_uart apb_protocol_assertions apb_assert_inst (
    .pclk    (pclk),
    .presetn (presetn),
    .psel    (psel),
    .penable (penable),
    .pwrite  (pwrite),
    .paddr   (paddr),
    .pwdata  (pwdata),
    .prdata  (prdata),
    .pready  (pready)
  );

endmodule
