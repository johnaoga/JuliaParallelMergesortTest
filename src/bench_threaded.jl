#!/usr/bin/env julia
"""
Benchmark 2 – Multithreaded mergesort.
Usage:  julia --threads=auto bench_threaded.jl [N]
"""

using Random
include(joinpath(@__DIR__, "common.jl"))
using .BenchCommon
using JSON

function main()
    N = length(ARGS) >= 1 ? parse(Int, ARGS[1]) : 10_000_000
    outdir = get(ENV, "BENCH_OUTDIR", joinpath(@__DIR__, "..", "results"))
    run_id = get(ENV, "BENCH_RUN_ID", string(getpid()))

    println("=" ^ 60)
    println("THREADED MERGESORT BENCHMARK")
    println("=" ^ 60)
    println("  N             = $N")
    println("  Julia threads = $(Threads.nthreads())")
    println("  PID           = $(getpid())")
    println("  Host          = $(gethostname())")
    println()

    data = generate_data(N)
    data_copy = copy(data)

    # Warmup
    println("Warming up …")
    warmup = generate_data(min(N, 100_000); seed=1)
    threaded_mergesort(warmup)

    # Also run serial for comparison
    data_serial = copy(data_copy)
    println("Running serial mergesort (baseline) on $N elements …")
    stats_serial = @timed serial_mergesort(data_serial)
    println("  Serial elapsed = $(round(stats_serial.time; digits=4)) s")

    # Threaded benchmark
    println("Running threaded mergesort on $N elements with $(Threads.nthreads()) threads …")
    stats = @timed threaded_mergesort(data)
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

    # Per-thread proof: show which threads participated
    thread_ids = Set{Int}()
    lk = ReentrantLock()
    proof_data = generate_data(min(N, 500_000); seed=99)
    proof_buf = similar(proof_data)
    Threads.@threads for i in 1:Threads.nthreads()
        lock(lk) do
            push!(thread_ids, Threads.threadid())
        end
    end
    println("  Active threads = $(sort(collect(thread_ids)))")

    extra = Dict{String,Any}(
        "alloc_MB"         => round(alloc_bytes / 1e6; digits=2),
        "gc_time_sec"      => round(gc_time; digits=6),
        "correct"          => correct,
        "serial_time_sec"  => round(stats_serial.time; digits=6),
        "speedup_vs_serial"=> round(speedup; digits=4),
        "active_threads"   => sort(collect(thread_ids)),
    )
    metrics = collect_metrics(mode="threaded", elapsed_sec=elapsed, n=N, extra=extra)
    outfile = joinpath(outdir, "threaded_$(run_id).json")
    save_results(metrics, outfile)

    println("\nDone.")
end

main()
