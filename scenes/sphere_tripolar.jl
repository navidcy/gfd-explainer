# Scene 5b on a tripolar grid: Kelvin waves on the sphere with realistic continents.
#
# Same linear, single-layer, reduced-gravity model as sphere_realistic.jl (Yin-Yang), but on a
# TripolarGrid (one logically rectangular grid, north poles on land), which avoids the Yin-Yang
# panel overlap that went unstable next to the New Guinea coast. Coastlines come from ETOPO 2022
# regridded onto the tripolar grid by NumericalEarth.regrid_bathymetry; the layer is flat.
#
# Parameters (environment variables, with defaults):
#   RES    nominal grid spacing in degrees      (0.5)
#   C      gravity-wave speed, m/s              (10)
#   H      layer depth, m                       (1000)
#   NU     horizontal viscosity, m²/s           (1000)
#   IC     "kelvin" (pure equatorial Kelvin mode), "bump" (hump on the equator) or
#          "southern" (hump in the Southern Ocean at LON0, LAT0)            ("kelvin")
#   LON0   initial longitude of the wave, °E    (160)
#   LAT0   initial latitude of the hump for IC = "southern", °N  (-63)
#   SIGMA  zonal half-width of the wave, degrees (6)
#   SIGMA_KM  radius of the hump for IC = "southern", km  (300)
#   ROTATING  1: rotating Earth; 0: no Coriolis force at all  (1)
#   DAYS   simulated time, days                 (60)
#   CFL    gravity-wave CFL number for Δt       (0.3)
#   OUTPUT_HOURS  output interval, hours        (6)
#   OUTDIR output directory                     (".")
#   ETOPO_DIR directory holding ETOPO_2022_v1_60s_N90W180_surface.nc

using Oceananigans
using Oceananigans.Units
using Oceananigans.Grids: φnode
using NumericalEarth
using NumericalEarth.DataWrangling: Metadatum
using Printf

getenv(name, default) = parse(typeof(default), get(ENV, name, string(default)))

Δ        = getenv("RES", 0.5)
c        = getenv("C", 10.0)
H        = getenv("H", 1000.0)
ν        = getenv("NU", 1000.0)
days_sim = getenv("DAYS", 60.0)
λ₀       = getenv("LON0", 160.0)
σ        = getenv("SIGMA", 6.0)
φ₀       = getenv("LAT0", -63.0)
σ_km     = getenv("SIGMA_KM", 300.0)
rotating = getenv("ROTATING", 1) == 1
cfl      = getenv("CFL", 0.3)
out_h    = getenv("OUTPUT_HOURS", 6.0)
IC       = get(ENV, "IC", "kelvin")
outdir   = get(ENV, "OUTDIR", ".")
etopo_dir = get(ENV, "ETOPO_DIR", "/g/data/v45/nc3020/.julia/scratchspaces/0376089a-ecfe-4b0e-a64f-9c555d74d754/ETOPO")

g′ = c^2 / H
Ω  = Oceananigans.defaults.planet_rotation_rate
R  = Oceananigans.defaults.planet_radius
β  = 2Ω / R
Leq = sqrt(c / β)
Leq_deg = Leq / (R * π / 180)

rotating || @info "no rotation: Coriolis force switched off"
@info @sprintf("c = %.2f m/s, g′ = %.4f m/s², √(c/β) = %.0f km, c/f(45°) = %.0f km, Kelvin speed = %.2f °/day",
               c, g′, Leq / 1e3, c / (2Ω * sind(45)) / 1e3, c * 86400 / (R * π / 180))

# ---- grid and land mask -----------------------------------------------------
Nx = round(Int, 360 / Δ)
Ny = Nx ÷ 2
underlying_grid = TripolarGrid(CPU(); size = (Nx, Ny, 1), z = (-H, 0), halo = (4, 4, 4))

etopo = Metadatum(:bottom_height; dataset = ETOPO2022(), dir = etopo_dir)
zb = regrid_bathymetry(underlying_grid, etopo; major_basins = 1)
land_raw = Array(interior(zb, :, :, 1)) .>= 0

