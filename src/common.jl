"""
    Common utilities for the Julia Distributed/Parallel benchmarking suite.
    Provides mergesort implementations, metrics collection, and result serialization.
"""
module BenchCommon

using JSON
using Dates
using Random

export serial_mergesort, threaded_mergesort
export collect_metrics, save_results, generate_data

# ---------------------------------------------------------------------------
# Data generation
# ---------------------------------------------------------------------------

"""Generate a reproducible random Float64 array of length `n`."""
function generate_data(n::Int; seed::Int=42)
    rng = Random.MersenneTwister(seed)
    return rand(rng, Float64, n)
end

# ---------------------------------------------------------------------------
# Serial merge sort
# ---------------------------------------------------------------------------

function _merge!(dst, src, lo, mid, hi)
    i, j, k = lo, mid + 1, lo
    @inbounds while i <= mid && j <= hi
        if src[i] <= src[j]
            dst[k] = src[i]; i += 1
        else
            dst[k] = src[j]; j += 1
        end
        k += 1
    end
    @inbounds while i <= mid
        dst[k] = src[i]; i += 1; k += 1
    end
    @inbounds while j <= hi
        dst[k] = src[j]; j += 1; k += 1
    end
end

function _serial_mergesort!(data, buf, lo, hi)
    if lo >= hi
        return data
    end
    mid = (lo + hi) >>> 1
    _serial_mergesort!(data, buf, lo, mid)
    _serial_mergesort!(data, buf, mid + 1, hi)
    _merge!(buf, data, lo, mid, hi)
    copyto!(data, lo, buf, lo, hi - lo + 1)
    return data
end

"""In-place serial mergesort."""
function serial_mergesort(data::AbstractVector)
    n = length(data)
    n <= 1 && return data
    buf = similar(data)
    _serial_mergesort!(data, buf, 1, n)
    return data
end

# ---------------------------------------------------------------------------
# Threaded merge sort
# ---------------------------------------------------------------------------

const THREAD_THRESHOLD = 1 << 14  # 16384 elements

function _threaded_mergesort!(data, buf, lo, hi, depth)
    if hi - lo < THREAD_THRESHOLD || depth <= 0
        _serial_mergesort!(data, buf, lo, hi)
        return data
    end
    mid = (lo + hi) >>> 1
    t = Threads.@spawn _threaded_mergesort!(data, buf, lo, mid, depth - 1)
    _threaded_mergesort!(data, buf, mid + 1, hi, depth - 1)
    wait(t)
    _merge!(buf, data, lo, mid, hi)
    copyto!(data, lo, buf, lo, hi - lo + 1)
    return data
end

"""In-place threaded mergesort using Julia's task-based threading."""
function threaded_mergesort(data::AbstractVector)
    n = length(data)
    n <= 1 && return data
    buf = similar(data)
    depth = Int(ceil(log2(Threads.nthreads()))) + 2
    _threaded_mergesort!(data, buf, 1, n, depth)
    return data
end

# ---------------------------------------------------------------------------
# Metrics collection
# ---------------------------------------------------------------------------

"""Collect system metrics about the current process/environment."""
function collect_metrics(;mode::String, elapsed_sec::Float64, n::Int,
                          extra::Dict{String,Any}=Dict{String,Any}())
    mem = Sys.total_memory()
    free_mem = Sys.free_memory()
    pid = getpid()
    hostname = gethostname()
    nthreads = Threads.nthreads()

    nprocs_val = 1
    nworkers_val = 0
    try
        # Distributed may or may not be loaded
        nprocs_val = Main.nprocs()
        nworkers_val = Main.nworkers()
    catch
    end

    metrics = Dict{String,Any}(
        "mode"             => mode,
        "timestamp"        => string(Dates.now()),
        "hostname"         => hostname,
        "pid"              => pid,
        "n_elements"       => n,
        "elapsed_sec"      => elapsed_sec,
        "julia_threads"    => nthreads,
        "julia_nprocs"     => nprocs_val,
        "julia_nworkers"   => nworkers_val,
        "total_memory_GB"  => round(mem / 1e9; digits=2),
        "free_memory_GB"   => round(free_mem / 1e9; digits=2),
        "gc_alloc_bytes"   => Base.gc_live_bytes(),
        "julia_version"    => string(VERSION),
    )

    # SLURM env vars
    for var in ["SLURM_JOB_ID", "SLURM_NNODES", "SLURM_NTASKS",
                "SLURM_CPUS_PER_TASK", "SLURM_NODELIST", "SLURM_JOB_NAME"]
        val = get(ENV, var, nothing)
        if val !== nothing
            metrics[var] = val
        end
    end

    merge!(metrics, extra)
    return metrics
end

"""Save a metrics dict to a JSON file."""
function save_results(metrics::Dict, filepath::String)
    mkpath(dirname(filepath))
    open(filepath, "w") do io
        JSON.print(io, metrics, 4)
    end
    println("Results saved to: $filepath")
end

end # module
