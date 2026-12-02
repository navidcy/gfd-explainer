# Scene 5b: Kelvin waves on the sphere with realistic continents.
#
# Same linear, single-layer, reduced-gravity model as scene 5a (sphere_idealized.jl) on a Yin-Yang
# grid, but the coastlines come from ETOPO 2022 via NumericalEarth.regrid_bathymetry. The layer is
# flat (depth H everywhere in the ocean): only the land mask is realistic, so the waves feel the
# coastlines but not the bathymetry (as a first-baroclinic-mode Kelvin wave essentially does).
#
# An equatorial Kelvin wave is launched in the western Pacific (a "westerly wind burst" analogue).
# It crosses the Pacific, hits the Americas and splits into coastal Kelvin waves running north
# (towards Alaska) and south (towards Chile).
#
# Parameters (environment variables, with defaults):
#   RES    panel grid spacing in degrees        (0.5)
#   C      gravity-wave speed, m/s              (10)
#   H      layer depth, m                       (1000)
#   NU     horizontal viscosity, m²/s           (1000)
#   IC     "kelvin" (pure equatorial Kelvin mode) or "bump"   ("kelvin")
#   LON0   initial longitude of the wave, °E    (160)
#   SIGMA  zonal half-width of the wave, degrees (6)
#   DAYS   simulated time, days                 (60)
#   OUTDIR output directory                     (".")
#   ETOPO_DIR directory holding ETOPO_2022_v1_60s_N90W180_surface.nc
#   MASK_RES  resolution of the intermediate lat-lon land mask, degrees (default: RES)

using Oceananigans
using Oceananigans.Units
using Oceananigans.Utils: getregion
using Oceananigans.MultiRegion: remapped_field
using NumericalEarth
using NumericalEarth.DataWrangling: Metadatum
using NumericalEarth.DataWrangling.ETOPO: ETOPO2022
using Printf

getenv(name, default) = parse(typeof(default), get(ENV, name, string(default)))

Δ        = getenv("RES", 0.5)
c        = getenv("C", 10.0)
H        = getenv("H", 1000.0)
ν        = getenv("NU", 1000.0)
days_sim = getenv("DAYS", 60.0)
λ₀       = getenv("LON0", 160.0)
σ        = getenv("SIGMA", 6.0)
IC       = get(ENV, "IC", "kelvin")
outdir   = get(ENV, "OUTDIR", ".")
etopo_dir = get(ENV, "ETOPO_DIR", "/g/data/v45/nc3020/.julia/scratchspaces/0376089a-ecfe-4b0e-a64f-9c555d74d754/ETOPO")
Δmask    = getenv("MASK_RES", Δ)

g′ = c^2 / H
Ω  = Oceananigans.defaults.planet_rotation_rate
R  = Oceananigans.defaults.planet_radius
β  = 2Ω / R
Leq = sqrt(c / β)
Leq_deg = Leq / (R * π / 180)

@info @sprintf("c = %.2f m/s, g′ = %.4f m/s², √(c/β) = %.0f km, c/f(45°) = %.0f km, Kelvin speed = %.2f °/day",
               c, g′, Leq / 1e3, c / (2Ω * sind(45)) / 1e3, c * 86400 / (R * π / 180))

# ---- land mask from ETOPO on an intermediate lat-lon grid --------------------
Nmλ, Nmφ = round(Int, 360 / Δmask), round(Int, 180 / Δmask)
mask_grid = LatitudeLongitudeGrid(CPU(); size = (Nmλ, Nmφ, 1), longitude = (-180, 180),
                                  latitude = (-90, 90), z = (-H, 0))

etopo = Metadatum(:bottom_height; dataset = ETOPO2022(), dir = etopo_dir)
zb = regrid_bathymetry(mask_grid, etopo; major_basins = 1)   # removes lakes / enclosed seas
land_raw = Array(interior(zb, :, :, 1)) .>= 0

# Fill one-cell inlets, dead-end channels and isolated wet cells: any ocean cell with ≥ 3 land
# neighbours becomes land, repeated until nothing changes (periodic in λ, walls at the poles).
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

