#!/bin/bash
# ============================================================================
# Master script: submit all benchmarks to SLURM and then generate the report.
# Usage:  bash slurm/run_all.sh [N]
# ============================================================================
set -euo pipefail

N=${1:-10000000}
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

mkdir -p "${PROJECT_DIR}/logs" "${PROJECT_DIR}/results" "${PROJECT_DIR}/report"

echo "============================================================"
echo "  Julia Parallel Benchmarking Suite"
echo "  N = ${N}"
echo "  Project: ${PROJECT_DIR}"
echo "============================================================"
echo ""

# Submit jobs and capture job IDs
echo "Submitting serial benchmark …"
JID_SERIAL=$(sbatch --parsable --export=ALL,PROJECT_DIR="${PROJECT_DIR}" "${SCRIPT_DIR}/run_serial.sh" "${N}")
echo "  Job ID: ${JID_SERIAL}"

echo "Submitting threaded benchmark …"
JID_THREADED=$(sbatch --parsable --export=ALL,PROJECT_DIR="${PROJECT_DIR}" "${SCRIPT_DIR}/run_threaded.sh" "${N}")
echo "  Job ID: ${JID_THREADED}"

echo "Submitting distributed benchmark …"
JID_DISTRIBUTED=$(sbatch --parsable --export=ALL,PROJECT_DIR="${PROJECT_DIR}" "${SCRIPT_DIR}/run_distributed.sh" "${N}")
echo "  Job ID: ${JID_DISTRIBUTED}"

echo "Submitting hybrid benchmark …"
JID_HYBRID=$(sbatch --parsable --export=ALL,PROJECT_DIR="${PROJECT_DIR}" "${SCRIPT_DIR}/run_hybrid.sh" "${N}")
echo "  Job ID: ${JID_HYBRID}"

echo ""
echo "All benchmarks submitted."
echo "  Serial:      ${JID_SERIAL}"
echo "  Threaded:    ${JID_THREADED}"
echo "  Distributed: ${JID_DISTRIBUTED}"
echo "  Hybrid:      ${JID_HYBRID}"
echo ""

# Submit report generation as a dependent job
echo "Submitting report generation (runs after all benchmarks complete) …"
DEPS="afterok:${JID_SERIAL}:${JID_THREADED}:${JID_DISTRIBUTED}:${JID_HYBRID}"
JID_REPORT=$(sbatch --parsable \
    --dependency="${DEPS}" \
    --job-name=bench_report \
    --export=ALL,PROJECT_DIR="${PROJECT_DIR}" \
    --output="${PROJECT_DIR}/logs/report_%j.out" \
    --error="${PROJECT_DIR}/logs/report_%j.err" \
    --nodes=1 --ntasks=1 --cpus-per-task=1 \
    --time=00:15:00 --mem=4G \
    --wrap="julia --project=${PROJECT_DIR} ${PROJECT_DIR}/src/generate_report.jl")
echo "  Report Job ID: ${JID_REPORT}"

echo ""
echo "Monitor with:  squeue -u \$USER"
echo "Results will be in: ${PROJECT_DIR}/results/"
echo "Report will be in:  ${PROJECT_DIR}/report/"
