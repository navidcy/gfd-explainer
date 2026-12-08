# Explainer movie for scene 5b (tripolar grid): Kelvin waves travelling around a realistic Earth.
#
# Layout (16:9, dark theme):
#   left   one large globe; the camera follows the wave around the world
#   right  Pacific-centred map, and an equatorial Hovmöller that fills in as time runs
# Land is coloured by ETOPO 2022 relief (hill-shaded) with NaturalEarth coastlines on top.
#
# CASE picks the story told around the same layout:
#   rotating    the equatorial Kelvin wave run (IC=kelvin)                  → kelvin_waves_earth.mp4
#   norotation  the same run with ROTATING=0: identical camera and layout   → kelvin_waves_earth_norotation.mp4
#   antarctic   the Southern Ocean hump (IC=southern): the map becomes a south-polar view and the
#               Hovmöller follows the Antarctic coast                       → kelvin_waves_antarctica.mp4
#
#   CASE      rotating, norotation or antarctic (rotating)
#   OUTDIR    where the movie / preview frames go (".")
#   DATA_DIR  directory holding sphere_tripolar.jld2 (OUTDIR)
#   CRANGE    colour range ±CRANGE for η (0.5)
#   C         gravity-wave speed used in the run, m/s (10)
#   LON0      initial longitude of the wave, °E (160)
#   NE_SCALE  NaturalEarth scale for coastlines / map land: 110 or 50 (50)
#   DAYS_PLOT last day to plot (Inf: all saved output)
#   FPS       frames per second (15)
#   PREVIEW   comma- or colon-separated frame numbers: save those frames as PNGs instead of the movie ("")
#   RELIEF    sculpted look (0: off, the original flat globe). The sea surface is drawn as a lit 3D
#             surface pushed out by RELIEF Earth radii where η = CRANGE (try 0.03); the maps and the
#             Hovmöller get the same lighting. Movie names get a "_relief" suffix.
#   LAND_EXAG vertical exaggeration of the land relief when RELIEF > 0 (25)
#   SHADE     the lighting sees the sea SHADE times steeper than drawn, when RELIEF > 0 (4)
#   ETOPO_DIR directory holding ETOPO_2022_v1_60s_N90W180_surface.nc

using Oceananigans
using Oceananigans.Units
using Oceananigans.Grids: λnode, φnode, λnodes, φnodes
using NumericalEarth
using NumericalEarth.DataWrangling: Metadatum
using CairoMakie
using NaturalEarth
using Printf

Base.include(@__MODULE__, joinpath(@__DIR__, "plot_helpers.jl"))

getenv(name, default) = parse(typeof(default), get(ENV, name, string(default)))
outdir    = get(ENV, "OUTDIR", ".")
c         = getenv("C", 10.0)
λ₀        = getenv("LON0", 160.0)
ne_scale  = getenv("NE_SCALE", 50)
days_plot = getenv("DAYS_PLOT", Inf)
fps       = getenv("FPS", 15)
case      = get(ENV, "CASE", "rotating")
case in ("rotating", "norotation", "antarctic") || error("unknown CASE = $case")
relief    = Float32(getenv("RELIEF", 0.0))
land_exag = getenv("LAND_EXAG", 25.0)
shade     = getenv("SHADE", 4.0)
etopo_dir = get(ENV, "ETOPO_DIR", "/g/data/v45/nc3020/.julia/scratchspaces/0376089a-ecfe-4b0e-a64f-9c555d74d754/ETOPO")

R = Oceananigans.defaults.planet_radius
deg_per_day = c * 86400 / (R * π / 180)

# ---- data ----------------------------------------------------------------------
data_dir = get(ENV, "DATA_DIR", outdir)
η_series = FieldTimeSeries(joinpath(data_dir, "sphere_tripolar.jld2"), "η")
grid = η_series.grid
ugrid = grid.underlying_grid
times = η_series.times
Nt = searchsortedlast(times, days_plot * days)
tdays = times[1:Nt] ./ days
Nx, Ny = size(grid, 1), size(grid, 2)
land = grid.immersed_boundary.bottom_height[1:Nx, 1:Ny, 1] .>= 0
crange = getenv("CRANGE", 0.5)   # the initial wave has amplitude 1 (the model is linear)

