# Scene 5a prototype: Kelvin waves on the sphere with one idealised continent.
#
# Linear, single-layer, reduced-gravity shallow-water model on a Yin-Yang grid (whole sphere,
# poles included): HydrostaticFreeSurfaceModel with Nz = 1, no momentum advection, and
# g′ = c²/H so that the gravity-wave speed is c = √(g′H).
#
# An initial equatorial bump splits into an eastward equatorial Kelvin wave and westward
# Rossby waves. The Kelvin wave hits the continent's west coast and turns into poleward
# coastal Kelvin waves in both hemispheres (coast on the right in the north, on the left in
# the south), which then wrap around the continent's tips.
#
# Geometry is chosen so that the equatorial wave path lies inside the Yin panel
# (geographic frame, λ ∈ [-135°, 135°]).
#
# Parameters (environment variables, with defaults):
#   RES    panel grid spacing in degrees    (0.5)
#   C      gravity-wave speed, m/s          (10)
#   H      layer depth, m                   (1000)
#   NU     horizontal viscosity, m²/s       (1000)
#   IC     "bump" (η bump at rest) or "kelvin" (pure equatorial Kelvin mode)   ("bump")
#   DAYS   simulated time, days             (60)
#   OUTDIR output directory                 (".")

using Oceananigans
using Oceananigans.Units
using Oceananigans.MultiRegion: remapped_field
using Printf

getenv(name, default) = parse(typeof(default), get(ENV, name, string(default)))

Δ        = getenv("RES", 0.5)
c        = getenv("C", 10.0)
H        = getenv("H", 1000.0)
ν        = getenv("NU", 1000.0)
days_sim = getenv("DAYS", 60.0)
IC       = get(ENV, "IC", "bump")
outdir   = get(ENV, "OUTDIR", ".")

g′ = c^2 / H
Ω  = Oceananigans.defaults.planet_rotation_rate
R  = Oceananigans.defaults.planet_radius
β  = 2Ω / R
Leq = sqrt(c / β)

@info @sprintf("c = %.2f m/s, g′ = %.4f m/s², √(c/β) = %.0f km, c/f(45°) = %.0f km, Kelvin speed = %.2f °/day",
               c, g′, Leq / 1e3, c / (2Ω * sind(45)) / 1e3, c * 86400 / (R * π / 180))

# ---- grid -------------------------------------------------------------------
Nφ = round(Int, 90 / Δ)
underlying_grid = YinYangGrid(CPU(); size = (3Nφ, Nφ, 1), z = (-H, 0), halo = (4, 4, 4))

# Continent bounded by meridians λc ± hw, from φs to φn (west coast at λc - hw).
const λc = 60
const hw = 12
const φn = 70
const φs = -70
const H₀ = H
Δλ(λ) = mod(λ - λc + 180, 360) - 180
is_land(λ, φ) = (abs(Δλ(λ)) ≤ hw) & (φs ≤ φ ≤ φn)
bottom_height(λ, φ) = ifelse(is_land(λ, φ), 0.0, -H₀)

grid = ImmersedBoundaryGrid(underlying_grid, GridFittedBottom(bottom_height))

# ---- model ------------------------------------------------------------------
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
const λ₀ = -60   # bump centre longitude (inside Yin, 108° west of the west coast)
const σ  = 6     # bump radius, degrees
const A  = 1.0   # amplitude (arbitrary: the model is linear)
const Leq_deg = Leq / (R * π / 180)

if IC == "bump"
    ηᵢ(λ, φ, z) = A * exp(-(Δλ₀(λ)^2 + φ^2) / 2σ^2)
    Δλ₀(λ) = mod(λ - λ₀ + 180, 360) - 180
    set!(model, η = ηᵢ)
elseif IC == "kelvin"
    # Equatorial Kelvin mode: η = A e^{-βy²/2c} F(x), u = (g′/c) η, v = 0 (geographic components)
    Δλ₀k(λ) = mod(λ - λ₀ + 180, 360) - 180
    ηₖ(λ, φ, z) = A * exp(-(φ / Leq_deg)^2 / 2) * exp(-Δλ₀k(λ)^2 / 2σ^2)
    uₖ(λ, φ, z) = g′ / c * ηₖ(λ, φ, z)
    set!(model, η = ηₖ, u = uₖ)
else
    error("unknown IC = $IC")
end

# ---- simulation -------------------------------------------------------------
# Smallest zonal spacing: panel latitude edge (45° + overlap) ≈ 52°.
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

# The free-surface displacement lives on the top face, windowed to one level (Center, Center, Face).
# The Yin-Yang remapper needs matching vertical sizes (and a KernelFunctionOperation over the
# windowed field fails the index intersection), so we copy η into a plain cell-centred field on
# each panel after every step, and remap / save that.
using Oceananigans.Utils: getregion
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

η_ll = remapped_field(η)   # η on a global lat-lon grid at the panel spacing (Hovmöllers, maps)

simulation.output_writers[:native] = JLD2Writer(model, (; η);
                                                filename = joinpath(outdir, "sphere_idealized_native.jld2"),
                                                schedule = TimeInterval(6hours),
                                                overwrite_files = true)

simulation.output_writers[:latlon] = JLD2Writer(model, (; η = η_ll);
                                                filename = joinpath(outdir, "sphere_idealized_latlon.jld2"),
                                                schedule = TimeInterval(6hours),
                                                with_halos = false,
                                                overwrite_files = true)

run!(simulation)
@info "done"
