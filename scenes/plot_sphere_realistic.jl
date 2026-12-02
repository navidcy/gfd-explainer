# Render scene 5b: Kelvin waves on the sphere with realistic continents.
#
#   OUTDIR    directory holding sphere_realistic_{native,latlon}.jld2 (".")
#   C         gravity-wave speed used in the run, m/s (10)  — for the theory line
#   LON0      initial longitude of the wave, °E (160)
#   NE_SCALE  NaturalEarth land scale for plotting: 110 or 50 (110)
#   DAYS_PLOT last day to plot (Inf: all saved output)
#   MOVIE     render the movie (true); false: only the Hovmöller
#
# Land is drawn from NaturalEarth polygons (pre-downloaded by pbs/fetch_data.pbs: compute nodes are offline).

using Oceananigans
using Oceananigans.Units
using CairoMakie
using NaturalEarth
using Printf

const GJ = NaturalEarth.GeoJSON

getenv(name, default) = parse(typeof(default), get(ENV, name, string(default)))
outdir   = get(ENV, "OUTDIR", ".")
c        = getenv("C", 10.0)
λ₀       = getenv("LON0", 160.0)
ne_scale = getenv("NE_SCALE", 110)
days_plot = getenv("DAYS_PLOT", Inf)

R = Oceananigans.defaults.planet_radius
deg_per_day = c * 86400 / (R * π / 180)

# ---- NaturalEarth land: outer rings of every (multi)polygon -------------------
function land_rings(scale)
    rings = Vector{Vector{Point2f}}()
    for feature in naturalearth("land", scale)
        geometry = GJ.geometry(feature)
        coords = GJ.coordinates(geometry)
        polygons = geometry isa GJ.MultiPolygon ? coords : [coords]
        for polygon in polygons
            push!(rings, [Point2f(p[1], p[2]) for p in first(polygon)])
        end
    end
    return rings
end

rings = land_rings(ne_scale)
@info "NaturalEarth $(ne_scale)m land: $(length(rings)) rings"

on_sphere(p; r = 1.003) = Point3f(r * cosd(p[2]) * cosd(p[1]), r * cosd(p[2]) * sind(p[1]), r * sind(p[2]))

# ---- data --------------------------------------------------------------------
η_native = FieldTimeSeries(joinpath(outdir, "sphere_realistic_native.jld2"), "η")
η_ll     = FieldTimeSeries(joinpath(outdir, "sphere_realistic_latlon.jld2"), "η")
times = η_native.times
Nt = searchsortedlast(times, days_plot * days)
crange = 0.5   # initial Kelvin-wave amplitude is 1 (the model is linear)

λ = λnodes(η_ll.grid, Center())
φ = φnodes(η_ll.grid, Center())

# ---- Hovmöller along the equator (Pacific-centred, 0–360°E) -------------------
jeq = searchsortedfirst(φ, 0)
λ360 = mod.(λ, 360)
order = sortperm(λ360)
ηeq = [ (η_ll[n][i, jeq, 1] + η_ll[n][i, jeq - 1, 1]) / 2 for i in order, n in 1:Nt ]
tdays = times[1:Nt] ./ days

fig = Figure(size = (900, 600))
ax = Axis(fig[1, 1]; xlabel = "longitude (°E)", ylabel = "time (days)", title = "η on the equator",
          xticks = 0:60:360)
hm = heatmap!(ax, λ360[order], tdays, ηeq; colormap = :balance, colorrange = (-crange, crange))
t_line = filter(t -> λ₀ + deg_per_day * t ≤ 285, tdays)
lines!(ax, λ₀ .+ deg_per_day .* t_line, t_line; color = :black, linestyle = :dash, label = "Kelvin, +c")
axislegend(ax; position = :lt)
Colorbar(fig[1, 2], hm; label = "η")
save(joinpath(outdir, "sphere_realistic_hovmoller.png"), fig)

if get(ENV, "MOVIE", "true") == "true"

# ---- movie -------------------------------------------------------------------
function globe!(position, azimuth, elevation; width = 480)
    ax = Axis3(position; width, height = width, aspect = :data, azimuth, elevation,
               limits = (-0.6, 0.6, -0.6, 0.6, -0.6, 0.6), viewmode = :fit, clip = false, protrusions = 0)
    hidedecorations!(ax)
    hidespines!(ax)
    return ax
end

frame = Observable(1)
ηn = @lift η_native[$frame]
ηmap = @lift begin
    data = interior(η_ll[$frame], :, :, 1)
    vcat(data, data)                    # repeat in longitude for a Pacific-centred map
end
title = @lift @sprintf("Kelvin waves on Earth — day %.1f", times[$frame] / days)

colormap = :balance
colorrange = (-crange, crange)
land_color = :gray75

fig = Figure(size = (1150, 1000))
Label(fig[0, 1:2], title, fontsize = 22, tellwidth = false)
Label(fig[1, 1], "Equatorial Pacific", fontsize = 16, tellwidth = false)
Label(fig[1, 2], "The Americas: coastal Kelvin waves", fontsize = 16, tellwidth = false)

# view 1 drifts east with the wave for the first 25 days; view 2 looks at the American west coast
azimuth₁ = @lift deg2rad(175 + 85 * min(times[$frame] / 25days, 1))
ax_a = globe!(fig[2, 1], azimuth₁, deg2rad(8))
ax_b = globe!(fig[2, 2], deg2rad(255), deg2rad(25))

for ax in (ax_a, ax_b)
    quadmesh!(ax, ηn; colormap, colorrange, nan_color = land_color)
    for ring in rings
        lines!(ax, on_sphere.(ring); color = :gray25, linewidth = 0.6)
    end
end

ax_m = Axis(fig[3, 1:2]; aspect = DataAspect(), xlabel = "longitude (°E)", ylabel = "latitude (°N)",
            xticks = (0:60:420, string.(mod.(0:60:420, 360))), yticks = -90:30:90)
λ2 = vcat(λ, λ .+ 360)
heatmap!(ax_m, λ2, φ, ηmap; colormap, colorrange)
for shift in (0, 360), ring in rings
    poly!(ax_m, [p + Point2f(shift, 0) for p in ring]; color = land_color, strokecolor = :gray25, strokewidth = 0.4)
end
xlims!(ax_m, 30, 390); ylims!(ax_m, -80, 80)
Colorbar(fig[4, 1:2]; colormap, colorrange, vertical = false, width = 500,
         label = "sea-surface height η (initial Kelvin-wave amplitude = 1)")

record(fig, joinpath(outdir, "sphere_realistic.mp4"), 1:Nt; framerate = 16) do n
    frame[] = n
end

@info "rendered $(Nt) frames"

end # MOVIE
