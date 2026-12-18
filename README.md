# robot-fpga

FPGA (programmable logic) design for the PYNQ-Z2 robot: quadrature encoder
interfaces and motor PWM drivers, exposed as memory-mapped registers for the
Rust HAL.

> **Status: first draft.** The SystemVerilog has not yet been simulated or
> tested on hardware. The testbenches print expected-vs-actual values; run
> them before relying on any behavior documented here.

## Layout

```
robot-fpga/
├── encoder/
│   ├── quad_filter.sv       2-FF synchronizer + debounce/glitch filter (per channel)
│   ├── quad_decoder.sv      x4 quadrature decoder (step up/down/error pulses)
│   ├── encoder_if.sv        32-bit signed count + registers (one encoder)
│   ├── encoders_top.sv      two encoders on one register bus
│   └── tb_encoder_if.sv     testbench
└── pwm-side/
    ├── pwm_gen.sv           signed-duty PWM core
    ├── motor_pwm_if.sv      registers + safety watchdog (one motor)
    ├── motors_top.sv        two motors on one register bus
    └── tb_motor_pwm_if.sv   testbench
```

## Assumptions (change if your setup differs)

| Item | Assumed value |
|---|---|
| Fabric clock | 50 MHz |
| Encoder | Taiss optical, 600 P/R, A/B channels (no index used) |
| Encoder resolution | x4 decoding = 2400 counts per wheel revolution |
| Motor driver | H-bridge with two inputs (IN1/IN2), sign-magnitude drive |
| PWM frequency | 20 kHz (period = 2500 clocks) |
| Bus | Generic address / write-enable / data interface (wrap to AXI-Lite for the Zynq PS) |

Encoder inputs must be level-shifted to the FPGA I/O voltage, and may need
pull-ups if the encoder outputs are open-collector.

## Register maps

All registers are 32-bit words. Offsets are byte offsets from the block's base
address, which is set by the AXI/address map in Vivado.

### Encoders (`encoders_top`)

Encoder 0 (left) at `0x00`–`0x0F`, encoder 1 (right) at `0x10`–`0x1F`.

| Offset | Name | Access | Description |
|---|---|---|---|
| 0x0 | COUNT | R | Signed 32-bit position count (2400 per wheel revolution) |
| 0x4 | CTRL | W | bit0: write 1 to zero COUNT. bit1: write 1 to clear the error flag |
| 0x8 | STATUS | R | bit0: last direction (1 = forward, 0 = backward). bit1: sticky error (illegal A/B transition seen) |
| 0xC | FILTER | R/W | Glitch filter threshold in clocks (default 16, about 320 ns at 50 MHz) |

Forward is the Gray sequence A,B = 00 → 01 → 11 → 10. If a wheel counts the
wrong way, swap its A/B pins or negate the count in software.

### Motors (`motors_top`)

Motor 0 (left) at `0x00`–`0x1F`, motor 1 (right) at `0x20`–`0x3F`.

| Offset | Name | Access | Description |
|---|---|---|---|
| 0x00 | DUTY | R/W | Signed 16-bit. +N forward, -N reverse, 0 coast. ±PERIOD = 100%. Clamped to ±PERIOD. Writing it also resets the watchdog |
| 0x04 | CTRL | R/W | bit0: ENABLE (resets to 0 = motor off). bit1: write 1 to clear watchdog fault |
| 0x08 | STATUS | R | bit0: output active (enabled and no fault). bit1: watchdog fault (sticky) |
| 0x0C | PERIOD | R/W | PWM period in clocks (default 2500) |
| 0x10 | DEADTIME | R/W | Off-periods inserted when direction reverses (default 1) |
| 0x14 | WDOG | R/W | Watchdog timeout in PWM periods (default 2000, about 100 ms at 20 kHz). 0 disables |

Outputs per motor: `in1`, `in2` (to the H-bridge) and `drv_en` (driver enable).

Safety behavior:
- Motors are off after reset (ENABLE = 0).
- Duty changes are latched only at PWM period boundaries.
- On a direction reversal the outputs go off for DEADTIME full periods first.
- If DUTY is not written for WDOG periods, the motor is shut off until software
  clears the fault (CTRL bit1) and enables again.

## Using it from Rust

- Use `read_volatile` / `write_volatile` on the mapped addresses.
- Read COUNT as `i32`. Write DUTY as the 16-bit signed value (sign-extended in a `u32`/`i32`).
- Write DUTY at least once per watchdog window, even if the value is unchanged.
- Keep these offsets in one place in the HAL so a register change touches one file.

## Simulation

Any SystemVerilog simulator works (Vivado xsim, Questa, Xcelium, or
`iverilog -g2012`). Example:

```
iverilog -g2012 -o enc_tb encoder/*.sv && vvp enc_tb
iverilog -g2012 -o pwm_tb pwm/*.sv && vvp pwm_tb
```

Expected output is documented in each testbench's `$display` lines.

## TODO

- [ ] Simulate both testbenches and fix any issues
- [ ] Wrap the register bus in AXI-Lite for the Zynq PS
- [ ] Add pin constraints (XDC) for the encoder and motor pins
- [ ] Test on hardware with the Rust HAL
- [ ] Optional: encoder index (Z) channel, active braking, direction-invert bits
