#!/bin/bash
# seeds.sh FIRST LAST SIM LOG : independent full-chip runs. Counts PASS lines, never exit codes alone.
set -u; F=$1; L=$2; S=$3; LOG=$4; : > $LOG; mkdir -p build/seeds
one() { python3 scripts/fwtool.py flash build/app.bin build/seeds/$1.hex $1 && timeout 600 $2 +seed=$1 +flash=build/seeds/$1.hex 2>&1 | grep -aE "^(PASS|FAIL)" || echo "FAIL seed $1 no result"; rm -f build/seeds/$1.hex; }
export -f one; seq $F $L | xargs -P 2 -I{} bash -c "one {} $S" >> $LOG
n=$((L-F+1)); p=$(grep -c "^PASS seed" $LOG); echo "full-chip seeds: $p of $n passed" | tee -a $LOG; [ "$p" = "$n" ]
