# Render scene 5b (tripolar grid): Kelvin waves on the sphere with realistic continents.
#
#   OUTDIR    directory holding sphere_tripolar.jld2 (".")
#   C         gravity-wave speed used in the run, m/s (10) — for the theory line
#   LON0      initial longitude of the wave, °E (160)
#   NE_SCALE  NaturalEarth land scale for plotting: 110 or 50 (110)
#   DAYS_PLOT last day to plot (Inf: all saved output)
#   MOVIE     render the movie (true); false: only the Hovmöller
#
# Land is drawn from NaturalEarth polygons (pre-downloaded by pbs/fetch_data.pbs: compute nodes are offline).

using Oceananigans
using Oceananigans.Units
using Oceananigans.Grids: λnode, φnode
using CairoMakie
using NaturalEarth
using Printf

Base.include(@__MODULE__, joinpath(@__DIR__, "plot_helpers.jl"))   # works in bare modules too

getenv(name, default) = parse(typeof(default), get(ENV, name, string(default)))
outdir    = get(ENV, "OUTDIR", ".")
c         = getenv("C", 10.0)
λ₀        = getenv("LON0", 160.0)
ne_scale  = getenv("NE_SCALE", 110)
days_plot = getenv("DAYS_PLOT", Inf)

R = Oceananigans.defaults.planet_radius
deg_per_day = c * 86400 / (R * π / 180)

rings = land_rings(ne_scale)
@info "NaturalEarth $(ne_scale)m land: $(length(rings)) rings"

η_series = FieldTimeSeries(joinpath(outdir, "sphere_tripolar.jld2"), "η")
grid = η_series.grid
times = η_series.times
Nt = searchsortedlast(times, days_plot * days)
tdays = times[1:Nt] ./ days
crange = 0.5   # the initial Kelvin wave has amplitude 1 (the model is linear)

# ---- Hovmöller on the equator (the tripolar grid is latitude-longitude south of 55°N) ----
Nx, Ny = size(grid, 1), size(grid, 2)
φrow = [φnode(1, j, 1, grid, Center(), Center(), Center()) for j in 1:Ny]
jn = findfirst(>(0), φrow)                                   # first row north of the equator
λrow = [mod(λnode(i, jn, 1, grid, Center(), Center(), Center()), 360) for i in 1:Nx]
order = sortperm(λrow)
ηeq = [(η_series[n][i, jn, 1] + η_series[n][i, jn - 1, 1]) / 2 for i in order, n in 1:Nt]

fig = Figure(size = (900, 600))
ax = Axis(fig[1, 1]; xlabel = "longitude (°E)", ylabel = "time (days)", title = "η on the equator",
          xticks = 0:60:360)
hm = heatmap!(ax, λrow[order], tdays, ηeq; colormap = :balance, colorrange = (-crange, crange))
t_line = filter(t -> λ₀ + deg_per_day * t ≤ 285, tdays)
lines!(ax, λ₀ .+ deg_per_day .* t_line, t_line; color = :black, linestyle = :dash, label = "Kelvin, +c")
axislegend(ax; position = :lt)
Colorbar(fig[1, 2], hm; label = "η")
save(joinpath(outdir, "sphere_tripolar_hovmoller.png"), fig)

if get(ENV, "MOVIE", "true") == "true"

# ---- movie: fixed cameras, redraw the field each frame -------------------------------
colormap = :balance
colorrange = (-crange, crange)
land_color = :gray75

views = ((azimuth = deg2rad(205), elevation = deg2rad(8),  title = "Equatorial Pacific"),
         (azimuth = deg2rad(255), elevation = deg2rad(25), title = "The Americas: coastal Kelvin waves"))

fig = Figure(size = (1150, 1000))
title = Observable("")
Label(fig[0, 1:2], title, fontsize = 22, tellwidth = false)

globes = map(enumerate(views)) do (k, v)
    Label(fig[1, k], v.title, fontsize = 16, tellwidth = false)
    ax = globe!(fig[2, k], v.azimuth, v.elevation)
    ax
end

ax_m = Axis(fig[3, 1:2]; aspect = DataAspect(), xlabel = "longitude", ylabel = "latitude (°N)",
            limits = ((70, 430), (-80, 80)),
            xticks = (120:60:420, ["120°E", "180°", "120°W", "60°W", "0°", "60°E"]), yticks = -60:30:60)

Colorbar(fig[4, 1:2]; colormap, colorrange, vertical = false, width = 500,
         label = "sea-surface height η (initial Kelvin-wave amplitude = 1)")

coastlines = [visible_coastlines(rings, v.azimuth, v.elevation) for v in views]
globe_plots = [Any[] for _ in globes]
map_plot = Ref{Any}(nothing)

# Static land polygons on the map; the field is drawn below them (z = -1).
for shift in (0, 360), ring in rings
    poly!(ax_m, [p + Point2f(shift, 0) for p in ring]; color = land_color, strokecolor = :gray25, strokewidth = 0.4)
end

# The saved η is zero (not NaN) on land: mask it so quadmesh paints land with `nan_color` on the globes.
land = grid.immersed_boundary.bottom_height[1:Nx, 1:Ny, 1] .>= 0
ηn = CenterField(grid)

function draw_frame!(n)
    interior(ηn, :, :, 1) .= ifelse.(land, NaN, interior(η_series[n], :, :, 1))
    for (k, ax) in enumerate(globes)        # globe: field, then coastlines on top
        foreach(p -> delete!(ax, p), globe_plots[k])
        empty!(globe_plots[k])
        push!(globe_plots[k], quadmesh!(ax, ηn; colormap, colorrange, nan_color = land_color))
        push!(globe_plots[k], lines!(ax, coastlines[k]; color = :gray25, linewidth = 0.6))
    end
    isnothing(map_plot[]) || delete!(ax_m, map_plot[])
    map_plot[] = quadmesh!(ax_m, ηn; colormap, colorrange, nan_color = land_color)
    translate!(map_plot[], 0, 0, -1)
    title[] = @sprintf("Kelvin waves on Earth — day %.1f", times[n] / days)
    return nothing
end

record(draw_frame!, fig, joinpath(outdir, "sphere_tripolar.mp4"), 1:Nt; framerate = 16)

@info "rendered $(Nt) frames"

end # MOVIE
