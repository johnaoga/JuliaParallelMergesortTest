#!/bin/bash
#SBATCH --job-name=bench_serial
#SBATCH --output=%x_%j.out
#SBATCH --error=%x_%j.err
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=1
#SBATCH --time=00:30:00
#SBATCH --mem=8G

# ── Configuration ──────────────────────────────────────────────
N=${1:-10000000}
# PROJECT_DIR is either exported by run_all.sh or derived from SLURM_SUBMIT_DIR
PROJECT_DIR="${PROJECT_DIR:-${SLURM_SUBMIT_DIR:-.}}"
export BENCH_OUTDIR="${PROJECT_DIR}/results"
export BENCH_RUN_ID="${SLURM_JOB_ID:-$$}"

mkdir -p "${BENCH_OUTDIR}" "${PROJECT_DIR}/logs"

echo "=========================================="
echo "  SLURM Serial Benchmark"
echo "  Job ID:    ${SLURM_JOB_ID}"
echo "  Node:      $(hostname)"
echo "  N:         ${N}"
echo "=========================================="

srun julia --project="${PROJECT_DIR}" \
     "${PROJECT_DIR}/src/bench_serial.jl" "${N}"

echo "Job finished at $(date)"
