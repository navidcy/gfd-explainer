# Three small simulations for the public explainer (movie_explainer.jl), in nondimensional units:
# gravity-wave speed c = 1 (g = 1, H = 1); rotation f = 1 (or β = 1), so deformation radius = 1.
#
#   pond     no rotation: a hump of water at rest spreads out in rings
#   coast    f-plane, coast along y = 0 (land to the south): a coastal Kelvin wave
#   equator  equatorial β-plane: an equatorial Kelvin wave
#
# The coast and equator runs start from the exact Kelvin-wave shape (η and its current u = η), so
# what you see is the wave itself, not the adjustment to it.
#
#   OUTDIR  output directory (".")
#   NU      viscosity (0.002)

using Oceananigans
using Printf
using Oceananigans.Grids: minimum_xspacing, minimum_yspacing

outdir = get(ENV, "OUTDIR", ".")
ν = parse(Float64, get(ENV, "NU", "0.002"))

function run_case(name; size, x, y, topology, coriolis, η₀, u₀ = nothing, stop_time, output_interval = 0.1)
    grid = RectilinearGrid(CPU(); size = (size..., 1), x, y, z = (-1, 0), topology = (topology..., Bounded))
    model = HydrostaticFreeSurfaceModel(grid;
                                        momentum_advection = nothing,
                                        buoyancy = nothing,
                                        tracers = (),
                                        closure = HorizontalScalarDiffusivity(; ν),
                                        coriolis,
                                        free_surface = ExplicitFreeSurface(gravitational_acceleration = 1),
                                        timestepper = :SplitRungeKutta3)
    isnothing(u₀) ? set!(model, η = η₀) : set!(model, η = η₀, u = u₀)

    Δ = min(minimum_xspacing(grid), minimum_yspacing(grid))
    simulation = Simulation(model; Δt = 0.25Δ, stop_time)

    # η lives on the top face (windowed); copy it into a CenterField for output.
    # (Name the output field differently from anything assigned inside callbacks.)
    η_surface = model.free_surface.displacement
    η = CenterField(grid)
    copy_surface!(sim) = (interior(η, :, :, 1) .= interior(η_surface, :, :, 1); nothing)
    copy_surface!(simulation)
    add_callback!(simulation, copy_surface!, IterationInterval(1))
    simulation.output_writers[:η] = JLD2Writer(model, (; η); filename = joinpath(outdir, "explainer_$(name).jld2"),
                                               schedule = TimeInterval(output_interval), overwrite_files = true)
    wall = time_ns()
    run!(simulation)
    @info @sprintf("%-8s %d × %d, Δt = %.4f, %d steps, max|η| at end = %.3f, wall = %.1f s", name, size..., 0.25Δ,
                   iteration(simulation), maximum(abs, interior(η_surface)), (time_ns() - wall) * 1e-9)
end

# pond: a round hump at rest in a 20 × 20 basin, no rotation
run_case("pond"; size = (256, 256), x = (-10, 10), y = (-10, 10), topology = (Bounded, Bounded),
         coriolis = nothing, η₀ = (x, y, z) -> exp(-(x^2 + y^2) / 2), stop_time = 8)

# coast: Northern-Hemisphere f-plane, land along y = 0; the wave keeps the coast on its right → travels +x
coastal(x, y, z) = exp(-y) * exp(-(x - 8)^2 / (2 * 2.5^2))
run_case("coast"; size = (320, 96), x = (0, 40), y = (0, 12), topology = (Bounded, Bounded),
         coriolis = FPlane(f = 1), η₀ = coastal, u₀ = coastal, stop_time = 24)

# equator: β-plane, f = y; the wave is trapped within ~1 of y = 0 and travels east (+x)
equatorial(x, y, z) = exp(-y^2 / 2) * exp(-(x - 12)^2 / (2 * 3^2))
run_case("equator"; size = (480, 128), x = (0, 60), y = (-8, 8), topology = (Periodic, Bounded),
         coriolis = BetaPlane(f₀ = 0, β = 1), η₀ = equatorial, u₀ = equatorial, stop_time = 30)
