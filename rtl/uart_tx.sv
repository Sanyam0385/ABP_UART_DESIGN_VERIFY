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
