#!/usr/bin/env julia
"""
Benchmark 1 – Serial mergesort (baseline).
Usage:  julia bench_serial.jl [N]       (N = number of elements, default 10_000_000)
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
    println("SERIAL MERGESORT BENCHMARK")
    println("=" ^ 60)
    println("  N             = $N")
    println("  Julia threads = $(Threads.nthreads())")
    println("  PID           = $(getpid())")
    println("  Host          = $(gethostname())")
    println()

    # Generate data
    data = generate_data(N)
    data_copy = copy(data)

    # Warmup
    println("Warming up …")
    warmup = generate_data(min(N, 100_000); seed=1)
    serial_mergesort(warmup)

    # Benchmark
    println("Running serial mergesort on $N elements …")
    stats = @timed serial_mergesort(data)
    elapsed = stats.time
    alloc_bytes = stats.bytes
    gc_time = stats.gctime

    # Verify correctness
    sorted_ref = sort(data_copy)
    correct = (stats.value == sorted_ref)
    println("  Correct       = $correct")
    println("  Elapsed       = $(round(elapsed; digits=4)) s")
    println("  Allocations   = $(round(alloc_bytes / 1e6; digits=2)) MB")
    println("  GC time       = $(round(gc_time; digits=4)) s")

    # Collect and save metrics
    extra = Dict{String,Any}(
        "alloc_MB"    => round(alloc_bytes / 1e6; digits=2),
        "gc_time_sec" => round(gc_time; digits=6),
        "correct"     => correct,
    )
    metrics = collect_metrics(mode="serial", elapsed_sec=elapsed, n=N, extra=extra)
    outfile = joinpath(outdir, "serial_$(run_id).json")
    save_results(metrics, outfile)

    println("\nDone.")
end

main()
