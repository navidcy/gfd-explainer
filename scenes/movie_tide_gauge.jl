# Tide-gauge movie for scene 5b (tripolar grid): what the Kelvin wave looks like from the beach.
#
# Layout (16:9, dark theme, like movie_sphere_tripolar.jl):
#   left   Pacific map of sea-surface height with "tide gauges" marked along the American coast
#   right  sea level at each gauge (north to south), drawn as time runs; San Diego highlighted
# Each panel notes the day the wave peaks there, so the speed of the wave can be read off, and the
# length of the bump shows how long the effect lasts. If NOROT_DIR holds the same run without
# rotation (ROTATING=0), its San Diego record is drawn dashed for comparison.
#
#   OUTDIR     where the movie / preview frames go (".")
#   DATA_DIR   directory holding sphere_tripolar.jld2 of the rotating run (OUTDIR)
#   NOROT_DIR  directory holding sphere_tripolar.jld2 of the non-rotating run ("": none)
#   CRANGE     colour range ±CRANGE for η on the map (0.5)
#   NE_SCALE   NaturalEarth scale for map land: 110 or 50 (50)
#   FPS        frames per second (15)
#   PREVIEW    comma- or colon-separated frame numbers: save those frames as PNGs instead ("")
#   RELIEF     sculpted look (0: off). The map's sea surface is lit as a relief whose height is RELIEF
#              Earth radii where η = CRANGE (try 0.03, as for movie_sphere_tripolar.jl). The movie
#              name gets a "_relief" suffix.
#   SHADE      the lighting sees the sea SHADE times steeper than drawn (4)

using Oceananigans
using Oceananigans.Units
using Oceananigans.Grids: λnode, φnode, λnodes, φnodes
using CairoMakie
using NaturalEarth
using Printf

Base.include(@__MODULE__, joinpath(@__DIR__, "plot_helpers.jl"))

getenv(name, default) = parse(typeof(default), get(ENV, name, string(default)))
outdir    = get(ENV, "OUTDIR", ".")
data_dir  = get(ENV, "DATA_DIR", outdir)
norot_dir = get(ENV, "NOROT_DIR", "")
crange    = getenv("CRANGE", 0.5)
ne_scale  = getenv("NE_SCALE", 50)
fps       = getenv("FPS", 15)
relief    = Float32(getenv("RELIEF", 0.0))
shade     = getenv("SHADE", 4.0)

# ---- data ---------------------------------------------------------------------------
η_series = FieldTimeSeries(joinpath(data_dir, "sphere_tripolar.jld2"), "η")
grid = η_series.grid
ugrid = grid.underlying_grid
times = η_series.times
Nt = length(times)
tdays = times ./ days
Nx, Ny = size(grid, 1), size(grid, 2)
land = grid.immersed_boundary.bottom_height[1:Nx, 1:Ny, 1] .>= 0

# Cell centres and corners. The tripolar grid is not latitude-longitude in the north, so use the
# real coordinates (longitudes wrapped to [λcut, λcut + 360), with the cut outside the Pacific view).
λcut = 60
wrap(λ) = mod(λ - λcut, 360) + λcut
λc = [wrap(λnode(i, j, 1, ugrid, Center(), Center(), Center())) for i in 1:Nx, j in 1:Ny]
φc = [φnode(i, j, 1, ugrid, Center(), Center(), Center()) for i in 1:Nx, j in 1:Ny]
λf = wrap.(λnodes(ugrid, Face(), Face(); with_halos = true)[1:Nx+1, 1:Ny+1])
φf = φnodes(ugrid, Face(), Face(); with_halos = true)[1:Nx+1, 1:Ny+1]

# ---- tide gauges: nearest wet cell to each place ---------------------------------------
stations = [("San Francisco", -122.5, 37.8, RGBf(0.98, 0.15, 0.45)),
            ("San Diego",     -117.2, 32.7, RGBf(1.00, 0.86, 0.35)),
            ("Acapulco",       -99.9, 16.8, RGBf(0.65, 0.89, 0.18)),
            ("Galápagos",      -90.3, -0.75, RGBf(0.40, 0.85, 0.94)),
            ("Lima",           -77.2, -12.1, RGBf(0.68, 0.51, 1.00))]
highlight = "San Diego"

function nearest_wet(λ, φ)
    λ = wrap(λ)
    best, ij = Inf, (0, 0)
    for j in 1:Ny, i in 1:Nx
        land[i, j] && continue
        d = (λc[i, j] - λ)^2 * cosd(φ)^2 + (φc[i, j] - φ)^2
        d < best && ((best, ij) = (d, (i, j)))
    end
    return ij
end

gauges = map(stations) do (name, λ, φ, color)
    i, j = nearest_wet(λ, φ)
    series = [η_series[n][i, j, 1] for n in 1:Nt]
    @info @sprintf("%-14s cell (%d, %d) at %.2f°E %.2f°N, peak η = %.3f on day %.1f, min η = %.3f",
                   name, i, j, λc[i, j], φc[i, j], maximum(series), tdays[argmax(series)], minimum(series))
    (; name, λ = wrap(λ), φ, color, series, peak_day = tdays[argmax(series)], peak = maximum(series))
