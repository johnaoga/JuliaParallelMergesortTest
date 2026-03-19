#!/usr/bin/env julia
"""
Benchmark 4 – Hybrid mergesort: Distributed workers × threads per worker.
Each worker uses threaded mergesort on its local chunk.
Usage:  julia --threads=auto bench_hybrid.jl [N]
"""

using Distributed
using Random

# ---------------------------------------------------------------------------
# Worker setup (same as distributed)
# ---------------------------------------------------------------------------
if nworkers() == 1
    _ntasks = parse(Int, get(ENV, "SLURM_NTASKS", "1"))
    if _ntasks > 1
        println("Adding $(_ntasks - 1) workers via SLURM …")
        _has_cm = try
            @eval using ClusterManagers
            true
        catch
            false
        end
        if _has_cm
            addprocs(SlurmManager(_ntasks - 1);
                     exeflags="--project=$(Base.active_project()) --threads=auto")
        else
            println("ClusterManagers not available, using addprocs …")
            addprocs(_ntasks - 1; exeflags="--threads=auto")
        end
    else
        _local_workers = max(1, min(div(Sys.CPU_THREADS, 2), 4)) - 1
        if _local_workers > 0
            println("Adding $_local_workers local workers (threads=auto each) …")
            addprocs(_local_workers; exeflags="--threads=auto")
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
# Hybrid mergesort: distribute chunks, each worker uses threaded sort
# ---------------------------------------------------------------------------
function hybrid_mergesort(data::Vector{Float64})
    n = length(data)
    w = workers()
    nw = length(w)

    if nw == 0
        return threaded_mergesort(data)
    end

    chunk_size = cld(n, nw)
    futures = Future[]
    for (i, wid) in enumerate(w)
        lo = (i - 1) * chunk_size + 1
        hi = min(i * chunk_size, n)
        chunk = data[lo:hi]
        # Each worker uses threaded mergesort
        f = @spawnat wid threaded_mergesort(chunk)
        push!(futures, f)
    end

    sorted_chunks = [fetch(f) for f in futures]
    return kway_merge(sorted_chunks)
end

"""k-way merge of pre-sorted vectors."""
function kway_merge(chunks::Vector{Vector{Float64}})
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
    return isempty(chunks) ? Float64[] : chunks[1]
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
    println("HYBRID (DISTRIBUTED + THREADED) MERGESORT BENCHMARK")
    println("=" ^ 60)
    println("  N             = $N")
    println("  Julia threads = $(Threads.nthreads()) (master)")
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
    hybrid_mergesort(warmup)

    # Serial baseline
    data_serial = copy(data_copy)
    println("Running serial mergesort (baseline) …")
    stats_serial = @timed serial_mergesort(data_serial)
    println("  Serial elapsed = $(round(stats_serial.time; digits=4)) s")

    # Threaded-only baseline (on master)
    data_thr = copy(data_copy)
    println("Running threaded mergesort (master only) …")
    stats_thr = @timed threaded_mergesort(data_thr)
    println("  Threaded elapsed = $(round(stats_thr.time; digits=4)) s")

    # Hybrid benchmark
    data_hyb = copy(data_copy)
    println("Running hybrid mergesort ($(nworkers()) workers × threads) …")
    stats = @timed hybrid_mergesort(data_hyb)
    elapsed = stats.time
    alloc_bytes = stats.bytes
    gc_time = stats.gctime

    sorted_ref = sort(data_copy)
    correct = (stats.value == sorted_ref)
    speedup_serial = stats_serial.time / elapsed
    speedup_thread = stats_thr.time / elapsed

    println("  Correct          = $correct")
    println("  Elapsed          = $(round(elapsed; digits=4)) s")
    println("  Speedup vs serial  = $(round(speedup_serial; digits=2))x")
    println("  Speedup vs threads = $(round(speedup_thread; digits=2))x")
    println("  Allocations      = $(round(alloc_bytes / 1e6; digits=2)) MB")
    println("  GC time          = $(round(gc_time; digits=4)) s")

    total_threads = sum(info["threads"] for (_, info) in worker_info)
    hosts = unique([info["host"] for (_, info) in worker_info])
    println("  Nodes used       = $(length(hosts))  ($hosts)")
    println("  Total threads    = $total_threads (across all workers)")

    extra = Dict{String,Any}(
        "alloc_MB"              => round(alloc_bytes / 1e6; digits=2),
        "gc_time_sec"           => round(gc_time; digits=6),
        "correct"               => correct,
        "serial_time_sec"       => round(stats_serial.time; digits=6),
        "threaded_time_sec"     => round(stats_thr.time; digits=6),
        "speedup_vs_serial"     => round(speedup_serial; digits=4),
        "speedup_vs_threaded"   => round(speedup_thread; digits=4),
        "worker_info"           => Dict(string(k) => v for (k, v) in worker_info),
        "nodes_used"            => hosts,
        "total_worker_threads"  => total_threads,
    )
    metrics = collect_metrics(mode="hybrid", elapsed_sec=elapsed, n=N, extra=extra)
    outfile = joinpath(outdir, "hybrid_$(run_id).json")
    save_results(metrics, outfile)

    println("\nDone.")
end

main()