# Fill one-cell inlets, dead-end channels and isolated wet cells (≥ 3 land neighbours → land),
# repeated until nothing changes. Periodic in i; the southern edge and the fold are treated as walls.
function clean_mask(land)
    land = copy(land)
    Nx, Ny = size(land)
    while true
        changed = 0
        for j in 1:Ny, i in 1:Nx
            land[i, j] && continue
            n = land[mod1(i - 1, Nx), j] + land[mod1(i + 1, Nx), j] +
                (j > 1 ? land[i, j - 1] : true) + (j < Ny ? land[i, j + 1] : true)
            if n ≥ 3
                land[i, j] = true
                changed += 1
            end
        end
        changed == 0 && return land
    end
end

land = clean_mask(land_raw)
@info @sprintf("land fraction: %.3f (%d cells filled by cleaning)", sum(land) / length(land), sum(land) - sum(land_raw))

bottom = Field{Center, Center, Nothing}(underlying_grid)
set!(bottom, ifelse.(land, 0.0, -H))
grid = ImmersedBoundaryGrid(underlying_grid, GridFittedBottom(bottom); active_cells_map = true)

# ---- model ------------------------------------------------------------------
closure = ν > 0 ? HorizontalScalarDiffusivity(; ν) : nothing

model = HydrostaticFreeSurfaceModel(grid;
                                    momentum_advection = nothing,
                                    buoyancy = nothing,
                                    tracers = (),
                                    closure,
                                    coriolis = rotating ? HydrostaticSphericalCoriolis() : nothing,
                                    free_surface = ExplicitFreeSurface(gravitational_acceleration = g′),
                                    timestepper = :SplitRungeKutta3)

# ---- initial condition (the grid is latitude-longitude south of 55°N, so u is eastward there) --
Δλ₀(λ) = mod(λ - λ₀ + 180, 360) - 180

if IC == "kelvin"
    ηᵢ(λ, φ, z) = exp(-(φ / Leq_deg)^2 / 2) * exp(-Δλ₀(λ)^2 / 2σ^2)
    uᵢ(λ, φ, z) = g′ / c * ηᵢ(λ, φ, z)
    set!(model, η = ηᵢ, u = uᵢ)
elseif IC == "southern"
    # great-circle distance from (λ₀, φ₀), km
    dist(λ, φ) = R / 1e3 * acos(clamp(sind(φ) * sind(φ₀) + cosd(φ) * cosd(φ₀) * cosd(λ - λ₀), -1, 1))
    ηs(λ, φ, z) = exp(-dist(λ, φ)^2 / 2σ_km^2)
    set!(model, η = ηs)
    # the hump may straddle the coast: no water on land
    interior(model.free_surface.displacement, :, :, 1) .*= .!land
elseif IC == "bump"
    ηb(λ, φ, z) = exp(-(Δλ₀(λ)^2 + φ^2) / 2σ^2)
    set!(model, η = ηb)
else
    error("unknown IC = $IC")
end

# ---- time step from the smallest wet cell --------------------------------------
Δx = Array(interior(Field(xspacings(underlying_grid, Center(), Center())), :, :, 1))
Δy = Array(interior(Field(yspacings(underlying_grid, Center(), Center())), :, :, 1))
Δmin = minimum(min.(Δx, Δy)[.!land])
Δt = cfl * Δmin / c
@info @sprintf("Nx × Ny = %d × %d, smallest wet cell = %.1f km, Δt = %.0f s, steps = %d",
               Nx, Ny, Δmin / 1e3, Δt, ceil(Int, days_sim * 86400 / Δt))

simulation = Simulation(model; Δt, stop_time = days_sim * days)

wall = Ref(time_ns())
function progress(sim)
    η = sim.model.free_surface.displacement
    @info @sprintf("iter %6d, t = %6.2f days, max|η| = %.3e, wall = %.1f s",
                   iteration(sim), time(sim) / days, maximum(abs, interior(η)), (time_ns() - wall[]) * 1e-9)
    return nothing
end
add_callback!(simulation, progress, TimeInterval(5days))

# η lives on the top face (windowed); copy it into a CenterField each step for output.
η_surface = model.free_surface.displacement
η = CenterField(grid)
copy_surface!(sim) = (interior(η, :, :, 1) .= interior(η_surface, :, :, 1); nothing)
copy_surface!(simulation)
add_callback!(simulation, copy_surface!, IterationInterval(1))

simulation.output_writers[:native] = JLD2Writer(model, (; η);
                                                filename = joinpath(outdir, "sphere_tripolar.jld2"),
                                                schedule = TimeInterval(out_h * hours),
                                                overwrite_files = true)

run!(simulation)
@info "done"