rings = land_rings(ne_scale)
rings = [filter(p -> p[2] > -85, r) for r in rings]   # NaturalEarth's Antarctica ring runs along the pole
@info "NaturalEarth $(ne_scale)m land: $(length(rings)) rings"

# ---- colours ---------------------------------------------------------------------
# Ocean: dark navy at rest, warm crests, cool troughs — the waves glow against the dark globe.
ocean_cmap = cgrad([RGBf(0.55, 0.85, 1.0), RGBf(0.20, 0.50, 0.85), RGBf(0.04, 0.12, 0.24),
                    RGBf(0.85, 0.30, 0.15), RGBf(1.0, 0.80, 0.35)], [0, 0.3, 0.5, 0.7, 1])
ocean_lut = RGBAf.(Makie.resample_cmap(ocean_cmap, 256))
ocean_color(η) = isnan(η) ? ocean_lut[129] : ocean_lut[1 + round(Int, 255 * clamp((η + crange) / 2crange, 0, 1))]

# Land: ETOPO relief on the model grid (cached by NumericalEarth), hill-shaded, ice sheets pale.
etopo = Metadatum(:bottom_height; dataset = ETOPO2022(), dir = etopo_dir)
elevation = Array(interior(regrid_bathymetry(ugrid, etopo; major_basins = 1), :, :, 1))
φc = [φnode(i, j, 1, ugrid, Center(), Center(), Center()) for i in 1:Nx, j in 1:Ny]
λc = [mod(λnode(i, j, 1, ugrid, Center(), Center(), Center()) + 180, 360) - 180 for i in 1:Nx, j in 1:Ny]

land_lut = RGBf.(Makie.resample_cmap(cgrad([RGBf(0.46, 0.50, 0.38), RGBf(0.62, 0.58, 0.45),
                                             RGBf(0.70, 0.62, 0.52), RGBf(0.82, 0.78, 0.74)]), 256))
land_color(e) = land_lut[1 + round(Int, 255 * clamp(max(e, 0) / 3000, 0, 1))]
ice = RGBf(0.90, 0.93, 0.96)
is_ice(i, j) = (φc[i, j] < -60) | ((φc[i, j] > 60) & (-75 < λc[i, j] < -10) & (elevation[i, j] > 300))

function hillshade(i, j)
    e(i, j) = max(elevation[mod1(i, Nx), clamp(j, 1, Ny)], 0)
    slope = (e(i - 1, j) - e(i + 1, j)) + (e(i, j + 1) - e(i, j - 1))   # light from the north-west
    return clamp(1 + slope / 8000, 0.88, 1.08)
end

land_colors = map(CartesianIndices((Nx, Ny))) do I
    i, j = Tuple(I)
    base = is_ice(i, j) ? ice : land_color(elevation[i, j])
    s = relief > 0 ? 1.0 : hillshade(i, j)
    RGBAf(clamp(s * base.r, 0, 1), clamp(s * base.g, 0, 1), clamp(s * base.b, 0, 1), 1)
end

# ---- globe mesh: built once, only the per-cell colours change ------------------------
λf = λnodes(ugrid, Face(), Face(); with_halos = true)[1:Nx+1, 1:Ny+1]
φf = φnodes(ugrid, Face(), Face(); with_halos = true)[1:Nx+1, 1:Ny+1]
corner(i, j) = Point3f(cosd(φf[i, j]) * cosd(λf[i, j]), cosd(φf[i, j]) * sind(λf[i, j]), sind(φf[i, j]))

vertices = Vector{Point3f}(undef, 4Nx * Ny)
faces = Vector{Makie.GLTriangleFace}(undef, 2Nx * Ny)
for j in 1:Ny, i in 1:Nx
    q = i + (j - 1) * Nx
    v = 4(q - 1)
    vertices[v+1], vertices[v+2], vertices[v+3], vertices[v+4] = corner(i, j), corner(i+1, j), corner(i+1, j+1), corner(i, j+1)
    faces[2q-1] = Makie.GLTriangleFace(v + 1, v + 2, v + 3)
    faces[2q]   = Makie.GLTriangleFace(v + 1, v + 3, v + 4)
