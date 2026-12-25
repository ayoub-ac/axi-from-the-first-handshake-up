#!/bin/bash
# xsim.sh top file ... - a test bench with the simulator of Vivado, for primitives whose models are only there (WSL, from the folder of the volume)
export LOCPATH=$HOME/.locale LC_ALL=en_US.UTF-8 LD_LIBRARY_PATH=$HOME/vivado-libs PATH=$HOME/Xilinx/2025.2/Vivado/bin:/usr/bin:/bin
top=$1; shift; files=$(realpath "$@"); w=$(mktemp -d); cd "$w" || exit 1
xvhdl --2008 $files > a.txt 2>&1 || { grep ERROR a.txt; exit 1; }
xelab -L unisim -L secureip $top -s t > b.txt 2>&1 || { grep ERROR b.txt; exit 1; }
xsim t -R > c.txt 2>&1; grep "@@\|rror\|Fail" c.txt | sort -u; cd /; rm -r "$w"
