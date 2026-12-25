# AXI from the First Handshake Up — example code

Companion code for the book **AXI from the First Handshake Up** by Marcus Kellner: streams, AXI4 bursts, a DMA with descriptors, and the links between chips (SPI, I2C, a packet format for serial lines, source-synchronous data, Ethernet with UDP), all in VHDL, with tests and proofs.

One project uses everything: a recorder with two channels of a million samples per second each. It sends its packets over Ethernet to a PC (Arty A7-35), or writes them into the memory of a processor (Arty Z7-20).

Everything runs on a PC, without a board. The listings of the book come from these files, and each has the name of its file.

## What you need

- Linux, or Windows with WSL. The book uses Ubuntu 26.04.
- [OSS CAD Suite](https://github.com/YosysHQ/oss-cad-suite-build): GHDL, cocotb, Yosys and SymbiYosys.
- Three Python packages in the same environment: `pip install cocotbext-axi cocotbext-eth scapy`.
- For the programs in C: a GCC for the Cortex-A9 (`gcc-arm-none-eabi`), and AMD's emulator, built once:

```sh
sudo apt install build-essential git ninja-build meson pkg-config flex bison python3-venv \
     device-tree-compiler libglib2.0-dev libpixman-1-dev libfdt-dev libslirp-dev libgcrypt20-dev zlib1g-dev
bash lab/setup.sh
```

- Only for the bitstreams, the sizes and the serializer of Chapter 21: Vivado (the book uses 2025.2; the free edition is enough), and Digilent's [board files](https://github.com/Digilent/vivado-boards) for the Arty Z7-20 in `build/tmp/boards`.

## Quick start

```sh
git clone https://github.com/ayoub-ac/axi-from-the-first-handshake-up.git
cd axi-from-the-first-handshake-up
source ~/oss-cad-suite/environment

python3 tools/sim.py axis_fifo axi_write          # the tests of two blocks
python3 tools/sim.py                              # all of them (some minutes)
python3 tools/prove.py                            # the proofs
python3 tools/run.py loop record                  # programs beside the VHDL, on the emulated Zynq
python3 lab/live.py 12 live                       # ping and UDP between Linux and the recorder in the simulator

bash tools/a7.sh                                  # the recorder for the Arty A7-35 with Vivado
bash tools/z7.sh                                  # the recorder for the Arty Z7-20
```

The programs `amd`, `amd_parts` and `amd_long` (Chapter 16) run together with the real AXI DMA of AMD. Vivado makes its netlist once: `bash tools/viv.sh tools/vendor.tcl`. All other programs do not need Vivado.

The blocks in `rtl/bugs/` and `sw/bugs/` are wrong on purpose: they belong to Chapter 26.

## Layout

| Folder | What |
|---|---|
| `rtl/` | The blocks: streams (`axis_`), memory (`axi_`), DMA, links, Ethernet, UDP, and both recorders with their constraints |
| `formal/` | The rules for the proofs |
| `tests/` | `catalog.py`, the list of all tests, proofs and programs, and the tests in Python |
| `sw/` | The programs for the Cortex-A9: drivers for the DMA and a small library without vendor code |
| `pc/` | The program that receives the samples |
| `lab/` | The laboratory: an emulated Zynq connected with the simulator, and a network between Linux and the simulator. Its README says what is different from the chip |
| `tools/` | Runners, scripts for Vivado, a generator for register maps |
| `results/` | What the scripts have measured for the book |

`rtl/axi_xbar.vhd`, `rtl/dma_map.vhd`, `rtl/one_map.vhd`, `sw/dma.h` and `sw/one.h` are written by scripts (`tools/xbar_top.py`, `tools/regmap.py`).

## On a board

The designs were simulated, and Vivado has built them for the two boards. They were not measured on hardware for the book. Appendix B has the pins and a list of first steps.

## Errata and questions

Corrections to the book are listed in this repository's [issues](https://github.com/ayoub-ac/axi-from-the-first-handshake-up/issues). If you find an error in the book or the code, please open an issue with the page or listing number.

## License

The code is released under the [MIT license](LICENSE). The emulator, the Python packages and the files that Vivado writes have their own licenses and are not part of this repository.

AMBA, AXI, Arm and Cortex are trademarks of Arm Limited. AMD, Vivado, Zynq and Artix are trademarks of Advanced Micro Devices, Inc. Arty is a product of Digilent. This project is independent and is not affiliated with, endorsed by, or sponsored by these companies.