end

# The grid stops at 80°S: close the hole over the pole (inside Antarctica) with an ice cap, part of
# the same mesh so that CairoMakie depth-sorts it with the rest of the globe.
cap0 = length(vertices)
push!(vertices, Point3f(0, 0, -1))
append!(vertices, [corner(i, 1) for i in 1:Nx+1])
append!(faces, [Makie.GLTriangleFace(cap0 + 1, cap0 + 1 + i, cap0 + 2 + i) for i in 1:Nx])

function cell_colors(n)
    η = interior(η_series[n], :, :, 1)
    colors = fill(RGBAf(ice.r, ice.g, ice.b, 1), length(vertices))
    for j in 1:Ny, i in 1:Nx
        col = land[i, j] ? land_colors[i, j] : ocean_color(η[i, j])
        v = 4((i + (j - 1) * Nx) - 1)
        colors[v+1] = colors[v+2] = colors[v+3] = colors[v+4] = col
    end
    return colors
end

# ---- sculpted relief (RELIEF > 0): every frame moves the vertices and lights them ---------------
if relief > 0
    û = [corner(i, j) for i in 1:Nx+1, j in 1:Ny+1]
    rst = relief_state(û, land, land_exag .* max.(elevation, 0) ./ R, land_colors, ocean_lut, crange, relief;
                       shade, cap0, ice = RGBAf(ice.r, ice.g, ice.b, 1))
end

# ---- Hovmöller (the grid is latitude-longitude south of 55°N) ---------------------------
φrow = [φnode(1, j, 1, ugrid, Center(), Center(), Center()) for j in 1:Ny]
jn = findfirst(>(0), φrow)
λrow = [mod(λnode(i, jn, 1, ugrid, Center(), Center(), Center()), 360) for i in 1:Nx]
order = sortperm(λrow)
if case == "antarctic"
    # η in the first two wet cells north of the Antarctic coast, at every longitude
    jc = [something(findfirst(j -> !land[i, j], 1:Ny), 1) for i in 1:Nx]
    coastal(i) = φrow[jc[i]] < -60
    function ηcoast(n, i)
        coastal(i) || return NaN
        a, b = η_series[n][i, jc[i], 1], η_series[n][i, jc[i] + 1, 1]
        return land[i, jc[i] + 1] ? a : (a + b) / 2
    end
    ηhov = [ηcoast(n, i) for i in order, n in 1:Nt]
else
    ηhov = [land[i, jn] && land[i, jn - 1] ? NaN : (η_series[n][i, jn, 1] + η_series[n][i, jn - 1, 1]) / 2
            for i in order, n in 1:Nt]
end

# ---- camera path and captions -----------------------------------------------------------
# (day, azimuth°, elevation°): the camera follows the leading wave around the world.
ts = 10 / c                    # Antarctic timeline: times below are for c = 10 m/s
lap_days = round(Int, 24ts)
keyframes = if case == "antarctic"
    # look at the hump, then drop under Antarctica and follow the coastal wave west. For c = 10 m/s
    # the wave goes ~15°/day (one lap in ~24 days, read off the coastal Hovmöller); the Kelvin wave
    # speed is c, so all times scale with 10/c.
    [(ts * t, a, e) for (t, a, e) in
     [(0, 140, -35), (4, 95, -65), (9.5, 10, -65), (12.5, -60, -65), (18, -150, -65), (24, -220, -65),
      (36, -400, -65), (48, -580, -65), (60, -760, -65), (72, -940, -65), (84, -1120, -65)]]
else
    [(0, 165, 5), (12, 230, 8), (17, 265, 15), (27, 280, 28), (34, 318, 10),
     (42, 358, 2), (50, 390, -5), (60, 430, 0)]
end

smoothstep(x) = x^2 * (3 - 2x)
function camera(t)
    k = clamp(searchsortedlast(first.(keyframes), t), 1, length(keyframes) - 1)
    (t0, a0, e0), (t1, a1, e1) = keyframes[k], keyframes[k+1]
    x = clamp((t - t0) / (t1 - t0), 0, 1)
    s = case == "antarctic" && t0 >= 4ts ? x : smoothstep(x)   # steady turn while following the wave
    return deg2rad(a0 + s * (a1 - a0)), deg2rad(e0 + s * (e1 - e0))
