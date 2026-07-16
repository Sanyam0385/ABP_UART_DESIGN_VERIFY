@echo off
cd /d "%~dp0.."
echo [RUN] Setting environment variables...
set COCOTB_IGNORE_PYTHON_REQUIRES=1
set PATH=C:\ProgramData\chocolatey\lib\iverilog\tools\bin;%PATH%

echo [RUN] Running cocotb verification suite...
python tb/cocotb/run_cocotb.py
if %errorlevel% neq 0 (
    echo [ERROR] Cocotb run failed!
) else (
    echo [SUCCESS] Cocotb run completed successfully!
)
pause
