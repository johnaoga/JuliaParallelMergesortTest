#!/usr/bin/env julia
"""
Benchmark 3 – Distributed (multiprocessing) mergesort using Distributed.jl.
Usage:  julia bench_distributed.jl [N]
Workers are added via:
  - SLURM: --machine-file from srun, or
  - Manual: julia -p 4 bench_distributed.jl
  - ClusterManagers.jl (SlurmManager)
"""

using Distributed
using Random

# ---------------------------------------------------------------------------
# Add workers from SLURM if available and no workers are present yet
# ---------------------------------------------------------------------------
if nworkers() == 1  # only master
    ntasks   = parse(Int, get(ENV, "SLURM_NTASKS", "1"))

    if ntasks > 1
        println("Adding $(ntasks - 1) workers via SLURM (ntasks=$ntasks) …")
        _has_cm = try
            @eval using ClusterManagers
            true
        catch
            false
        end
        if _has_cm
            addprocs(SlurmManager(ntasks - 1);
                     exeflags="--project=$(Base.active_project())")
        else
            println("ClusterManagers not available, using addprocs($(ntasks - 1)) …")
            addprocs(ntasks - 1)
        end
    else
        # Fallback: add local workers matching CPU count
        _local_workers = max(1, min(Sys.CPU_THREADS, 4)) - 1
        if _local_workers > 0
            println("Adding $_local_workers local workers …")
            addprocs(_local_workers)
        end
    end
end
println("Workers: $(nworkers())  (pids=$(workers()))")

const _COMMON_PATH = joinpath(@__DIR__, "common.jl")
@everywhere using Random
@everywhere include($_COMMON_PATH)
@everywhere using .BenchCommon

using JSON

# ---------------------------------------------------------------------------
# Distributed mergesort: split data across workers, sort locally, merge
# ---------------------------------------------------------------------------
function distributed_mergesort(data::Vector{Float64})
    n = length(data)
    w = workers()
    nw = length(w)

    if nw == 0
        return serial_mergesort(data)
    end

    # Split data into chunks for each worker
    chunk_size = cld(n, nw)
    futures = Future[]
    for (i, wid) in enumerate(w)
        lo = (i - 1) * chunk_size + 1
        hi = min(i * chunk_size, n)
        chunk = data[lo:hi]
        f = @spawnat wid serial_mergesort(chunk)
        push!(futures, f)
    end

    # Fetch sorted chunks
    sorted_chunks = [fetch(f) for f in futures]

    # k-way merge using a priority queue approach
    return kway_merge(sorted_chunks)
end

"""k-way merge of pre-sorted vectors."""
function kway_merge(chunks::Vector{Vector{Float64}})
    k = length(chunks)
    if k == 0
        return Float64[]
    elseif k == 1
        return chunks[1]
    end

    # Pairwise merge until one remains
    while length(chunks) > 1
        merged = Vector{Vector{Float64}}()
        for i in 1:2:length(chunks)
            if i + 1 <= length(chunks)
                push!(merged, two_way_merge(chunks[i], chunks[i+1]))
            else
                push!(merged, chunks[i])
            end
        end
        chunks = merged
    end
    return chunks[1]
end

"""Merge two sorted vectors."""
function two_way_merge(a::Vector{Float64}, b::Vector{Float64})
    na, nb = length(a), length(b)
    result = Vector{Float64}(undef, na + nb)
    i, j, k = 1, 1, 1
    @inbounds while i <= na && j <= nb
        if a[i] <= b[j]
            result[k] = a[i]; i += 1
        else
            result[k] = b[j]; j += 1
        end
        k += 1
    end
    @inbounds while i <= na
        result[k] = a[i]; i += 1; k += 1
    end
    @inbounds while j <= nb
        result[k] = b[j]; j += 1; k += 1
    end
    return result
end

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
function main()
    N = length(ARGS) >= 1 ? parse(Int, ARGS[1]) : 10_000_000
    outdir = get(ENV, "BENCH_OUTDIR", joinpath(@__DIR__, "..", "results"))
    run_id = get(ENV, "BENCH_RUN_ID", string(getpid()))

    println("=" ^ 60)
    println("DISTRIBUTED MERGESORT BENCHMARK")
    println("=" ^ 60)
    println("  N             = $N")
    println("  Julia threads = $(Threads.nthreads())")
    println("  nprocs()      = $(nprocs())")
    println("  nworkers()    = $(nworkers())")
    println("  PID           = $(getpid())")
    println("  Host          = $(gethostname())")
    println()

    # Gather worker info
    worker_info = Dict{Int,Dict{String,Any}}()
    for wid in workers()
        info = @fetchfrom wid begin
            Dict{String,Any}(
                "pid"      => getpid(),
                "host"     => gethostname(),
                "threads"  => Threads.nthreads(),
            )
        end
        worker_info[wid] = info
        println("  Worker $wid: pid=$(info["pid"]), host=$(info["host"]), threads=$(info["threads"])")
    end
    println()

    data = generate_data(N)
    data_copy = copy(data)

    # Warmup
    println("Warming up …")
    warmup = generate_data(min(N, 100_000); seed=1)
    distributed_mergesort(warmup)

    # Serial baseline
    data_serial = copy(data_copy)
    println("Running serial mergesort (baseline) …")
    stats_serial = @timed serial_mergesort(data_serial)
    println("  Serial elapsed = $(round(stats_serial.time; digits=4)) s")

    # Distributed benchmark
    data_dist = copy(data_copy)
    println("Running distributed mergesort with $(nworkers()) workers …")
    stats = @timed distributed_mergesort(data_dist)
    elapsed = stats.time
    alloc_bytes = stats.bytes
    gc_time = stats.gctime

    sorted_ref = sort(data_copy)
    correct = (stats.value == sorted_ref)
    speedup = stats_serial.time / elapsed

    println("  Correct       = $correct")
    println("  Elapsed       = $(round(elapsed; digits=4)) s")
    println("  Speedup       = $(round(speedup; digits=2))x vs serial")
    println("  Allocations   = $(round(alloc_bytes / 1e6; digits=2)) MB")
    println("  GC time       = $(round(gc_time; digits=4)) s")

    # Unique hosts
    hosts = unique([info["host"] for (_, info) in worker_info])
    println("  Nodes used    = $(length(hosts))  ($hosts)")

    extra = Dict{String,Any}(
        "alloc_MB"           => round(alloc_bytes / 1e6; digits=2),
        "gc_time_sec"        => round(gc_time; digits=6),
        "correct"            => correct,
        "serial_time_sec"    => round(stats_serial.time; digits=6),
        "speedup_vs_serial"  => round(speedup; digits=4),
        "worker_info"        => Dict(string(k) => v for (k, v) in worker_info),
        "nodes_used"         => hosts,
    )
    metrics = collect_metrics(mode="distributed", elapsed_sec=elapsed, n=N, extra=extra)
    outfile = joinpath(outdir, "distributed_$(run_id).json")
    save_results(metrics, outfile)

    println("\nDone.")
end

main()
