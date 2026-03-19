#!/bin/bash
#SBATCH --job-name=bench_distributed
#SBATCH --output=logs/distributed_%j.out
#SBATCH --error=logs/distributed_%j.err
#SBATCH --nodes=2
#SBATCH --ntasks=8
#SBATCH --cpus-per-task=1
#SBATCH --time=00:30:00
#SBATCH --mem-per-cpu=4G

# ── Configuration ──────────────────────────────────────────────
N=${1:-10000000}
PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export BENCH_OUTDIR="${PROJECT_DIR}/results"
export BENCH_RUN_ID="${SLURM_JOB_ID:-$$}"

mkdir -p "${BENCH_OUTDIR}" "${PROJECT_DIR}/logs"

echo "=========================================="
echo "  SLURM Distributed Benchmark"
echo "  Job ID:    ${SLURM_JOB_ID}"
echo "  Nodes:     ${SLURM_NNODES}"
echo "  Tasks:     ${SLURM_NTASKS}"
echo "  N:         ${N}"
echo "=========================================="

# Use the first task as master; the rest become workers
srun julia --project="${PROJECT_DIR}" \
     "${PROJECT_DIR}/src/bench_distributed.jl" "${N}"

echo "Job finished at $(date)"