end

title, captions = if case == "rotating"
    "Kelvin waves on a rotating Earth",
    [(0,  "An equatorial Kelvin wave travels east across the Pacific at c = √(g′H)"),
     (14, "At the Americas it splits into coastal Kelvin waves running poleward"),
     (20, "Coastal Kelvin waves keep the coast on their right in the north, on their left in the south"),
     (30, "Around Cape Horn and up to the equator: a new Kelvin wave crosses the Atlantic"),
     (42, "Around Africa and into the Indian Ocean"),
     (52, "Meanwhile the reflected Rossby waves drift slowly west across the Pacific")]
elseif case == "norotation"
    "The same wave on an Earth that does not spin",
    [(0,  "Same start as before, but this Earth does not spin: no Coriolis force"),
     (3,  "Nothing holds the wave to the equator: it spreads out in a widening ring"),
     (12, "It splashes onto the whole American coast at once, and bounces back"),
     (22, "No wave hugs the coast: the water just sloshes back and forth across the Pacific"),
     (34, "Without Earth's spin, nothing guides the wave around the world")]
else
    "A Kelvin wave around Antarctica",
    [(ts * t, txt) for (t, txt) in
     [(0,  "A hump of water piled up against the coast of East Antarctica"),
      (3,  "Earth's spin steers the water left, into the coast: the coast pushes back"),
      (6,  "So the hump slides along the coast, running west with the coast on its left: a Kelvin wave"),
      (11, "Into the Weddell Sea and around the Antarctic Peninsula…"),
      (18, "…past the Ross Sea…"),
      (23, "…and back where it started: one lap of Antarctica in about $lap_days days"),
      (32, "Lap after lap the wave keeps hugging the coast; only a small eddy stays behind where it started")]]
end
caption(t) = captions[searchsortedlast(first.(captions), t)][2]

# ---- figure ----------------------------------------------------------------------------
background = RGBf(0.04, 0.05, 0.08)
textcolor = RGBf(0.92, 0.93, 0.95)
set_theme!(theme_dark(); backgroundcolor = background, textcolor,
           Axis = (backgroundcolor = background, xgridvisible = false, ygridvisible = false))

frame = Observable(1)
t_obs = @lift tdays[$frame]
cam = @lift camera($t_obs)

fig = Figure(size = (1600, 900))
Label(fig[0, 1:2], title; fontsize = 30, font = :bold, tellwidth = false)
Label(fig[1, 1:2], @lift(@sprintf("day %4.1f  —  %s", $t_obs, caption($t_obs))); fontsize = 20, tellwidth = false)

globe_ax = Axis3(fig[2:3, 1]; width = 720, height = 720, aspect = :data,
                 azimuth = @lift($cam[1]), elevation = @lift($cam[2]),
                 limits = (-0.6, 0.6, -0.6, 0.6, -0.6, 0.6), viewmode = :fit, clip = false, protrusions = 0)
hidedecorations!(globe_ax); hidespines!(globe_ax)
if relief > 0
    # one update per frame: heights and normals, then the globe (lit from over the camera's shoulder);
    # the maps below reuse the heights and normals
    relief_obs = @lift begin
        η = interior(η_series[$frame], :, :, 1)
        relief_heights!(rst, η)
        L, V = camera_light(camera(tdays[$frame])...)
        verts, cols = relief_globe!(rst, η, L, V)
        (copy(verts), copy(cols), η)
    end
    colors = @lift $relief_obs[2]
    mesh!(globe_ax, @lift($relief_obs[1]), faces; color = colors, shading = NoShading)
else
    colors = @lift cell_colors($frame)
    mesh!(globe_ax, vertices, faces; color = colors, shading = NoShading)
end
lines!(globe_ax, @lift(visible_coastlines(rings, $cam...)); color = RGBAf(0.1, 0.1, 0.1, 0.8), linewidth = 0.7)

