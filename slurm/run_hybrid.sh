#!/bin/bash
#SBATCH --job-name=bench_hybrid
#SBATCH --output=%x_%j.out
#SBATCH --error=%x_%j.err
#SBATCH --nodes=2
#SBATCH --ntasks=4
#SBATCH --cpus-per-task=4
#SBATCH --time=00:30:00
#SBATCH --mem-per-cpu=4G

# ── Configuration ──────────────────────────────────────────────
N=${1:-10000000}
NTHREADS=${SLURM_CPUS_PER_TASK:-4}
# PROJECT_DIR is either exported by run_all.sh or derived from SLURM_SUBMIT_DIR
PROJECT_DIR="${PROJECT_DIR:-${SLURM_SUBMIT_DIR:-.}}"
export BENCH_OUTDIR="${PROJECT_DIR}/results"
export BENCH_RUN_ID="${SLURM_JOB_ID:-$$}"
export JULIA_NUM_THREADS="${NTHREADS}"

mkdir -p "${BENCH_OUTDIR}" "${PROJECT_DIR}/logs"

echo "=========================================="
echo "  SLURM Hybrid Benchmark"
echo "  Job ID:    ${SLURM_JOB_ID}"
echo "  Nodes:     ${SLURM_NNODES}"
echo "  Tasks:     ${SLURM_NTASKS}"
echo "  Threads:   ${NTHREADS} per task"
echo "  N:         ${N}"
echo "=========================================="

srun julia --project="${PROJECT_DIR}" \
     --threads="${NTHREADS}" \
     "${PROJECT_DIR}/src/bench_hybrid.jl" "${N}"

echo "Job finished at $(date)"
