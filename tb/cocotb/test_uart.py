import cocotb
from cocotb.triggers import RisingEdge, Timer, FallingEdge
from cocotb.clock import Clock
import random

# ==============================================================================
# APB Transaction & Driver
# ==============================================================================
class APBTransaction:
    def __init__(self, addr=0, data=0, write=False):
        self.addr = addr
        self.data = data
        self.write = write
        self.rdata = 0

class APBDriver:
    def __init__(self, dut):
        self.dut = dut
        
    async def reset(self):
        self.dut.presetn.value = 0
        self.dut.psel.value = 0
        self.dut.penable.value = 0
        self.dut.pwrite.value = 0
        self.dut.paddr.value = 0
        self.dut.pwdata.value = 0
        await RisingEdge(self.dut.pclk)
        await RisingEdge(self.dut.pclk)
        self.dut.presetn.value = 1
        await RisingEdge(self.dut.pclk)
        await RisingEdge(self.dut.pclk)

    async def send(self, trans):
        # Setup Phase
        await RisingEdge(self.dut.pclk)
        self.dut.psel.value = 1
        self.dut.penable.value = 0
        self.dut.paddr.value = trans.addr
        self.dut.pwrite.value = 1 if trans.write else 0
        if trans.write:
            self.dut.pwdata.value = trans.data
        else:
            self.dut.pwdata.value = 0
            
        # Access Phase
        await RisingEdge(self.dut.pclk)
        self.dut.penable.value = 1
        
        # Wait for pready (zero-wait-state pready is 1, so this is quick)
        await RisingEdge(self.dut.pclk)
        while self.dut.pready.value == 0:
            await RisingEdge(self.dut.pclk)
            
        # Capture read data if applicable
        if not trans.write:
            trans.rdata = int(self.dut.prdata.value)
            
        self.dut.psel.value = 0
        self.dut.penable.value = 0

