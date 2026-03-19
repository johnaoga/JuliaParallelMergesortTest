#!/bin/bash
#SBATCH --job-name=bench_threaded
#SBATCH --output=%x_%j.out
#SBATCH --error=%x_%j.err
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=8
#SBATCH --time=00:30:00
#SBATCH --mem=16G

# ── Configuration ──────────────────────────────────────────────
N=${1:-10000000}
NTHREADS=${SLURM_CPUS_PER_TASK:-8}
# PROJECT_DIR is either exported by run_all.sh or derived from SLURM_SUBMIT_DIR
PROJECT_DIR="${PROJECT_DIR:-${SLURM_SUBMIT_DIR:-.}}"
export BENCH_OUTDIR="${PROJECT_DIR}/results"
export BENCH_RUN_ID="${SLURM_JOB_ID:-$$}"
export JULIA_NUM_THREADS="${NTHREADS}"

mkdir -p "${BENCH_OUTDIR}" "${PROJECT_DIR}/logs"

echo "=========================================="
echo "  SLURM Threaded Benchmark"
echo "  Job ID:    ${SLURM_JOB_ID}"
echo "  Node:      $(hostname)"
echo "  Threads:   ${NTHREADS}"
echo "  N:         ${N}"
echo "=========================================="

srun julia --project="${PROJECT_DIR}" \
     --threads="${NTHREADS}" \
     "${PROJECT_DIR}/src/bench_threaded.jl" "${N}"

echo "Job finished at $(date)"
