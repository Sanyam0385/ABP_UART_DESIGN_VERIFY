module apb_uart (
  input  logic        pclk,
  input  logic        presetn,
  input  logic        psel,
  input  logic        penable,
  input  logic        pwrite,
  input  logic [7:0]  paddr,
  input  logic [31:0] pwdata,
  output logic [31:0] prdata,
  output logic        pready,
  output logic        tx,
  input  logic        rx
);

  // Internal signals
  logic        enable;
  logic        tx_en;
  logic        rx_en;
  logic [15:0] baud_div;
  logic [7:0]  tx_data;
  logic        tx_start;

  logic        tx_busy;
  logic        rx_valid;
  logic        rx_overrun;
  logic [7:0]  rx_data;
  logic        rx_clear;

  // Instantiate APB Slave FSM & Registers
  apb_slave_fsm u_apb_slave (
    .pclk       (pclk),
    .presetn    (presetn),
    .psel       (psel),
    .penable    (penable),
    .pwrite     (pwrite),
    .paddr      (paddr),
    .pwdata     (pwdata),
    .prdata     (prdata),
    .pready     (pready),
    .enable     (enable),
    .tx_en      (tx_en),
    .rx_en      (rx_en),
    .baud_div   (baud_div),
    .tx_data    (tx_data),
    .tx_start   (tx_start),
    .tx_busy    (tx_busy),
    .rx_valid   (rx_valid),
    .rx_overrun (rx_overrun),
    .rx_data    (rx_data),
    .rx_clear   (rx_clear)
  );

  // Instantiate UART Transmitter
  uart_tx u_uart_tx (
    .clk      (pclk),
    .rst_n    (presetn),
    .tx_data  (tx_data),
    .tx_start (tx_start),
    .baud_div (baud_div),
    .tx       (tx),
    .tx_busy  (tx_busy)
  );

  // Instantiate UART Receiver
  uart_rx u_uart_rx (
    .clk        (pclk),
    .rst_n      (presetn),
    .rx         (rx),
    .rx_clear   (rx_clear),
    .baud_div   (baud_div),
    .enable     (enable),
    .rx_en      (rx_en),
    .rx_data    (rx_data),
    .rx_valid   (rx_valid),
    .rx_overrun (rx_overrun)
  );

endmodule
