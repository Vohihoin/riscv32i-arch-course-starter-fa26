#!/usr/bin/env bash
set -euo pipefail

TOP="hart"
LIB="sky130_fd_sc_hd__tt_025C_1v80.lib"
OUT_DIR="reports"
SEEDS=(1 2 3 4 5)

mkdir -p "$OUT_DIR"
RTL_FILES=$(ls rtl/*.v | grep -v 'tb_memory.v' | tr '\n' ' ')

echo "=== 1. Running Yosys + SkyWater 130nm (Area) ==="
yosys -q -p "
    read_verilog $RTL_FILES;
    hierarchy -check -top $TOP;
    synth -top $TOP;
    dfflibmap -liberty $LIB;
    abc -liberty $LIB;
    clean;
    tee -o $OUT_DIR/area_sky130.rpt stat -liberty $LIB
"

AREA=$(grep "Chip area for top module" "$OUT_DIR/area_sky130.rpt" | tail -n 1)
echo "$AREA"

echo ""
echo "=== 2. Running Yosys (synth_ecp5) ==="
yosys -q -p "
    read_verilog $RTL_FILES;
    synth_ecp5 -top hart_wrap -json $OUT_DIR/${TOP}_ecp5.json
"

echo ""
echo "=== 3. Running nextpnr-ecp5 over 5 seeds (Fmax + Critical Path) ==="
FMAX_LIST=()

for seed in "${SEEDS[@]}"; do
    LOG="$OUT_DIR/nextpnr_seed_${seed}.rpt"
    nextpnr-ecp5 --85k --package CABGA381 \
        --json "$OUT_DIR/${TOP}_ecp5.json" \
        --seed "$seed" \
        --lpf-allow-unconstrained \
        --log "$LOG" > /dev/null 2>&1

    FMAX=$(grep "Max frequency for clock" "$LOG" | tail -n 1 | awk '{for(i=1;i<=NF;i++) if($i=="MHz") print $(i-1)}')
    echo "  Seed $seed: ${FMAX} MHz"
    FMAX_LIST+=("$FMAX")
done

MEDIAN_FMAX=$(printf "%s\n" "${FMAX_LIST[@]}" | sort -n | sed -n '3p')

echo ""
echo "========================================="
echo "  Median Fmax (ECP5, 5 seeds): ${MEDIAN_FMAX} MHz"
echo "  Sky130 Area:                 $AREA"
echo "  Full reports saved in:       $OUT_DIR/"
echo "========================================="
