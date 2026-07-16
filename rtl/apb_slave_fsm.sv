module apb_slave_fsm (
  input  logic        pclk,
  input  logic        presetn,
  input  logic        psel,
  input  logic        penable,
  input  logic        pwrite,
  input  logic [7:0]  paddr,
  input  logic [31:0] pwdata,
  output logic [31:0] prdata,
  output logic        pready,

  // Control registers
  output logic        enable,
  output logic        tx_en,
  output logic        rx_en,
  output logic [15:0] baud_div,
  output logic [7:0]  tx_data,
  output logic        tx_start,

  // Status/Data inputs from UART engines
  input  logic        tx_busy,
  input  logic        rx_valid,
  input  logic        rx_overrun,
  input  logic [7:0]  rx_data,
  output logic        rx_clear
);

  // Register definitions
  logic [2:0]  ctrl_reg;       // {rx_en, tx_en, enable}
  logic [15:0] baud_div_reg;

  assign enable   = ctrl_reg[0];
  assign tx_en    = ctrl_reg[1];
  assign rx_en    = ctrl_reg[2];
  assign baud_div = baud_div_reg;

  // Zero-wait-state slave
  assign pready = 1'b1;

  // APB Write operations
  always_ff @(posedge pclk or negedge presetn) begin
    if (!presetn) begin
      ctrl_reg     <= 3'b000;
      baud_div_reg <= 16'd1;
      tx_data      <= 8'h00;
      tx_start     <= 1'b0;
    end else begin
      tx_start <= 1'b0; // Default pulse
      if (psel && penable && pwrite) begin
        case (paddr)
          8'h00: ctrl_reg     <= pwdata[2:0];
          8'h04: baud_div_reg <= pwdata[15:0];
          8'h08: begin
            tx_data  <= pwdata[7:0];
            tx_start <= 1'b1;
          end
          default: ; // Do nothing for other addresses or read-only registers
        endcase
      end
    end
  end

  // APB Read operations
  always_comb begin
    prdata = 32'h00000000;
    if (psel && !pwrite) begin
      case (paddr)
        8'h00: prdata = {29'b0, ctrl_reg};
        8'h04: prdata = {16'b0, baud_div_reg};
        8'h08: prdata = 32'h00000000;
        8'h0C: prdata = {24'b0, rx_data};
        8'h10: prdata = {29'b0, rx_overrun, rx_valid, tx_busy};
        default: prdata = 32'h00000000;
      endcase
    end
  end

  // Assert rx_clear pulse when RX_DATA register is read in the ACCESS phase
  `ifdef SEED_BUG_RX_CLEAR
    assign rx_clear = 1'b0; // Stuck valid flag bug
  `else
    assign rx_clear = psel && penable && !pwrite && (paddr == 8'h0C);
  `endif

endmodule
