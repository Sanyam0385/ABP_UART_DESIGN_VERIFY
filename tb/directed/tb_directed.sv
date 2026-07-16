`timescale 1ns/1ps

module tb_directed;

  logic        pclk;
  logic        presetn;
  logic        psel;
  logic        penable;
  logic        pwrite;
  logic [7:0]  paddr;
  logic [31:0] pwdata;
  logic [31:0] prdata;
  logic        pready;
  logic        tx;
  logic        rx;

  // External loopback
  assign rx = tx;

  // Instantiate DUT
  apb_uart dut (
    .pclk    (pclk),
    .presetn (presetn),
    .psel    (psel),
    .penable (penable),
    .pwrite  (pwrite),
    .paddr   (paddr),
    .pwdata  (pwdata),
    .prdata  (prdata),
    .pready  (pready),
    .tx      (tx),
    .rx      (rx)
  );

  // Clock generation: 50 MHz (20ns period)
  always #10 pclk = ~pclk;

  // APB Write Task
  task automatic apb_write(input logic [7:0] addr, input logic [31:0] data);
    @(posedge pclk);
    psel    <= 1'b1;
    penable <= 1'b0;
    paddr   <= addr;
    pwrite  <= 1'b1;
    pwdata  <= data;
    
    @(posedge pclk);
    penable <= 1'b1;
    
    @(posedge pclk);
    psel    <= 1'b0;
    penable <= 1'b0;
    pwrite  <= 1'b0;
  endtask

  // APB Read Task
  task automatic apb_read(input logic [7:0] addr, output logic [31:0] data);
    @(posedge pclk);
    psel    <= 1'b1;
    penable <= 1'b0;
    paddr   <= addr;
    pwrite  <= 1'b0;
    
    @(posedge pclk);
    penable <= 1'b1;
    
    @(posedge pclk);
    data = prdata;
    psel    <= 1'b0;
    penable <= 1'b0;
  endtask

  logic [31:0] rdata;
  int error_count = 0;
  int poll_cnt = 0;

  initial begin
    pclk    = 0;
    presetn = 0;
    psel    = 0;
    penable = 0;
    pwrite  = 0;
    paddr   = 0;
    pwdata  = 0;

    // VCD Dump
    $dumpfile("wave.vcd");
    $dumpvars(0, tb_directed);

    #100;
    presetn = 1;
    #40;

    $display("[TB] --- Starting APB UART Directed Verification ---");

    // 1. Verify default values of registers
    apb_read(8'h00, rdata);
    $display("[TB] Read CTRL register (default): 0x%h (Expected: 0x0)", rdata);
    if (rdata !== 32'h0) begin
      $display("[ERROR] Default CTRL mismatch!");
      error_count++;
    end

    apb_read(8'h04, rdata);
    $display("[TB] Read BAUD_DIV register (default): 0x%h (Expected: 0x1)", rdata);
    if (rdata !== 32'h1) begin
      $display("[ERROR] Default BAUD_DIV mismatch!");
      error_count++;
    end

    apb_read(8'h10, rdata);
    $display("[TB] Read STATUS register (default): 0x%h (Expected: 0x0)", rdata);
    if (rdata !== 32'h0) begin
      $display("[ERROR] Default STATUS mismatch!");
      error_count++;
    end

    // 2. Configure UART: divisor = 16, enable all (CTRL = 3'b111 = 7)
    $display("[TB] Configuring BAUD_DIV = 16");
    apb_write(8'h04, 32'd16);

    $display("[TB] Enabling APB UART (CTRL = 0x7)");
    apb_write(8'h00, 32'h7);

    // 3. Perform a transfer: Write 8'hA5 to TX_DATA
    $display("[TB] Writing 0xA5 to TX_DATA");
    apb_write(8'h08, 32'hA5);

    // 4. Poll STATUS until rx_valid = 1
    rdata = 0;
    poll_cnt = 0;
    $display("[TB] Polling STATUS register for rx_valid...");
    while (poll_cnt < 1000 && rdata[1] !== 1'b1) begin
      apb_read(8'h10, rdata);
      if (rdata[1] !== 1'b1) begin
        #100;
        poll_cnt++;
      end
    end

    if (rdata[1] !== 1'b1) begin
      $display("[ERROR] Timeout waiting for rx_valid!");
      error_count++;
    end else begin
      $display("[TB] rx_valid detected in STATUS register! (STATUS = 0x%h)", rdata);
    end

    // 5. Read RX_DATA and verify it is 8'hA5
    apb_read(8'h0C, rdata);
    $display("[TB] Read RX_DATA: 0x%h (Expected: 0xA5)", rdata);
    if (rdata[7:0] !== 8'hA5) begin
      $display("[ERROR] RX_DATA mismatch!");
      error_count++;
    end

    // 6. Check that rx_valid was cleared in STATUS
    apb_read(8'h10, rdata);
    $display("[TB] Read STATUS after RX_DATA read: 0x%h (Expected rx_valid=0)", rdata);
    if (rdata[1] !== 1'b0) begin
      $display("[ERROR] rx_valid not cleared after read!");
      error_count++;
    end

    // 7. Perform another transfer: Write 8'h5A to TX_DATA
    $display("[TB] Writing 0x5A to TX_DATA");
    apb_write(8'h08, 32'h5A);

    // Poll STATUS until rx_valid = 1
    rdata = 0;
    poll_cnt = 0;
    while (poll_cnt < 1000 && rdata[1] !== 1'b1) begin
      apb_read(8'h10, rdata);
      if (rdata[1] !== 1'b1) begin
        #100;
        poll_cnt++;
      end
    end

    if (rdata[1] !== 1'b1) begin
      $display("[ERROR] Timeout waiting for second rx_valid!");
      error_count++;
    end

    // Read RX_DATA and verify it is 8'h5A
    apb_read(8'h0C, rdata);
    $display("[TB] Read RX_DATA: 0x%h (Expected: 0x5A)", rdata);
    if (rdata[7:0] !== 8'h5A) begin
      $display("[ERROR] RX_DATA mismatch for second byte!");
      error_count++;
    end

    // Final Report
    if (error_count == 0) begin
      $display("[SUCCESS] All directed tests passed successfully!");
    end else begin
      $display("[FAILURE] Directed tests failed with %d errors.", error_count);
    end

    $finish;
  end

endmodule