end

norot = nothing
if !isempty(norot_dir)
    ηn = FieldTimeSeries(joinpath(norot_dir, "sphere_tripolar.jld2"), "η")
    g = gauges[findfirst(g -> g.name == highlight, gauges)]
    i, j = nearest_wet(g.λ, g.φ)
    norot = [ηn[n][i, j, 1] for n in 1:min(Nt, length(ηn.times))]
    @info @sprintf("no rotation: %s peak η = %.3f on day %.1f", highlight, maximum(norot), tdays[argmax(norot)])
end

# ---- captions from the measured arrivals -------------------------------------------------
gal = gauges[findfirst(g -> g.name == "Galápagos", gauges)]
sd  = gauges[findfirst(g -> g.name == highlight, gauges)]
captions = [(0, "Tide gauges along the Americas, waiting for the wave from the western Pacific"),
            (gal.peak_day - 2, @sprintf("Day %.0f: the wave reaches the Galápagos, on the equator", gal.peak_day)),
            (sd.peak_day - 1, @sprintf("Day %.0f: it reaches San Diego, %.0f days after the Galápagos, running north along the coast",
                                       sd.peak_day, sd.peak_day - gal.peak_day)),
            (sd.peak_day + 4, "The sea rises for a few days, dips below normal, then settles: the visit lasts about two weeks")]
if !isnothing(norot)
    ratio = maximum(abs, norot) / maximum(abs, sd.series)
    push!(captions, (sd.peak_day + 14, ratio < 0.6 ?
          @sprintf("On an Earth that did not spin (dashed), San Diego's sea level would swing only %.0f%% as much", 100ratio) :
          "Dashed: the same wave on an Earth that does not spin"))
end
caption(t) = captions[searchsortedlast(first.(captions), t)][2]

# ---- figure ------------------------------------------------------------------------------
ocean_cmap = cgrad([RGBf(0.55, 0.85, 1.0), RGBf(0.20, 0.50, 0.85), RGBf(0.04, 0.12, 0.24),
                    RGBf(0.85, 0.30, 0.15), RGBf(1.0, 0.80, 0.35)], [0, 0.3, 0.5, 0.7, 1])
background = RGBf(0.04, 0.05, 0.08)
textcolor = RGBf(0.92, 0.93, 0.95)
set_theme!(theme_dark(); backgroundcolor = background, textcolor,
           Axis = (backgroundcolor = background, xgridvisible = false, ygridvisible = false))

frame = Observable(1)
t_obs = @lift tdays[$frame]

fig = Figure(size = (1600, 900))
Label(fig[0, 1:2], "Sea level at the beach: a Kelvin wave arrives"; fontsize = 30, font = :bold, tellwidth = false)
Label(fig[1, 1:2], @lift(@sprintf("day %4.1f  —  %s", $t_obs, caption($t_obs))); fontsize = 20, tellwidth = false)

map_ax = Axis(fig[2, 1]; aspect = DataAspect(), limits = ((125, 290), (-45, 54)),
              xticks = (150:30:270, ["150°E", "180°", "150°W", "120°W", "90°W"]), yticks = -40:20:40,
              ytickformat = vs -> [@sprintf("%d°", v) for v in vs], title = "sea-surface height")
map_land = RGBf(0.62, 0.58, 0.48)
# cells inside the view, drawn as quads at their real corners
view = (120, 295, -48, 56)
cells = [(i, j) for j in 1:Ny, i in 1:Nx
         if view[1] <= λc[i, j] <= view[2] && view[3] <= φc[i, j] <= view[4] &&
            maximum(λf[i:i+1, j:j+1]) - minimum(λf[i:i+1, j:j+1]) < 10]
map_vertices = Vector{Point2f}(undef, 4length(cells))
map_faces = Vector{Makie.GLTriangleFace}(undef, 2length(cells))
for (q, (i, j)) in enumerate(cells)
    v = 4(q - 1)
    map_vertices[v+1], map_vertices[v+2] = Point2f(λf[i, j], φf[i, j]), Point2f(λf[i+1, j], φf[i+1, j])
    map_vertices[v+3], map_vertices[v+4] = Point2f(λf[i+1, j+1], φf[i+1, j+1]), Point2f(λf[i, j+1], φf[i, j+1])
    map_faces[2q-1] = Makie.GLTriangleFace(v + 1, v + 2, v + 3)
    map_faces[2q]   = Makie.GLTriangleFace(v + 1, v + 3, v + 4)
