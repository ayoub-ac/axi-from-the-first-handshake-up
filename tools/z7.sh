cd "$(dirname "$0")/.."
bash tools/viv.sh tools/z7.tcl $(cd tests; python3 -c "from catalog import Z7; print(*Z7)")
