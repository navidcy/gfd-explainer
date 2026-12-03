# Persistent Julia worker: include()s each new *.jl dropped into SANDBOX, in one warm session.
# For each job.jl it writes job.log (stdout+stderr) and finally job.done or job.failed.
# Stop it by creating SANDBOX/STOP.
using Oceananigans, Oceananigans.Units, NumericalEarth, CairoMakie, NaturalEarth, Printf

sandbox = ENV["SANDBOX"]
@info "worker ready on $(gethostname()), watching $sandbox"
flush(stderr)
seen = Set{String}()

while !isfile(joinpath(sandbox, "STOP"))
    for f in sort(filter(endswith(".jl"), readdir(sandbox)))
        path = joinpath(sandbox, f)
        f in seen && continue
        push!(seen, f)
        base = splitext(path)[1]
        @info "running $f"; flush(stderr)
        ok = open(base * ".log", "w") do io
            redirect_stdio(stdout = io, stderr = io) do
                try
                    t = @elapsed Base.include(Module(Symbol(basename(base))), path)   # fresh module per script: no const clashes
                    println("\n[worker] finished in $(round(t, digits = 1)) s")
                    true
                catch err
                    showerror(io, err, catch_backtrace())
                    println(io)
                    false
                end
            end
        end
        touch(base * (ok ? ".done" : ".failed"))
        @info "$f → $(ok ? "done" : "FAILED")"; flush(stderr)
    end
    sleep(2)
end
@info "STOP found, exiting"
