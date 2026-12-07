# openfpga-gp32

Game Park **GP32** (Samsung S3C2400X01 / ARM920T) FPGA core for **Analogue Pocket** (openFPGA), built on the shared [`GP32_MiSTer`](https://github.com/greivax/GP32_MiSTer) RTL submodule.

## Features
- **CPU & MMU:** 5-stage pipelined ARMv4T (`gp32_arm9`) with full ARM920T MMU, 64-entry TLB, and split 16 KB I-Cache + 16 KB D-Cache.
- **Display:** S3C2400X LCD controller running in streaming 2-line ping-pong `240×320` portrait mode (`NO_ROT_FB=1`), rotated 90° CCW (`"rotation": 270`) by Analogue Pocket's hardware scaler to crisp 4:3 `320×240` landscape (`1600×1200` 5× integer scale on Pocket's `1600×1440` panel).
- **Storage & Loading:**
  - **Slot 0 — Optional BIOS (`gp32_bios.bin`):** Place a 512 KB GP32 BIOS (e.g. EuroFW / Slubman / Official) in `/Assets/gp32/common/gp32_bios.bin`.
  - **Slot 1 — Program (`.fxe` / `.gxb`):** Direct Quick-Boot sideloading with hardware FXE XOR decryption and built-in SWI/IRQ stub (no BIOS required for homebrew!).
  - **Slot 2 — SmartMedia (`.smc`):** On-demand hot-swappable 512-byte sector read/write bridge (`deferload: true`) directly to microSD supporting 4/8/16/32/64/128 MB SmartMedia images (raw 512B/page, raw 528B/page, and MAME/GeePee32 Format-2).
- **Hardware Accuracy:** Passes `16/16` deterministic tests (`ARCH CRC: D6DBD3E6`) in `gp32_testrom.fxe` — bit-for-bit identical to real GP32 BLU & GP32 FLU hardware.
- **Audio & Peripherals:** 48 kHz 16-bit stereo I2S audio (UDA1330ATS L3 volume/mute), 4-channel DMA, 5 PWM timers, INTC, Watchdog Timer, and live BCD RTC synced from Pocket OS.
- **Interact Menu Settings:** Soft Reset, Cold Reset (Boot BIOS), 8 MB / 32 MB SDRAM mode, FXE Quick-Boot toggle, Use BIOS ROM with FXE toggle, CPU Turbo (66.67 MHz), and Mute Audio.

## Installation (Analogue Pocket SD Card)
1. Download the latest release zip (or copy the contents of `dist/`: `Assets/`, `Cores/`, `Platforms/`) directly to the root of your Analogue Pocket microSD card.
2. Place your `.fxe` / `.gxb` files, `.smc` SmartMedia images, and optional `gp32_bios.bin` into `/Assets/gp32/common/`.
3. On Analogue Pocket, open **openFPGA → Handheld → GP32**.

## FPGA Resource & Timing Summary (`5CEBA4F23C8`)
- **Master Clock (`clk_sys`):** `66.6667 MHz` (derived from `74.25 MHz` via Cyclone V fractional PLL; `ce_pix = 6.6667 MHz` exact `/10`)
- **Logic Utilization:** `13,981 / 18,480 ALMs (76%)`
- **Block RAM (M10K):** `58 / 308 blocks (19%)` (`345,088` bits)
- **DSP Blocks:** `8 / 66 (12%)`
- **Multicorner Timing (Slow 1100mV 85°C / Fast 0°C):** Setup Slack `+0.219 ns`, Hold Slack `+0.123 ns`, **`TNS = 0.000`** across all corners.

## Building from Source
```bash
git clone --recursive https://github.com/greivax/openfpga-gp32.git
cd openfpga-gp32/src/fpga
quartus_sh --flow compile ap_core
python3 ../../tools/reverse_rbf.py output_files/ap_core.rbf ../../dist/Cores/greivax.GP32/bitstream.rbf_r
```