if case == "antarctic"
    # south-polar view: the model cells south of φ_edge, 0° at the top and 90°E on the right
    # (as seen from below the South Pole). Its colours are the globe's first rows of cells.
    φ_edge = -40
    polar_xy(λ, φ) = Point2f((90 + φ) * sind(λ), (90 + φ) * cosd(λ))
    jp = findlast(j -> φf[1, j + 1] <= φ_edge, 1:Ny)
    pvertices = Vector{Point2f}(undef, 4Nx * jp)
    for j in 1:jp, i in 1:Nx
        v = 4((i + (j - 1) * Nx) - 1)
        pvertices[v+1], pvertices[v+2] = polar_xy(λf[i, j], φf[i, j]), polar_xy(λf[i+1, j], φf[i+1, j])
        pvertices[v+3], pvertices[v+4] = polar_xy(λf[i+1, j+1], φf[i+1, j+1]), polar_xy(λf[i, j+1], φf[i, j+1])
    end
    map_ax = Axis(fig[2, 2]; aspect = DataAspect(), limits = (-52, 52, -52, 52), title = "sea-surface height, around the South Pole")
    hidedecorations!(map_ax); hidespines!(map_ax)
    polar_colors = if relief > 0
        # lit as a flat map, lamp at the upper left of the screen
        polar_cells = vec([(i, j) for i in 1:Nx, j in 1:jp])
        lamps_p, flats_p = map_lamps(û, (a, b) -> (cosd(λf[a, b]), -sind(λf[a, b])), (a, b) -> (sind(λf[a, b]), cosd(λf[a, b])))
        @lift relief_map!(Vector{RGBAf}(undef, 4length(polar_cells)), polar_cells, rst, $relief_obs[3], land_colors, lamps_p, flats_p)
    else
        @lift $colors[1:4Nx*jp]
    end
    mesh!(map_ax, pvertices, faces[1:2Nx*jp]; color = polar_colors, shading = NoShading)
    gap = Point2f(NaN, NaN)
    polar_coast = Point2f[]
    for ring in rings
        for p in ring
            p[2] <= φ_edge ? push!(polar_coast, polar_xy(p...)) : (isempty(polar_coast) || isnan(polar_coast[end][1]) || push!(polar_coast, gap))
        end
        push!(polar_coast, gap)
    end
    poly!(map_ax, Circle(Point2f(0, 0), 90 + φf[1, 1]); color = ice)
    lines!(map_ax, polar_coast; color = RGBAf(0.1, 0.1, 0.1, 0.8), linewidth = 0.6)
    for φc_ in (-60, φ_edge)
        lines!(map_ax, [polar_xy(λ, φc_) for λ in 0:2:360]; color = (:white, 0.25), linewidth = 0.8, linestyle = :dot)
    end
    text!(map_ax, polar_xy(180, -60); text = "60°S", color = (:white, 0.5), fontsize = 13, align = (:center, :top))
    update_map!(n) = nothing
else
    # map: η with land masked, NaturalEarth land on top
    η_map = CenterField(grid)
    η_map_obs = Observable(η_map)
    function update_map!(n)
        relief > 0 && return   # the relief map is a mesh coloured from the globe's heights
        interior(η_map, :, :, 1) .= ifelse.(land, NaN, interior(η_series[n], :, :, 1))
        notify(η_map_obs)
    end
    update_map!(1)

    map_ax = Axis(fig[2, 2]; aspect = DataAspect(), limits = ((70, 430), (-75, 80)),
                  xticks = (120:60:420, ["120°E", "180°", "120°W", "60°W", "0°", "60°E"]), yticks = -60:30:60,
                  ytickformat = vs -> [@sprintf("%d°", v) for v in vs], title = "sea-surface height")
    map_land = RGBf(0.62, 0.58, 0.48)
    if relief > 0
        # cells at their real corners, lit as a flat map (lamp at the upper left)
        map_cells, map_vertices, map_faces = map_mesh([(i, j) for j in 1:Ny for i in 1:Nx if -80 <= φc[i, j] <= 84], λf, φf;
                                                      wrap = λ -> mod(λ - 70, 360) + 70)
        lamps_m, flats_m = map_lamps(û, (a, b) -> (1f0, 0f0), (a, b) -> (0f0, 1f0))
        map_colors = @lift relief_map!(Vector{RGBAf}(undef, length(map_vertices)), map_cells, rst, $relief_obs[3],
                                       RGBAf(map_land.r, map_land.g, map_land.b, 1), lamps_m, flats_m)
        mesh!(map_ax, map_vertices, map_faces; color = map_colors, shading = NoShading)
    else
        quadmesh!(map_ax, η_map_obs; colormap = ocean_cmap, colorrange = (-crange, crange), nan_color = map_land)
    end
    for shift in (0, 360), ring in rings
        poly!(map_ax, [p + Point2f(shift, 0) for p in ring]; color = map_land, strokecolor = RGBAf(0, 0, 0, 0.6), strokewidth = 0.3)
    end
