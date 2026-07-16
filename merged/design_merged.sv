
// === File: apb_slave_fsm.sv ===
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


// === File: uart_tx.sv ===
module uart_tx (
  input  logic        clk,
  input  logic        rst_n,
  input  logic [7:0]  tx_data,
  input  logic        tx_start,
  input  logic [15:0] baud_div,
  output logic        tx,
  output logic        tx_busy
);

  typedef enum logic [1:0] {
    IDLE  = 2'b00,
    START = 2'b01,
    DATA  = 2'b10,
    STOP  = 2'b11
  } state_t;

  state_t state;
  logic [15:0] cycle_cnt;
  logic [2:0]  bit_cnt;
  logic [7:0]  shift_reg;

  assign tx_busy = (state != IDLE);

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state     <= IDLE;
      cycle_cnt <= '0;
      bit_cnt   <= '0;
      shift_reg <= '0;
      tx        <= 1'b1;
    end else begin
      case (state)
        IDLE: begin
          tx        <= 1'b1;
          cycle_cnt <= '0;
          bit_cnt   <= '0;
          if (tx_start) begin
            shift_reg <= tx_data;
            state     <= START;
            tx        <= 1'b0; // Drive start bit
          end
        end

        START: begin
          tx <= 1'b0;
          if (cycle_cnt >= baud_div - 1) begin
            cycle_cnt <= '0;
            state     <= DATA;
            tx        <= shift_reg[0];
          end else begin
            cycle_cnt <= cycle_cnt + 1'b1;
          end
        end

        DATA: begin
          tx <= shift_reg[0];
          if (cycle_cnt >= baud_div - 1) begin
            cycle_cnt <= '0;
            if (bit_cnt == 3'd7) begin
              state <= STOP;
              tx    <= 1'b1;
            end else begin
              bit_cnt   <= bit_cnt + 1'b1;
              shift_reg <= {1'b0, shift_reg[7:1]};
            end
          end else begin
            cycle_cnt <= cycle_cnt + 1'b1;
          end
        end

        STOP: begin
          tx <= 1'b1;
          if (cycle_cnt >= baud_div - 1) begin
            cycle_cnt <= '0;
            state     <= IDLE;
          end else begin
            cycle_cnt <= cycle_cnt + 1'b1;
          end
        end

        default: state <= IDLE;
      endcase
    end
  end

endmodule


// === File: uart_rx.sv ===
module uart_rx (
  input  logic        clk,
  input  logic        rst_n,
  input  logic        rx,
  input  logic        rx_clear,
  input  logic [15:0] baud_div,
  input  logic        enable,
  input  logic        rx_en,
  output logic [7:0]  rx_data,
  output logic        rx_valid,
  output logic        rx_overrun
);

  typedef enum logic [1:0] {
    IDLE         = 2'b00,
    START_SAMPLE = 2'b01,
    DATA_SAMPLE  = 2'b10,
    STOP_SAMPLE  = 2'b11
  } state_t;

  state_t state;
  logic [15:0] cycle_cnt;
  logic [2:0]  bit_cnt;
  logic [7:0]  rx_shift;

  // 2-stage synchronizer for rx signal to prevent metastability
  logic rx_sync_0, rx_sync_1;
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      rx_sync_0 <= 1'b1;
      rx_sync_1 <= 1'b1;
    end else begin
      rx_sync_0 <= rx;
      rx_sync_1 <= rx_sync_0;
    end
  end

  // RX State Machine
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state     <= IDLE;
      cycle_cnt <= '0;
      bit_cnt   <= '0;
      rx_shift  <= '0;
    end else begin
      case (state)
        IDLE: begin
          cycle_cnt <= '0;
          bit_cnt   <= '0;
          if (enable && rx_en && (rx_sync_1 == 1'b0)) begin
            state <= START_SAMPLE;
          end
        end

        START_SAMPLE: begin
          // Wait until middle of start bit: (baud_div / 2) - 1
          if (cycle_cnt >= (baud_div >> 1) - 1) begin
            cycle_cnt <= '0;
            if (rx_sync_1 == 1'b0) begin
              state <= DATA_SAMPLE;
            end else begin
              state <= IDLE; // Noise pulse, go back to IDLE
            end
          end else begin
            cycle_cnt <= cycle_cnt + 1'b1;
          end
        end

        DATA_SAMPLE: begin
          if (cycle_cnt >= baud_div - 1) begin
            cycle_cnt <= '0;
            rx_shift  <= {rx_sync_1, rx_shift[7:1]};
            if (bit_cnt == 3'd7) begin
              state <= STOP_SAMPLE;
            end else begin
              bit_cnt <= bit_cnt + 1'b1;
            end
          end else begin
            cycle_cnt <= cycle_cnt + 1'b1;
          end
        end

        STOP_SAMPLE: begin
          if (cycle_cnt >= baud_div - 1) begin
            cycle_cnt <= '0;
            state     <= IDLE;
          end else begin
            cycle_cnt <= cycle_cnt + 1'b1;
          end
        end

        default: state <= IDLE;
      endcase
    end
  end

  // Register rx_data, rx_valid, rx_overrun outputs
  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      rx_data    <= 8'h00;
      rx_valid   <= 1'b0;
      rx_overrun <= 1'b0;
    end else begin
      if (rx_clear) begin
        rx_valid   <= 1'b0;
        rx_overrun <= 1'b0;
      end else if (state == STOP_SAMPLE && (cycle_cnt >= baud_div - 1)) begin
        if (rx_sync_1 == 1'b1) begin // Valid stop bit
          rx_data  <= rx_shift;
          rx_valid <= 1'b1;
          if (rx_valid) begin
            rx_overrun <= 1'b1;
          end
        end
      end
    end
  end

endmodule


// === File: apb_uart.sv ===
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