const land_table = clean_mask(land_raw)
const Δm = Δmask
@info @sprintf("land fraction on the %.2f° mask: %.3f (%d cells filled by cleaning)",
               Δmask, sum(land_table) / length(land_table), sum(land_table) - sum(land_raw))

function is_land(λ, φ)
    i = clamp(floor(Int, mod(λ + 180, 360) / Δm) + 1, 1, size(land_table, 1))
    j = clamp(floor(Int, (φ + 90) / Δm) + 1, 1, size(land_table, 2))
    return @inbounds land_table[i, j]
end

const H₀ = H
bottom_height(λ, φ) = ifelse(is_land(λ, φ), 0.0, -H₀)

# ---- grid and model ---------------------------------------------------------
Nφ = round(Int, 90 / Δ)
underlying_grid = YinYangGrid(CPU(); size = (3Nφ, Nφ, 1), z = (-H, 0), halo = (4, 4, 4))
grid = ImmersedBoundaryGrid(underlying_grid, GridFittedBottom(bottom_height))

closure = ν > 0 ? HorizontalScalarDiffusivity(; ν) : nothing

model = HydrostaticFreeSurfaceModel(grid;
                                    momentum_advection = nothing,
                                    buoyancy = nothing,
                                    tracers = (),
                                    closure,
                                    coriolis = HydrostaticSphericalCoriolis(),
                                    free_surface = ExplicitFreeSurface(gravitational_acceleration = g′),
                                    timestepper = :SplitRungeKutta3)

# ---- initial condition ------------------------------------------------------
Δλ₀(λ) = mod(λ - λ₀ + 180, 360) - 180

if IC == "kelvin"
    # Equatorial Kelvin mode: η = A e^{-βy²/2c} F(x), u = (g′/c) η, v = 0 (geographic components)
    ηᵢ(λ, φ, z) = exp(-(φ / Leq_deg)^2 / 2) * exp(-Δλ₀(λ)^2 / 2σ^2)
    uᵢ(λ, φ, z) = g′ / c * ηᵢ(λ, φ, z)
    set!(model, η = ηᵢ, u = uᵢ)
elseif IC == "bump"
    ηb(λ, φ, z) = exp(-(Δλ₀(λ)^2 + φ^2) / 2σ^2)
    set!(model, η = ηb)
else
    error("unknown IC = $IC")
end

# ---- simulation -------------------------------------------------------------
Δx_min = R * deg2rad(Δ) * cosd(52)
Δt = 0.3 * Δx_min / c
@info @sprintf("Nφ = %d, Δt = %.0f s, steps = %d", Nφ, Δt, ceil(Int, days_sim * 86400 / Δt))

simulation = Simulation(model; Δt, stop_time = days_sim * days)
add_conservation_fixer!(simulation)

wall = Ref(time_ns())
function progress(sim)
    η = sim.model.free_surface.displacement
    @info @sprintf("iter %6d, t = %6.2f days, max|η| = %.3e, wall = %.1f s",
                   iteration(sim), time(sim) / days, maximum(abs, η), (time_ns() - wall[]) * 1e-9)
    return nothing
end
add_callback!(simulation, progress, TimeInterval(5days))

# η lives on the top face (windowed); copy it into a CenterField each step for output and remapping.
η_surface = model.free_surface.displacement
η = CenterField(grid)

function copy_surface!(sim)
    for r in 1:2
        interior(getregion(η, r), :, :, 1) .= interior(getregion(η_surface, r), :, :, 1)
    end
    return nothing
end

copy_surface!(simulation)
add_callback!(simulation, copy_surface!, IterationInterval(1))

η_ll = remapped_field(η)

simulation.output_writers[:native] = JLD2Writer(model, (; η);
                                                filename = joinpath(outdir, "sphere_realistic_native.jld2"),
                                                schedule = TimeInterval(6hours),
                                                overwrite_files = true)

simulation.output_writers[:latlon] = JLD2Writer(model, (; η = η_ll);
                                                filename = joinpath(outdir, "sphere_realistic_latlon.jld2"),
                                                schedule = TimeInterval(6hours),
                                                with_halos = false,
                                                overwrite_files = true)

run!(simulation)
@info "done"
