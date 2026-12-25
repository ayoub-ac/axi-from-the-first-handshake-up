#!/bin/bash
# serdes_try.sh - ser_link with other training words, and with a search that does not wait long enough (Chapter 21, WSL): bash tools/serdes_try.sh
out=results/text/serdes-try.txt; w=build/tmp/serdes_try; mkdir -p $w; : > $out
run() { r=$(nice -n 10 bash tools/xsim.sh tb_serdes $2 $3 tests/tb_serdes.vhd); l=$(echo "$r" | grep -o "locked [01]*"); c=$(echo "$r" | grep -o "counting [01]*"); echo "$1  $l  $c" | tee -a $out; }
for t in 2C 0F 33 55; do sed "s/x\"2C\"/x\"$t\"/" rtl/ser_link.vhd > $w/link.vhd; run "training word $t, SETTLE 4:" rtl/word_find.vhd $w/link.vhd; done
for s in 2 1; do sed "s/\(SETTLE *: positive := \)4/\1$s/" rtl/word_find.vhd > $w/find.vhd; run "training word 2C, SETTLE $s:" $w/find.vhd rtl/ser_link.vhd; done
rm -r $w
