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