end

# Hovmöller that fills in as time runs
hov_ax = if case == "antarctic"
    # the wave runs west along the coast: reverse the axis so it moves to the right
    Axis(fig[3, 2]; xlabel = "longitude along the Antarctic coast (°E), westward →", ylabel = "days",
         limits = ((0, 360), (0, tdays[end])), xticks = 0:60:360, xreversed = true, title = "the Antarctic coast, through time")
else
    Axis(fig[3, 2]; xlabel = "longitude along the equator (°E)", ylabel = "days",
         limits = ((0, 360), (0, tdays[end])), xticks = 0:60:360, title = "the equator, through time")
end
ηhov_obs = @lift begin
    m = copy(ηhov)
    m[:, $frame+1:end] .= NaN
    m
end
if relief > 0
    hov_colors = relief_hovmoller(ηhov, ocean_lut, crange, relief; xreversed = case == "antarctic")
    dt = tdays[2] - tdays[1]
    hov_image = @lift begin
        m = copy(hov_colors)
        m[:, $frame+1:end] .= RGBAf(0, 0, 0, 0)
        m
    end
    image!(hov_ax, 0 .. 360, (tdays[1] - dt / 2) .. (tdays[end] + dt / 2), hov_image; interpolate = false)
else
    heatmap!(hov_ax, λrow[order], tdays, ηhov_obs; colormap = ocean_cmap, colorrange = (-crange, crange), nan_color = :transparent)
end
if case != "antarctic"
    t_line = filter(t -> λ₀ + deg_per_day * t ≤ 282, tdays)
    lines!(hov_ax, λ₀ .+ deg_per_day .* t_line, t_line; color = (:white, 0.7), linestyle = :dash, label = "c = $(round(Int, c)) m/s")
end
hlines!(hov_ax, @lift([$t_obs]); color = (:white, 0.4), linewidth = 1)
case != "antarctic" && axislegend(hov_ax; position = :rb, framevisible = false)

Colorbar(fig[4, 2]; colormap = ocean_cmap, colorrange = (-crange, crange), vertical = false, width = 400,
         label = case == "antarctic" ? "η (initial hump height = 1)" : "η (initial wave amplitude = 1)", height = 10)
colsize!(fig.layout, 1, Fixed(800))
rowgap!(fig.layout, 6)
rowgap!(fig.layout, 1, 30)   # keep the globe clear of the caption
case == "antarctic" && rowsize!(fig.layout, 2, Auto(1.8))   # the polar map is square: give it more height

preview = get(ENV, "PREVIEW", "")
if isempty(preview)
    movie = Dict("rotating" => "kelvin_waves_earth.mp4", "norotation" => "kelvin_waves_earth_norotation.mp4",
                 "antarctic" => "kelvin_waves_antarctica.mp4")[case]
    relief > 0 && (movie = replace(movie, ".mp4" => "_relief.mp4"))
    record(fig, joinpath(outdir, movie), 1:Nt; framerate = fps) do n
        update_map!(n)
        frame[] = n
    end
else
    for n in parse.(Int, split(preview, r"[,:]"))
        update_map!(n)
        frame[] = n
        save(joinpath(outdir, @sprintf("%s%s_frame%03d.png", case, relief > 0 ? "_relief" : "", n)), fig)
    end
end

set_theme!()
@info "rendered $(Nt) frames"
