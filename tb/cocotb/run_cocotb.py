import os
from pathlib import Path
from cocotb_tools.runner import get_runner

def test_uart_runner():
    # Define absolute paths
    proj_path = Path("d:/UVM_UART").resolve()
    
    sources = [
        proj_path / "tb" / "cocotb" / "timescale.sv",
        proj_path / "rtl" / "apb_slave_fsm.sv",
        proj_path / "rtl" / "uart_tx.sv",
        proj_path / "rtl" / "uart_rx.sv",
        proj_path / "rtl" / "apb_uart.sv"
    ]
    
    # Select iverilog simulator
    runner = get_runner("icarus")
    
    print("[COCOTB RUNNER] Compiling HDL sources...")
    # Build the simulator model
    runner.build(
        sources=sources,
        hdl_toplevel="apb_uart",
        build_dir=proj_path / "sim_cocotb",
        parameters={},
        build_args=["-g2012"],
        waves=True  # Generate waveforms
    )
    
    print("[COCOTB RUNNER] Launching simulation...")
    # Run the tests defined in test_uart.py
    runner.test(
        hdl_toplevel="apb_uart",
        test_module="test_uart",
        test_dir=proj_path / "tb" / "cocotb",
        waves=True
    )

if __name__ == "__main__":
    test_uart_runner()
