# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

FPGA side of the Tezuka firmware (imported with its history from the maia-sdr fork, `maia-hdl/`): Amaranth HDL cores (`maia_hdl/`), their Vivado IP packaging (`ip/`), and Vivado block designs (`projects/`) that combine them with ADI's AD9361 reference HDL for a range of Zynq-7010/7020 boards. The bitstreams go to `../board/tezuka/<board>/bitstream/` of this repository.

The git root is the parent directory (`tezuka_fw`). `maia-httpd`, `maia-kmod` and `maia-wasm` stay in the maia-sdr fork, which tezuka_fw builds as pinned packages. There is no CI for this directory yet (maia-sdr had `.github/workflows/maia-hdl.yml`).

## Environment

```bash
source sourceme.first       # Vivado 2026.2 + oss-cad-suite (yosys) + ADI_IGNORE_VERSION_CHECK
source sourceme2025.first   # same with Vivado 2025.2
```

Verilog generation and the cocotb tests need `yosys` on `PATH`, which these scripts provide. The pure Amaranth tests do not need Vivado.

Submodules: `adi-hdl` (projects), `XilinxUnisimLibrary` (several cocotb tests), `dvb_fpga` (DVB-S2 encoder, needed by boards that enable `dvb`). Local changes to `dvb_fpga` are kept as patches in `patches/dvb_fpga/`, not committed in the submodule; after a submodule update run `make patch-dvb_fpga`. `dvb_fpga` has nested submodules (`third_party/hdl_string_format`, `third_party/fpga_cores` and its own `dependencies/hdl_string_format`): init it with `--recursive`, or Vivado stops in `add_dvbs2_files` with `no files matched glob pattern ...str_format_pkg.vhd`.

## Commands

Run from this directory.

```bash
# Amaranth unit tests (full run takes several minutes)
python3 -m unittest
python3 -m unittest test.test_fft                              # one file
python3 -m unittest test.test_fft.TestR2SDF.test_model         # one test

# cocotb tests (Amaranth -> Verilog -> Icarus); one directory per test
make -C test_cocotb
make -C test_cocotb/dma
grep --include=results.xml -r -e failure test_cocotb           # make does not fail on test failures

# Style check (was done by the maia-sdr CI)
pycodestyle --exclude adi-hdl/,dvb_fpga/,XilinxUnisimLibrary/ .

# Verilog only, no Vivado (configs are the functions in maia_hdl/configs.py)
python3 -m maia_hdl.maia_sdr --config maia_iio_lite out.v

# IP cores (generate Verilog, then package with Vivado)
make -C ip/symfront
make -C ip/maia-sdr maia_iio_lite                              # one config

# Full bitstream for one board / for all boards listed in projects/Makefile
PROJECT_NAME=fishball7020 make -C projects/tezuka   # environment, not a make argument (see Pitfalls)
make -C projects
```

A project build always rebuilds every core in `ip/` first, then runs Vivado (log in `<board>_vivado.log`), then `install` copies the `.xsa` into `../board/tezuka/<board>/bitstream/` (`DEST` in the project Makefile, relative to this repository).

Verilog testbenches for the hand-written modules are in `projects/common/tb/` and `projects/common/sim/`; most have their `iverilog` command in the header comment.

## Amaranth cores (`maia_hdl/`)

`MaiaSDR` in `maia_sdr.py` is the main core. RX IQ (12 bits, `sampling` domain) crosses into `sync` and feeds:

- `DDC` (mixer + 3 FIR decimation stages), whose output also leaves the core as `decim_*`. This is a fork addition: the block design feeds it to the IIO RX path.
- `Spectrometer` (FFT + integrator -> AXI3 DMA) and `Recorder` (packer -> AXI3 DMA). The `use_ddc_out` register bit switches **both** between raw ADC samples and the DDC output.
- With `Enable_RawFFT` in the config, an FFT stream output in natural bin order, with bin 0 of each frame replaced by a `0x7F47` marker.

Conventions across cores:

- Clock domains: `s_axi_lite` (registers), `sampling` (ADC), `sync` (processing), and `clk2x` / `clk3x`, which are synchronous multiples of `sync` used to time-share DSPs and BRAMs. Modules using them take a `common_edge` signal from `ClkNxCommonEdge`.
- Samples travel with a one-cycle `strobe`; there is generally no backpressure.
- Registers are declared with `Registers` / `Register` / `Field` (`register.py`) behind `Axi4LiteRegisterBridge`, with `RegisterCDC` to reach another domain.
- Generate synthesis Verilog with `platform=PlutoPlatform()`. It selects the Xilinx CDC synchronizers, which carry the `amaranth.vivado.false_path` attributes matched by the `.xdc` files in `ip/`.
- The other cores (`symfront`, `iqburst`, `modulator`, `dvbs2rx`...) are separate IPs: `ip/<name>/Makefile` runs `python3 -m maia_hdl.<module> generate -t v ...` and then `package_ip.tcl`. All of them use `_version` from `maia_sdr.py` as IP version.
- `symfront.py` must stay bit-exact with `symfront_model.py`; `test/test_symfront.py` checks it.