# ==============================================================================
# UART Serial Monitor & Decoders
# ==============================================================================
class UARTMonitor:
    def __init__(self, dut, callback):
        self.dut = dut
        self.callback = callback
        
    async def monitor_tx(self):
        while True:
            # Wait for falling edge on tx (start bit)
            await FallingEdge(self.dut.tx)
            
            # Read current divisor value from DUT register
            div = int(self.dut.u_apb_slave.baud_div_reg.value)
            
            # Wait half a bit period to align to center of start bit
            for _ in range(div // 2):
                await RisingEdge(self.dut.pclk)
                
            if int(self.dut.tx.value) == 0:  # Valid start bit detected
                data = 0
                for i in range(8):
                    # Wait for center of next bit
                    for _ in range(div):
                        await RisingEdge(self.dut.pclk)
                    bit = int(self.dut.tx.value)
                    data |= (bit << i)
                
                # Wait for stop bit
                for _ in range(div):
                    await RisingEdge(self.dut.pclk)
                    
                if int(self.dut.tx.value) == 1:  # Valid stop bit
                    self.callback(data)
                else:
                    self.dut._log.warning("UART Monitor: TX framing error detected!")

# ==============================================================================
# Verification Scoreboard
# ==============================================================================
class Scoreboard:
    def __init__(self):
        self.expected_tx = []
        self.errors = 0
        
    def add_expected(self, val):
        self.expected_tx.append(val)
        
    def check_actual(self, val):
        if not self.expected_tx:
            print(f"[SCOREBOARD ERROR] Unexpected serial TX byte: 0x{val:02X}")
            self.errors += 1
            return
        expected = self.expected_tx.pop(0)
        if val == expected:
            print(f"[SCOREBOARD PASS] Observed TX: 0x{val:02X} matches Expected: 0x{expected:02X}")
        else:
            print(f"[SCOREBOARD ERROR] Mismatch! Observed TX: 0x{val:02X}, Expected: 0x{expected:02X}")
            self.errors += 1

# ==============================================================================
# Helper Loopback task
# ==============================================================================
async def loopback_loop(dut):
    # Connects tx back to rx in python simulation domain
    while True:
        await RisingEdge(dut.pclk)
        dut.rx.value = dut.tx.value

# ==============================================================================
# Cocotb Testcases
# ==============================================================================
@cocotb.test()
async def test_uart_basic(dut):
    """Basic transmission and reception loopback test"""
    # Start clock generator (50MHz)
    cocotb.start_soon(Clock(dut.pclk, 20, unit="ns").start())
    # Start external serial loopback simulation
    cocotb.start_soon(loopback_loop(dut))
    
    scb = Scoreboard()
    drv = APBDriver(dut)
    mon = UARTMonitor(dut, scb.check_actual)
    
    # Start the serial monitor
    cocotb.start_soon(mon.monitor_tx())
    
    # Reset DUT
    await drv.reset()
    
    # 1. Configure divisor = 16
    await drv.send(APBTransaction(addr=0x04, data=16, write=True))
    
    # 2. Enable UART (CTRL = 3'b111 = 0x7)
    await drv.send(APBTransaction(addr=0x00, data=0x07, write=True))
    
    # 3. Write 0xA5 to TX_DATA
    scb.add_expected(0xA5)
    await drv.send(APBTransaction(addr=0x08, data=0xA5, write=True))
    
    # 4. Poll status register for rx_valid (bit 1)
    status_val = 0
    for _ in range(500):
        tr = APBTransaction(addr=0x10, write=False)
        await drv.send(tr)
        status_val = tr.rdata
        if (status_val & 0x2) != 0:
            break
        await Timer(100, unit="ns")
        
    assert (status_val & 0x2) != 0, "rx_valid flag did not assert!"
    
    # 5. Read RX_DATA
    tr_read = APBTransaction(addr=0x0C, write=False)
    await drv.send(tr_read)
    print(f"[COCOTB] Read RX_DATA: 0x{tr_read.rdata:02X}")
    assert tr_read.rdata == 0xA5, f"RX Data mismatch: 0x{tr_read.rdata:02X} != 0xA5"
    
    # 6. Verify rx_valid is cleared
    tr_status2 = APBTransaction(addr=0x10, write=False)
    await drv.send(tr_status2)
    assert (tr_status2.rdata & 0x2) == 0, "rx_valid flag did not clear after read!"
    
    # 7. Write another byte 0x5A
    scb.add_expected(0x5A)
    await drv.send(APBTransaction(addr=0x08, data=0x5A, write=True))
    
    # Poll status
    for _ in range(500):
        tr = APBTransaction(addr=0x10, write=False)
        await drv.send(tr)
        status_val = tr.rdata
        if (status_val & 0x2) != 0:
            break
        await Timer(100, unit="ns")
        
    assert (status_val & 0x2) != 0, "rx_valid flag did not assert for 0x5A!"
    
    # Read RX_DATA
    tr_read2 = APBTransaction(addr=0x0C, write=False)
    await drv.send(tr_read2)
    print(f"[COCOTB] Read RX_DATA: 0x{tr_read2.rdata:02X}")
    assert tr_read2.rdata == 0x5A, f"RX Data mismatch: 0x{tr_read2.rdata:02X} != 0x5A"
    
    assert scb.errors == 0, "Scoreboard flagged errors during basic test!"
    print("[COCOTB PASS] Basic test completed successfully.")


@cocotb.test()
async def test_uart_random_stress(dut):
    """Stress test with 20 back-to-back randomized transfers and divisor changes"""
    # Start clock generator (50MHz)
    cocotb.start_soon(Clock(dut.pclk, 20, unit="ns").start())
    cocotb.start_soon(loopback_loop(dut))
    
    scb = Scoreboard()
    drv = APBDriver(dut)
    mon = UARTMonitor(dut, scb.check_actual)
    
    cocotb.start_soon(mon.monitor_tx())
    await drv.reset()
    
    num_loops = 20
    for i in range(num_loops):
        rand_div = random.randint(4, 32)
        rand_data = random.randint(0, 255)
        
        # Re-configure divisor
        await drv.send(APBTransaction(addr=0x04, data=rand_div, write=True))
        # Enable UART
        await drv.send(APBTransaction(addr=0x00, data=0x07, write=True))
        
        # Write TX_DATA
        scb.add_expected(rand_data)
        await drv.send(APBTransaction(addr=0x08, data=rand_data, write=True))
        print(f"[COCOTB STRESS {i+1}/{num_loops}] Sent 0x{rand_data:02X} with BAUD_DIV = {rand_div}")
        
        # Poll rx_valid
        status_val = 0
        for _ in range(1000):
            tr = APBTransaction(addr=0x10, write=False)
            await drv.send(tr)
            status_val = tr.rdata
            if (status_val & 0x2) != 0:
                break
            await Timer(50, unit="ns")
            
        assert (status_val & 0x2) != 0, "rx_valid did not assert during stress!"
        
        # Read RX_DATA
        tr_read = APBTransaction(addr=0x0C, write=False)
        await drv.send(tr_read)
        assert tr_read.rdata == rand_data, f"RX Data mismatch: 0x{tr_read.rdata:02X} != 0x{rand_data:02X}"
        
    assert scb.errors == 0, "Scoreboard flagged errors during stress test!"
    print("[COCOTB PASS] Random stress test completed successfully.")
