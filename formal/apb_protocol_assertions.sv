module apb_protocol_assertions (
  input logic        pclk,
  input logic        presetn,
  input logic        psel,
  input logic        penable,
  input logic        pwrite,
  input logic [7:0]  paddr,
  input logic [31:0] pwdata,
  input logic [31:0] prdata,
  input logic        pready
);

  // 1. PSEL must remain high throughout setup and access phase
  property psel_stable;
    @(posedge pclk) disable iff (!presetn)
    (psel && !penable) |=> psel;
  endproperty
  assert_psel_stable: assert property (psel_stable);

  // 2. PENABLE must rise one cycle after PSEL rises
  property penable_rose_after_psel;
    @(posedge pclk) disable iff (!presetn)
    ($rose(psel) && !penable) |=> penable;
  endproperty
  assert_penable_rose_after_psel: assert property (penable_rose_after_psel);

  // 3. PSEL must fall one cycle after PREADY is high if transaction completes
  property psel_fall_after_ready;
    @(posedge pclk) disable iff (!presetn)
    (psel && penable && pready) |=> !psel;
  endproperty
  assert_psel_fall_after_ready: assert property (psel_fall_after_ready);

  // 4. PREADY must assert within 10 cycles to avoid permanent stall
  property pready_no_stall;
    @(posedge pclk) disable iff (!presetn)
    (psel && penable) |-> ##[0:10] pready;
  endproperty
  assert_pready_no_stall: assert property (pready_no_stall);

  // 5. PWRITE, PADDR, PWDATA must remain stable during setup to access phase
  property pwrite_stable;
    @(posedge pclk) disable iff (!presetn)
    (psel && !penable) |=> $stable(pwrite);
  endproperty
  assert_pwrite_stable: assert property (pwrite_stable);

  property paddr_stable;
    @(posedge pclk) disable iff (!presetn)
    (psel && !penable) |=> $stable(paddr);
  endproperty
  assert_paddr_stable: assert property (paddr_stable);

  property pwdata_stable;
    @(posedge pclk) disable iff (!presetn)
    (psel && !penable && pwrite) |=> $stable(pwdata);
  endproperty
  assert_pwdata_stable: assert property (pwdata_stable);

endmodule