The `maia_sdr.py` register map is an interface with maia-httpd, in the maia-sdr fork. After changing it, run `python3 generate_maia_sdr_svd.py`, put the SVD in `maia-httpd/maia-pac/svd/` of maia-sdr and regenerate the crate with `svd2rust` (see the `maia-pac` README).

## Vivado projects (`projects/`)

All boards are built from the single project `projects/tezuka`, selected by `PROJECT_NAME`:

- `system_project.tcl` maps the board to its FPGA part and sets the implementation strategy.
- `system_bd.tcl` sets per-board feature variables (`lvds`, `dac_dds`, `vctcxo`, `txfir`, `dvb`, `symfront`, `uart16550`...), then sources the fragments in `projects/common/*.tcl`. Features are tested with `info exists`, so disable one by not setting it, not by setting it to 0.
- `projects/boards/<board>/` has `ps7.tcl`, `ports.tcl`, `system_top.v`, `system_constr.xdc` and optional clock-correction scripts.

To add a board: create its directory, add a case to the `switch` in both `system_project.tcl` and `system_bd.tcl`, and add it to `PROJECTS` in `projects/Makefile` (`pciesdr7010` and `opensdrlab7010mini` are not in that list, so they are only built by name).

The order of the fragments matters: each one disconnects nets made by earlier ones (`ad_disconnect`) and inserts itself. For RX:

```
xilinx_ad9361.tcl -> maiafirtoiq.tcl (mux_decim_i/q: ADC or Maia DDC)
                  -> cs12_cs8.tcl (cs12_8mux_chan0/1: 16, 12 or 8 bit packing)
                  -> symfront.tcl (between mux_decim and cs12_8mux)
```

`dvb.tcl` does the same on the TX DMA path (diagram in its header).

`maia.tcl` instantiates the `maia_iio_lite` config of the core, or `maia_iio_lite_fft` if `fftraw` is set. The DMA buffer addresses in `configs.py` are fixed DDR addresses, so they must match the memory reserved by the firmware.

`projects/tezuka_sync` is a copy of `tezuka` for multi-board sample synchronization on fishball7020 (`sync` + `iqburst`, `system_top_sync.v`). Changes to `tezuka` scripts are not shared with it.

AXI-Lite addresses (software depends on them):

| Address | Cell |
|---|---|
| `0x40000000` | `myiqburst` |
| `0x42C00000` | `miniserial` (16550 or uartlite) |
| `0x43C00000` | VCTCXO control |
| `0x43C01000` / `0x43C02000` / `0x43C03000` | DVB `switchdest` / `switchfir` / `switchsrc` |
| `0x43C10000` | DVB-S2 encoder |
| `0x43C20000` | `dvbs2_symfront` |
| `0x79020000` | `axi_ad9361` |
| `0x7C400000` / `0x7C420000` | ADC / DAC DMA |
| `0x7C430000` | `axi_spi` (spiquad) |
| `0x7C460000` | `maia_sdr` |

## Pitfalls

- `.gitignore` excludes `*.v` except under `projects/` (project dirs, `boards/*`, `common`, `common/*`) and `test_cocotb/*/`. A hand-written `.v` anywhere else is silently untracked.
- A new hand-written Verilog module must be added with `add_files` in `projects/common/xilinx_init.tcl` before a fragment can use it with `create_bd_cell -type module -reference`.
- Two files define module `cs12_8mux`: the build uses `cs12_cs8mux.v`, not `cs12_8mux.v`. Likewise `mux_enable` comes from `mux_enable.v`, not `mux_enable_clk.v`.
- The working tree has many experimental variants (`* copy*`, `*_nofifo.tcl`, `*_OK*`, `topfft256.py`...). Check what `system_bd.tcl` sources or what an `ip/*/Makefile` runs before editing a file.
- `hold_fix.tcl` runs `route_design` a second time on purpose, as a workaround for a Vivado 2025 hold-fixing bug.
- Pass `PROJECT_NAME` through the environment, not as a make argument: `project-xilinx.mk` turns any command-line variable into a parameter build directory (`PROJECTNAME<board>/`) and `xilinx_init.tcl` then fails at `open_bd_design`.
