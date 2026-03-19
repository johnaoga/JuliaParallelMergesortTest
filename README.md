# Julia Parallel Computing Benchmark Suite

Benchmarks **mergesort** across four parallelism strategies, collecting detailed metrics and producing a LaTeX comparison report.

| Mode | Parallelism | SLURM focus |
|------|------------|-------------|
| **Serial** | 1 thread, 1 process | `--ntasks=1 --cpus-per-task=1` |
| **Threaded** | N threads, 1 process | `--ntasks=1 --cpus-per-task=N` |
| **Distributed** | 1 thread, M processes | `--ntasks=M --cpus-per-task=1` |
| **Hybrid** | N threads × M processes | `--ntasks=M --cpus-per-task=N` |

## Quick Start

### Local (no SLURM)

```bash
# Install dependencies
julia --project=. -e 'using Pkg; Pkg.instantiate()'

# Run all benchmarks with N=1_000_000 and generate report
bash run_local.sh 1000000
```

### Supercomputer (SLURM)

```bash
# Install dependencies (do this on login node)
julia --project=. -e 'using Pkg; Pkg.instantiate()'

# Submit all benchmarks + report generation
bash slurm/run_all.sh 10000000
```

Or submit individually:

```bash
sbatch slurm/run_serial.sh 10000000
sbatch slurm/run_threaded.sh 10000000
sbatch slurm/run_distributed.sh 10000000
sbatch slurm/run_hybrid.sh 10000000
```

## Project Structure

```
├── src/
│   ├── common.jl              # Mergesort implementations + metrics utilities
│   ├── bench_serial.jl        # Benchmark 1: serial baseline
│   ├── bench_threaded.jl      # Benchmark 2: multithreaded
│   ├── bench_distributed.jl   # Benchmark 3: distributed workers
│   ├── bench_hybrid.jl        # Benchmark 4: distributed + threaded
│   └── generate_report.jl     # Assembles JSON results → LaTeX report
├── slurm/
│   ├── run_serial.sh          # sbatch script for serial
│   ├── run_threaded.sh        # sbatch script for threaded
│   ├── run_distributed.sh     # sbatch script for distributed
│   ├── run_hybrid.sh          # sbatch script for hybrid
│   └── run_all.sh             # Submit all + report (with dependencies)
├── results/                   # JSON output from each benchmark
├── report/                    # Generated LaTeX + PDF report
├── run_local.sh               # Run everything locally (no SLURM)
├── Project.toml               # Julia dependencies
└── README.md
```

## Output

Each benchmark writes a JSON file to `results/` containing:

- **mode** — serial / threaded / distributed / hybrid
- **elapsed_sec** — wall-clock sorting time
- **julia_threads** — number of Julia threads
- **julia_nworkers** — number of Distributed workers
- **alloc_MB** — memory allocated during sort
- **gc_time_sec** — garbage collection time
- **correct** — whether output matches `sort()`
- **speedup_vs_serial** — relative speedup
- SLURM environment variables (when present)
- Per-worker details (host, PID, thread count)

The report generator reads all JSON files and produces `report/benchmark_report.tex` with:

1. Summary comparison table
2. Per-mode detailed metrics
3. Pros & cons analysis
4. SLURM configuration cheat sheet
5. Scaling recommendations

## Tuning SLURM Parameters

| Parameter | Controls | Map to Julia |
|-----------|----------|-------------|
| `--nodes` | Physical nodes | Multi-node distribution |
| `--ntasks` | OS processes | `nprocs()` / `nworkers()` |
| `--cpus-per-task` | Cores per process | `Threads.nthreads()` |
| `--mem-per-cpu` | RAM per core | Available to each thread/worker |

**Rule of thumb:** `ntasks × cpus-per-task ≤ total_cores_per_node × nodes`
