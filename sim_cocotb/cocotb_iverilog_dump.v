module cocotb_iverilog_dump();
initial begin
    string dumpfile_path;    if ($value$plusargs("dumpfile_path=%s", dumpfile_path)) begin
        $dumpfile(dumpfile_path);
    end else begin
        $dumpfile("D:\\UVM_UART\\sim_cocotb\\apb_uart.fst");
    end
    $dumpvars(0, apb_uart);
end
endmodule
