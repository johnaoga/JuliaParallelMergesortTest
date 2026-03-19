#!/bin/bash
#SBATCH --job-name=bench_distributed
#SBATCH --output=%x_%j.out
#SBATCH --error=%x_%j.err
#SBATCH --nodes=2
#SBATCH --ntasks=8
#SBATCH --cpus-per-task=1
#SBATCH --time=00:30:00
#SBATCH --mem-per-cpu=4G

# ── Configuration ──────────────────────────────────────────────
N=${1:-10000000}
# PROJECT_DIR is either exported by run_all.sh or derived from SLURM_SUBMIT_DIR
PROJECT_DIR="${PROJECT_DIR:-${SLURM_SUBMIT_DIR:-.}}"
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
