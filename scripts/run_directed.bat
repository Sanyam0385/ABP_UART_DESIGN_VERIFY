@echo off
:: Get the directory of this script and cd to project root
cd /d "%~dp0.."
echo [RUN] Creating simulation directory...
if not exist sim_dir mkdir sim_dir
cd sim_dir

echo [RUN] Compiling RTL and Testbench with iverilog...
iverilog -g2012 -o sim_directed.vvp -I ../rtl ../rtl/uart_tx.sv ../rtl/uart_rx.sv ../rtl/apb_slave_fsm.sv ../rtl/apb_uart.sv ../tb/directed/tb_directed.sv
if %errorlevel% neq 0 (
    echo [ERROR] Compilation failed!
    exit /b %errorlevel%
)

echo [RUN] Running simulation with vvp...
vvp sim_directed.vvp
if %errorlevel% neq 0 (
    echo [ERROR] Simulation failed!
    exit /b %errorlevel%
)

echo [RUN] Simulation completed successfully!
pause
