#!/bin/bash
# ============================================================================
# Local test runner (no SLURM needed).
# Runs all four benchmarks sequentially on the current machine,
# then generates the LaTeX report.
#
# Usage:  bash run_local.sh [N]
# ============================================================================
set -euo pipefail

N=${1:-1000000}
PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export BENCH_OUTDIR="${PROJECT_DIR}/results"
export BENCH_RUN_ID="local_$(date +%s)"

mkdir -p "${BENCH_OUTDIR}" "${PROJECT_DIR}/report"

echo "============================================================"
echo "  Local Benchmark Runner"
echo "  N = ${N}"
echo "============================================================"
echo ""

echo "──── 1/4  Serial ────"
julia --project="${PROJECT_DIR}" \
      "${PROJECT_DIR}/src/bench_serial.jl" "${N}"
echo ""

echo "──── 2/4  Threaded ($(nproc 2>/dev/null || sysctl -n hw.ncpu) threads) ────"
julia --project="${PROJECT_DIR}" \
      --threads=auto \
      "${PROJECT_DIR}/src/bench_threaded.jl" "${N}"
echo ""

echo "──── 3/4  Distributed ────"
julia --project="${PROJECT_DIR}" \
      "${PROJECT_DIR}/src/bench_distributed.jl" "${N}"
echo ""

echo "──── 4/4  Hybrid ────"
julia --project="${PROJECT_DIR}" \
      --threads=auto \
      "${PROJECT_DIR}/src/bench_hybrid.jl" "${N}"
echo ""

echo "──── Generating report ────"
julia --project="${PROJECT_DIR}" \
      "${PROJECT_DIR}/src/generate_report.jl"
echo ""

echo "============================================================"
echo "  All done!"
echo "  Results: ${BENCH_OUTDIR}/"
echo "  Report:  ${PROJECT_DIR}/report/benchmark_report.tex"
echo "============================================================"