end
ocean_lut = RGBAf.(Makie.resample_cmap(ocean_cmap, 256))
ocean_color(η) = ocean_lut[1 + round(Int, 255 * clamp((η + crange) / 2crange, 0, 1))]
map_land_a = RGBAf(map_land.r, map_land.g, map_land.b, 1)
if relief > 0
    # sculpted look: the sea surface as a relief, lit from the upper left (land stays flat under NaturalEarth)
    û = [Point3f(cosd(φf[a, b]) * cosd(λf[a, b]), cosd(φf[a, b]) * sind(λf[a, b]), sind(φf[a, b])) for a in 1:Nx+1, b in 1:Ny+1]
    rst = relief_state(û, land, zeros(Nx, Ny), map_land_a, ocean_lut, crange, relief; shade)
    lamps, flats = map_lamps(û, (a, b) -> (1f0, 0f0), (a, b) -> (0f0, 1f0))
end
map_colors = @lift begin
    η = interior(η_series[$frame], :, :, 1)
    colors = Vector{RGBAf}(undef, length(map_vertices))
    if relief > 0
        relief_heights!(rst, η)
        relief_map!(colors, cells, rst, η, map_land_a, lamps, flats)
    else
        for (q, (i, j)) in enumerate(cells)
            col = land[i, j] ? map_land_a : ocean_color(η[i, j])
            colors[4q-3] = colors[4q-2] = colors[4q-1] = colors[4q] = col
        end
    end
    colors
end
mesh!(map_ax, map_vertices, map_faces; color = map_colors, shading = NoShading)
for shift in (0, 360), ring in land_rings(ne_scale)
    poly!(map_ax, [p + Point2f(shift, 0) for p in ring]; color = map_land, strokecolor = RGBAf(0, 0, 0, 0.6), strokewidth = 0.3)
end
for g in gauges
    big = g.name == highlight
    scatter!(map_ax, [Point2f(g.λ, g.φ)]; color = g.color, markersize = big ? 18 : 12, strokecolor = :black, strokewidth = 1)
    text!(map_ax, Point2f(g.λ - 2.5, g.φ); text = g.name, color = g.color, fontsize = big ? 19 : 15,
          align = (:right, :center), font = big ? :bold : :regular)
end
Colorbar(fig[3, 1]; colormap = ocean_cmap, colorrange = (-crange, crange), vertical = false, width = 400, height = 10,
         label = "η (initial wave amplitude = 1)")

# sea level at each gauge, north to south
ylo = 1.15 * minimum(minimum(g.series) for g in gauges)
ylim = 1.15 * maximum(g.peak for g in gauges)
if !isnothing(norot)
    ylo, ylim = min(ylo, 1.15minimum(norot)), max(ylim, 1.15maximum(norot))
end
ts = GridLayout(fig[2:3, 2])
axes = map(enumerate(gauges)) do (k, g)
    big = g.name == highlight
    ax = Axis(ts[k, 1]; limits = ((0, tdays[end]), (ylo, ylim)), ylabel = "η",
              xlabel = k == length(gauges) ? "days" : "", xticklabelsvisible = k == length(gauges),
              yticks = [0], ylabelsize = 13, yticklabelsize = 12,
              backgroundcolor = big ? RGBAf(1, 1, 1, 0.04) : background)
    hlines!(ax, [0]; color = (:white, 0.25), linewidth = 0.8)
    visible = @lift [n <= $frame ? g.series[n] : NaN for n in 1:Nt]
    lines!(ax, tdays, visible; color = g.color, linewidth = big ? 3 : 2)
    if big && !isnothing(norot)
        vn = @lift [n <= $frame ? norot[n] : NaN for n in 1:length(norot)]
        lines!(ax, tdays[1:length(norot)], vn; color = (:white, 0.8), linewidth = 2, linestyle = :dash)
    end
    vlines!(ax, @lift([$t_obs]); color = (:white, 0.35), linewidth = 1)
    text!(ax, 0.01, 0.95; space = :relative, text = g.name, color = g.color, fontsize = big ? 20 : 16,
          font = big ? :bold : :regular, align = (:left, :top))
    peak_label = @lift $t_obs >= g.peak_day ? @sprintf("peak on day %.1f", g.peak_day) : ""
    text!(ax, 0.99, 0.95; space = :relative, text = peak_label, color = (g.color, 0.9), fontsize = 14, align = (:right, :top))
    ax
end
linkxaxes!(axes...)
rowgap!(ts, 4)
colsize!(fig.layout, 1, Relative(0.55))
rowgap!(fig.layout, 1, 20)

preview = get(ENV, "PREVIEW", "")
if isempty(preview)
    record(fig, joinpath(outdir, relief > 0 ? "kelvin_waves_tide_gauges_relief.mp4" : "kelvin_waves_tide_gauges.mp4"), 1:Nt;
           framerate = fps) do n
        frame[] = n
    end
else
    for n in parse.(Int, split(preview, r"[,:]"))
        frame[] = n
        save(joinpath(outdir, @sprintf("tide_gauges%s_frame%03d.png", relief > 0 ? "_relief" : "", n)), fig)
    end
end
set_theme!()
@info "rendered $(Nt) frames"
