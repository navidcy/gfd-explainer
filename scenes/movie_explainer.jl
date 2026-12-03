# A ~58-second explainer for the general public: what a Kelvin wave is, and why it hugs coasts
# and the equator. Dark background, clean shapes, a few bold colours, eased motion, short captions.
#
# Scenes (each rendered to its own clip, then joined with short fades):
#   title    a hump of water rises: "Kelvin waves"
#   pond     no rotation: the hump spreads out in rings                    (explainer_pond.jld2)
#   turntable  why spinning nudges: a ball rolled on a turntable, seen from above and by a rider
#   spin     Earth is a turntable too: moving things nudged right (north) / left (south)
#   coast    the nudge presses the hump against a coast; it slides along   (explainer_coast.jld2)
#   equator  the nudge flips sign across the equator: an invisible coast   (explainer_equator.jld2)
#   globe    the same on the real Earth (tripolar run with continents)     (sphere_tripolar.jld2)
#   closing  real-world scale and credits
#
#   OUTDIR     clips, stills and the movie go here                                     (".")
#   SIM_DIR    directory with explainer_{pond,coast,equator}.jld2 from explainer_sims.jl (OUTDIR)
#   GLOBE_DIR  directory with sphere_tripolar.jld2 from sphere_tripolar.jl            (OUTDIR)
#   SCENES     subset of scenes to render, separated by "," or ":" (all)
#   PREVIEW    1: save three stills per scene instead of clips                        (0)
#   STRETCH    per-scene time stretch, "scene=factor:scene=factor" (from audio/make_audio.py plan) ("")
#   STRETCH_FILE  file holding that string (stretch.txt written by audio/make_audio.py plan)
#   FPS        frames per second                                                      (30)
#   NE_SCALE   NaturalEarth coastline scale for the globe                             (50)
#   CONCAT     1: join this job's clips into kelvin_waves_explained.mp4 (0 when scenes are split over jobs) (1)
#   ETOPO_DIR  directory holding ETOPO_2022_v1_60s_N90W180_surface.nc
#   FONT       font file for all text (first found of: Gill Sans in FONT_DIR, Gillius ADF in
#              FONT_DIR, else Makie's Computer Modern)
#   FONT_BOLD  bold font file (matching bold of FONT when found)
#   FONT_DIR   where to look for fonts                                          (/g/data/v45/nc3020/fonts)

using Oceananigans
using Oceananigans.Units
using Oceananigans.Grids: λnodes, φnodes, φnode, λnode, xnodes, ynodes
using NumericalEarth
using NumericalEarth.DataWrangling: Metadatum
using CairoMakie
using NaturalEarth
using LinearAlgebra: norm, normalize
using Printf

Base.include(@__MODULE__, joinpath(@__DIR__, "plot_helpers.jl"))

outdir    = get(ENV, "OUTDIR", ".")
sim_dir   = get(ENV, "SIM_DIR", outdir)
globe_dir = get(ENV, "GLOBE_DIR", outdir)
scenes    = split(get(ENV, "SCENES", "title,pond,turntable,spin,coast,equator,globe,closing"), r"[,:]")
# per-scene slow-down so the narration fits, e.g. "coast=1.12:globe=1.3" (audio/make_audio.py plan prints it)
stretch_spec = haskey(ENV, "STRETCH_FILE") ? strip(read(ENV["STRETCH_FILE"], String)) : get(ENV, "STRETCH", "")
stretch = Dict(String(k) => parse(Float64, v) for (k, v) in (split(kv, "=") for kv in split(stretch_spec, ":") if !isempty(kv)))
isempty(stretch) || @info "time stretch per scene: $(stretch)"
preview   = get(ENV, "PREVIEW", "0") == "1"
fps       = parse(Int, get(ENV, "FPS", "30"))
ne_scale  = parse(Int, get(ENV, "NE_SCALE", "50"))
etopo_dir = get(ENV, "ETOPO_DIR", "/g/data/v45/nc3020/.julia/scratchspaces/0376089a-ecfe-4b0e-a64f-9c555d74d754/ETOPO")

CairoMakie.activate!(px_per_unit = 1)

# ---- font: Gill Sans if we have a copy, else the free Gillius ADF (in the style of Gill Sans) ----
font_dir = get(ENV, "FONT_DIR", "/g/data/v45/nc3020/fonts")
function find_font(patterns)
    isdir(font_dir) || return nothing
    for pattern in patterns, (root, _, files) in walkdir(font_dir), f in files
        occursin(pattern, f) && return joinpath(root, f)
    end
    return nothing
end
font_regular = get(ENV, "FONT", something(find_font([r"^GillSans\.tt[fc]$"i, r"^GilliusADF-Regular\.otf$"i]), ""))
font_bold = get(ENV, "FONT_BOLD", something(find_font([r"^GillSans-?Bold\.tt[fc]$"i, r"^GilliusADF-Bold\.otf$"i]), font_regular))
font_theme = isempty(font_regular) ? theme_latexfonts() : Theme(fonts = (; regular = font_regular, bold = font_bold))
@info "font: " * (isempty(font_regular) ? "Computer Modern (Makie)" : font_regular)

# ---- look: Monokai palette ----------------------------------------------------------------
hex(str) = (c = Makie.to_color(str); RGBf(c.r, c.g, c.b))
const BG     = hex("#272822")   # background
const FG     = hex("#F8F8F2")   # text
const DIM    = hex("#75715E")   # secondary text, outlines
const YELLOW = hex("#E6DB74")   # north
const CYAN   = hex("#66D9EF")   # south, troughs
const GREEN  = hex("#A6E22E")   # the current ("water moves")
const PINK   = hex("#F92672")   # the nudge from Earth's spin
const ORANGE = hex("#FD971F")   # crests
const SAND   = hex("#A59F85")   # land

# water: troughs cyan, rest deep slate, crests orange → yellow
const ηlo, ηhi = -0.35, 1.0
water = cgrad([CYAN, hex("#2E5A78"), hex("#25384E"), ORANGE, YELLOW], [0, 0.2, (0 - ηlo) / (ηhi - ηlo), 0.62, 1])

set_theme!(merge(Theme(backgroundcolor = BG, textcolor = FG, fontsize = 36,
                       Axis = (backgroundcolor = BG,),
                       Axis3 = (xypanelvisible = false, xzpanelvisible = false, yzpanelvisible = false)),
                 font_theme))

smooth(x) = (c = clamp(x, 0, 1); c^2 * (3 - 2c))
window(t, t₀, t₁; τ = 0.35) = min(smooth((t - t₀) / τ), smooth((t₁ - t) / τ))
fg(α) = RGBAf(FG.r, FG.g, FG.b, α)
withalpha(c, α) = RGBAf(c.r, c.g, c.b, α)

"Figure with a main area on top and two caption rows below."
function new_figure()
    fig = Figure(size = (1920, 1080))
    main = fig[1, 1] = GridLayout()
    rowsize!(fig.layout, 1, Relative(0.83))
    return fig, main
end

"Captions: (row, t₀, t₁, text) fade in and out; rows 1 and 2 sit under the main area."
function captions!(fig, t, cues; fontsize = 40)
    for (row, t₀, t₁, str) in cues
        Label(fig[1 + row, 1], str; fontsize, tellwidth = false, color = @lift(fg(window($t, t₀, t₁))))
    end
end

function arrow_points(a, b; head = 0.45, up = Vec3f(0, 0, 1))
    d = b - a
    u = normalize(d)
    n = normalize(cross3(up, u))
    h = min(head, 0.4norm(d))
    return Point3f[a, b, Point3f(NaN, NaN, NaN), b - h * u + 0.55h * n, b, b - h * u - 0.55h * n]
end
cross3(a, b) = Vec3f(a[2]b[3] - a[3]b[2], a[3]b[1] - a[1]b[3], a[1]b[2] - a[2]b[1])

"Arrow from a to b (Observables of Point3f) in an Axis3, faded by α (Observable)."
arrow3!(ax, a, b, α; color, linewidth = 6, head = 0.45, up = Vec3f(0, 0, 1)) =
    lines!(ax, @lift(arrow_points($a, $b; head, up)); color = @lift(withalpha(color, $α)), linewidth)

# ---- simulations: η(x, y, t) with linear interpolation in time ---------------------------
struct Sim
    x::Vector{Float64}
    y::Vector{Float64}
    t::Vector{Float64}
    η::Array{Float64, 3}
end
function load_sim(name; stride = (1, 1))
    fts = FieldTimeSeries(joinpath(sim_dir, "explainer_$(name).jld2"), "η")
    x = collect(xnodes(fts.grid, Center()))[1:stride[1]:end]
    y = collect(ynodes(fts.grid, Center()))[1:stride[2]:end]
    η = cat([interior(fts[n], 1:stride[1]:size(fts, 1), 1:stride[2]:size(fts, 2), 1) for n in 1:length(fts.times)]...; dims = 3)
    return Sim(x, y, collect(fts.times), η)
end
function frame(s::Sim, τ)
    n = clamp(searchsortedlast(s.t, τ), 1, length(s.t) - 1)
    w = clamp((τ - s.t[n]) / (s.t[n+1] - s.t[n]), 0, 1)
    return (1 - w) .* s.η[:, :, n] .+ w .* s.η[:, :, n+1]
end

function water_axis(position; limits, aspect, azimuth, elevation, viewmode = :fitzoom)
    ax = Axis3(position; limits, aspect, azimuth, elevation, protrusions = 0, viewmode)
    hidedecorations!(ax)
    hidespines!(ax)
    return ax
end
water_surface!(ax, x, y, Z) = surface!(ax, x, y, Z; color = Z, colormap = water, colorrange = (ηlo, ηhi))

# ---- scenes: each returns (figure, time Observable, duration in s) ------------------------
function scene_title()
    fig, main = new_figure()
    t = Observable(0.0)
    x = y = collect(range(-10, 10, length = 140))
    hump = [exp(-(xi^2 + yi^2) / 2) for xi in x, yi in y]
    Z = @lift smooth(($t - 0.4) / 2) .* hump
    ax = water_axis(main[1, 1]; limits = (-10, 10, -10, 10, -0.4, 1.1), aspect = (1, 1, 0.35),
                    azimuth = @lift(1.2π + 0.06 * $t), elevation = 0.42, viewmode = :fit)
    water_surface!(ax, x, y, Z)
    Label(main[1, 1], "Kelvin waves"; fontsize = 110, valign = :top, padding = (0, 0, 0, 40), tellwidth = false,
          tellheight = false, color = @lift(fg(smooth(($t - 0.6) / 0.8))))
    captions!(fig, t, [(1, 1.8, 99, "Why some ocean waves hug coasts — and the equator")]; fontsize = 46)
    return fig, t, 5.0
end

function scene_pond()
    s = load_sim("pond"; stride = (2, 2))
    fig, main = new_figure()
    t = Observable(0.0)
    τ = @lift 8 * smooth(($t - 0.8) / 5.8)^0.85
    Z = @lift frame(s, $τ)
    ax = water_axis(main[1, 1]; limits = (-10, 10, -10, 10, -0.4, 1.1), aspect = (1, 1, 0.5),
                    azimuth = @lift(1.25π + 0.05 * $t), elevation = 0.5)
    water_surface!(ax, s.x, s.y, Z)
    captions!(fig, t, [(1, 0.0, 3.4, "Drop a hump of water into a still pond…"),
                       (1, 3.4, 99, "…and it spreads out in rings, in every direction.")])
    return fig, t, 7.0
end

"2D arrow along a circular arc: centre c, radius r, from angle θ₀ to θ₁ (θ₁ > θ₀: anticlockwise)."
function arc_arrow(c, r, θ₀, θ₁; head = min(0.12, 0.4r))
    arc = [Point2f(c[1] + r * cos(θ), c[2] + r * sin(θ)) for θ in range(θ₀, θ₁, length = 40)]
    p = arc[end]
    d = sign(θ₁ - θ₀) .* (-sin(θ₁), cos(θ₁))                 # direction of travel at the tip
    n = (-d[2], d[1])
    tip = [Point2f(p[1] - head * d[1] + 0.55head * n[1], p[2] - head * d[2] + 0.55head * n[2]), p,
           Point2f(p[1] - head * d[1] - 0.55head * n[1], p[2] - head * d[2] - 0.55head * n[2])]
    return [arc; [Point2f(NaN, NaN)]; tip]
end

function scene_turntable()
    fig, main = new_figure()
    t = Observable(0.0)
    Ω, T, t₀ = 0.42, 3.0, 2.2                        # spin rate (rad/s), roll time to the edge, launch time
    τ = @lift clamp($t - t₀, 0, T)                   # time since the ball was rolled
    spin = @lift Ω * ($t - t₀)                       # turntable angle (0 at launch)
    ball_still(τ) = Point2f(0, τ / T)                # seen from above: straight up, centre → edge
    ball_riding(τ) = (φ = -Ω * τ; p = ball_still(τ); Point2f(cos(φ) * p[1] - sin(φ) * p[2], sin(φ) * p[1] + cos(φ) * p[2]))
    friend(θ) = Point2f(1.0 * cos(π / 2 + θ), 1.0 * sin(π / 2 + θ))
    disc_color = hex("#3E3D32")
    spokes(θ) = reduce(vcat, [[Point2f(0, 0), Point2f(cos(θ + k * π / 3), sin(θ + k * π / 3)), Point2f(NaN, NaN)] for k in 0:5])

    for (col, title, riding) in ((1, "seen from above", false), (2, "seen by someone riding the turntable", true))
        ax = Axis(main[1, col]; aspect = DataAspect(), limits = (-1.45, 1.45, -1.3, 1.45), title,
                  titlecolor = DIM, titlesize = 34, titlefont = :regular)
        hidedecorations!(ax); hidespines!(ax)
        poly!(ax, Circle(Point2f(0, 0), 1.0f0); color = disc_color, strokecolor = DIM, strokewidth = 2)
        θ = riding ? Observable(0.0) : spin
        lines!(ax, @lift(spokes($θ)); color = (DIM, 0.6), linewidth = 1.5)
        riding || lines!(ax, arc_arrow((0, 0), 1.12, -2.3, -0.85); color = DIM, linewidth = 3)
        riding || text!(ax, 0, -1.24; text = "spinning", color = DIM, fontsize = 28, align = (:center, :center))
        f = @lift friend($θ)
        scatter!(ax, f; color = PINK, markersize = 30)
        text!(ax, @lift($f + Point2f(0, 0.09)); text = "friend", color = PINK, fontsize = 28, align = (:center, :bottom))
        scatter!(ax, [Point2f(0, 0)]; color = CYAN, markersize = 22)
        path = riding ? ball_riding : ball_still
        trail = @lift $τ > 0 ? [path(s) for s in range(0, $τ, length = 60)] : [Point2f(NaN, NaN)]
        lines!(ax, trail; color = GREEN, linewidth = 5)
        scatter!(ax, @lift([path($τ)]); color = GREEN, markersize = 26)
        label, where = riding ? ("curves to the right!", Point2f(0.2, -0.22)) : ("goes straight", Point2f(0.12, 0.45))
        text!(ax, where; text = label, color = @lift(withalpha(GREEN, smooth(($t - t₀ - T + 0.2) / 0.5))), fontsize = 32,
              align = (:left, :center))
    end
    captions!(fig, t, [(1, 0.0, 99, "Why a nudge? Roll a ball from the centre of a spinning turntable toward a friend."),
                       (2, 2.4, 6.4, "Seen from above, the ball goes straight, and the friend is carried away."),
                       (2, 6.4, 99, "To someone riding along, the ball curves to the right: the Coriolis effect.")])
    return fig, t, 12.0
end

function scene_spin()
    fig, main = new_figure()
    t = Observable(0.0)
    ax = Axis(main[1, 1]; aspect = DataAspect(), limits = (-8.5, 8.5, -4.8, 4.8))
    hidedecorations!(ax); hidespines!(ax)
    lines!(ax, Rect2f(-8, -4.5, 16, 9); color = DIM, linewidth = 2)
    for y in (-3, -1.5, 1.5, 3)
        lines!(ax, [-8, 8], [y, y]; color = (DIM, 0.25), linewidth = 1)
    end
    lines!(ax, [-8, 8], [0, 0]; color = DIM, linewidth = 2, linestyle = :dash)
    text!(ax, 7.8, 0.15; text = "equator", align = (:right, :bottom), color = DIM, fontsize = 30)
    text!(ax, -7.8, 4.3; text = "north", align = (:left, :top), color = YELLOW, fontsize = 34)
    text!(ax, -7.8, -4.3; text = "south", align = (:left, :bottom), color = CYAN, fontsize = 34)
    # which way the turntable turns, seen from above each pole
    lines!(ax, arc_arrow((-6.15, 4.02), 0.27, 0.3, 2π - 0.3); color = YELLOW, linewidth = 3)
    lines!(ax, arc_arrow((-6.15, -4.02), 0.27, 2π - 0.3, 0.3); color = CYAN, linewidth = 3)
    text!(ax, 8.2, 4.8; text = "Earth's surface, flattened", align = (:right, :bottom), color = DIM, fontsize = 26)

    # moving things: turning rate ∝ sin(latitude) — clockwise in the north, anticlockwise in the south
    function path(x, y, θ; U = 1.6, k = 1.5, T = 2.4)
        pts = Point2f[]
        for n in 0:round(Int, T * fps)
            push!(pts, Point2f(x, y))
            for _ in 1:10
                h = 1 / 10fps
                θ -= k * sin(π * y / 9) * h
                x += U * cos(θ) * h
                y += U * sin(θ) * h
            end
        end
        return pts
    end
    north = [(-6.5, 3.3, 0.0), (-2.0, 1.1, 1.0π), (1.5, 1.4, 0.5π), (6.2, 3.2, -0.5π)]   # (x, y, heading)
    launches = [[(path(x, y, θ), 3.0 + 0.2i, YELLOW) for (i, (x, y, θ)) in enumerate(north)];
                [(path(x, -y, -θ), 5.2 + 0.2i, CYAN) for (i, (x, y, θ)) in enumerate(north)]]
    for (pts, t₀, color) in launches
        m = @lift clamp(floor(Int, ($t - t₀) * fps) + 1, 0, length(pts))
        trail = @lift $m ≥ 2 ? pts[1:$m] : [Point2f(NaN, NaN)]
        head = @lift $m ≥ 1 ? [pts[$m]] : [Point2f(NaN, NaN)]
        lines!(ax, trail; color = (color, 0.85), linewidth = 4)
        scatter!(ax, head; color, markersize = 22)
    end
    text!(ax, 0.2, 4.0; text = "turns right", align = (:center, :center), color = @lift(withalpha(YELLOW, smooth(($t - 4.0) / 0.5))), fontsize = 32)
    text!(ax, 0.2, -4.0; text = "turns left", align = (:center, :center), color = @lift(withalpha(CYAN, smooth(($t - 6.2) / 0.5))), fontsize = 32)

    captions!(fig, t, [(1, 0.0, 3.0, "Earth is a turntable too. Seen from above, the north turns anticlockwise…"),
                       (2, 1.0, 3.0, "…and the south turns clockwise."),
                       (1, 3.0, 99, "So moving water is nudged to the right in the north…"),
                       (2, 5.2, 99, "…and to the left in the south.")])
    return fig, t, 9.0
end

function scene_coast()
    s = load_sim("coast"; stride = (2, 1))
    fig, main = new_figure()
    t = Observable(0.0)
    τ = @lift 24 * smooth(($t - 0.8) / 9.6)^0.9
    Z = @lift frame(s, $τ)
    ax = water_axis(main[1, 1]; limits = (0, 40, -2.5, 12, -0.3, 1.3), aspect = (2.8, 1, 0.4),
                    azimuth = 0.5π + 0.2, elevation = 0.62)
    mesh!(ax, Rect3f(Vec3f(0, -2.5, -0.3), Vec3f(40, 2.5, 0.55)); color = SAND)
    water_surface!(ax, s.x, s.y, Z)
    text!(ax, Point3f(37, -1.3, 0.3); text = "land", color = BG, fontsize = 36, align = (:center, :center))
    text!(ax, Point3f(37, 9, 0); text = "ocean", color = DIM, fontsize = 36, align = (:center, :center))

    xh = @lift 8 + $τ                       # the crest moves at the wave speed (c = 1)
    α₁ = @lift window($t, 1.0, 99)
    α₂ = @lift window($t, 2.2, 99)
    arrow3!(ax, @lift(Point3f($xh - 3.5, 0.6, 1.25)), @lift(Point3f($xh + 3.5, 0.6, 1.25)), α₁; color = GREEN, head = 0.9)
    text!(ax, @lift(Point3f($xh, 0.6, 1.3)); text = "water moves", align = (:center, :bottom), fontsize = 32,
          color = @lift(withalpha(GREEN, $α₁)))
    arrow3!(ax, @lift(Point3f($xh, 6.0, 0.6)), @lift(Point3f($xh, 1.8, 0.6)), α₂; color = PINK, head = 0.9)
    text!(ax, @lift(Point3f($xh, 6.3, 0.6)); text = "nudge from Earth's spin", align = (:center, :top), fontsize = 32,
          color = @lift(withalpha(PINK, $α₂)))

    captions!(fig, t, [(1, 0.0, 5.6, "Near a coast, the nudge pushes the moving water toward the shore."),
                       (1, 5.6, 99, "The shore pushes back, so the hump stays pressed against it…"),
                       (2, 7.0, 99, "…and slides along, always with the coast on its right.")])
    return fig, t, 11.0
end

function scene_equator()
    s = load_sim("equator"; stride = (2, 1))
    fig, main = new_figure()
    t = Observable(0.0)
    τ = @lift 30 * smooth(($t - 0.8) / 9.6)^0.9
    Z = @lift frame(s, $τ)
    ax = water_axis(main[1, 1]; limits = (0, 60, -8, 8, -0.3, 1.3), aspect = (3.6, 1, 0.4),
                    azimuth = -0.5π + 0.15, elevation = 0.65)
    water_surface!(ax, s.x, s.y, Z)
    j₀ = argmin(abs.(s.y))
    equator_line = @lift [Point3f(x, 0, $Z[i, j₀] + 0.01) for (i, x) in enumerate(s.x)]
    lines!(ax, equator_line; color = (FG, 0.6), linewidth = 2, linestyle = :dash)
    text!(ax, Point3f(59, 0, 0.05); text = "equator", align = (:right, :bottom), color = DIM, fontsize = 30)
    text!(ax, Point3f(1, 7.5, 0); text = "north", align = (:left, :center), color = YELLOW, fontsize = 32)
    text!(ax, Point3f(1, -7.5, 0); text = "south", align = (:left, :center), color = CYAN, fontsize = 32)

    xh = @lift 12 + $τ
    α₁ = @lift window($t, 1.0, 99)
    α₂ = @lift window($t, 2.4, 99)
    arrow3!(ax, @lift(Point3f($xh - 3.5, 0, 1.18)), @lift(Point3f($xh + 3.5, 0, 1.18)), α₁; color = GREEN, head = 0.9)
    text!(ax, @lift(Point3f($xh, 0, 1.24)); text = "water moves east", align = (:center, :bottom), fontsize = 30,
          color = @lift(withalpha(GREEN, $α₁)))
    # the nudges, drawn on the hump's trailing (west) flank so they don't cover the crest or its label
    xn = @lift $xh - 5.5
    arrow3!(ax, @lift(Point3f($xn, 6.5, 0.3)), @lift(Point3f($xn, 2.0, 0.3)), α₂; color = PINK, head = 0.9)
    arrow3!(ax, @lift(Point3f($xn, -6.5, 0.3)), @lift(Point3f($xn, -2.0, 0.3)), α₂; color = PINK, head = 0.9)
    text!(ax, @lift(Point3f($xn - 0.8, 5.0, 0.3)); text = "nudged right", align = (:right, :center), fontsize = 32,
          color = @lift(withalpha(PINK, $α₂)))
    text!(ax, @lift(Point3f($xn - 0.8, -5.0, 0.3)); text = "nudged left", align = (:right, :center), fontsize = 32,
          color = @lift(withalpha(PINK, $α₂)))

    captions!(fig, t, [(1, 0.0, 5.6, "At the equator the nudge flips: right on the north side, left on the south side."),
                       (1, 5.6, 99, "Both push the water back toward the equator: an invisible coast…"),
                       (2, 7.0, 99, "…that the hump races along, always eastward.")])
    return fig, t, 11.0
end

function scene_globe()
    gts = FieldTimeSeries(joinpath(globe_dir, "sphere_tripolar.jld2"), "η")
    grid = gts.grid
    ugrid = grid.underlying_grid
    Nx, Ny = size(grid, 1), size(grid, 2)
    land = grid.immersed_boundary.bottom_height[1:Nx, 1:Ny, 1] .>= 0
    gdays = gts.times ./ days

    # land: ETOPO relief, hill-shaded, ice sheets pale (as in movie_sphere_tripolar.jl)
    etopo = Metadatum(:bottom_height; dataset = ETOPO2022(), dir = etopo_dir)
    elevation = Array(interior(regrid_bathymetry(ugrid, etopo; major_basins = 1), :, :, 1))
    φc = [φnode(i, j, 1, ugrid, Center(), Center(), Center()) for i in 1:Nx, j in 1:Ny]
    λc = [mod(λnode(i, j, 1, ugrid, Center(), Center(), Center()) + 180, 360) - 180 for i in 1:Nx, j in 1:Ny]
    land_lut = RGBf.(Makie.resample_cmap(cgrad([RGBf(0.46, 0.50, 0.38), RGBf(0.62, 0.58, 0.45),
                                                 RGBf(0.70, 0.62, 0.52), RGBf(0.82, 0.78, 0.74)]), 256))
    ice = RGBf(0.90, 0.93, 0.96)
    is_ice(i, j) = (φc[i, j] < -60) | ((φc[i, j] > 60) & (-75 < λc[i, j] < -10) & (elevation[i, j] > 300))
    e(i, j) = max(elevation[mod1(i, Nx), clamp(j, 1, Ny)], 0)
    land_colors = map(CartesianIndices((Nx, Ny))) do I
        i, j = Tuple(I)
        base = is_ice(i, j) ? ice : land_lut[1 + round(Int, 255 * clamp(e(i, j) / 3000, 0, 1))]
        s = clamp(1 + ((e(i - 1, j) - e(i + 1, j)) + (e(i, j + 1) - e(i, j - 1))) / 8000, 0.88, 1.08)
        RGBAf(clamp(s * base.r, 0, 1), clamp(s * base.g, 0, 1), clamp(s * base.b, 0, 1), 1)
    end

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

    lo, hi = -0.35, 0.8
    lut = RGBAf.(Makie.resample_cmap(water, 256))
    ocean(η) = lut[1 + round(Int, 255 * clamp((η - lo) / (hi - lo), 0, 1))]
    function colors(d)
        n = clamp(searchsortedlast(gdays, d), 1, length(gdays) - 1)
        w = clamp((d - gdays[n]) / (gdays[n+1] - gdays[n]), 0, 1)
        η₁ = interior(gts[n], :, :, 1); η₂ = interior(gts[n+1], :, :, 1)
        out = Vector{RGBAf}(undef, 4Nx * Ny)
        for j in 1:Ny, i in 1:Nx
            col = land[i, j] ? land_colors[i, j] : ocean((1 - w) * η₁[i, j] + w * η₂[i, j])
            v = 4((i + (j - 1) * Nx) - 1)
            out[v+1] = out[v+2] = out[v+3] = out[v+4] = col
        end
        return out
    end

    keyframes = [(0, 165, 8), (11, 228, 8), (17, 262, 10), (32, 288, 4)]   # (day, azimuth°, elevation°)
    function camera(d)
        k = clamp(searchsortedlast(first.(keyframes), d), 1, length(keyframes) - 1)
        (d₀, a₀, e₀), (d₁, a₁, e₁) = keyframes[k], keyframes[k+1]
        s = smooth((d - d₀) / (d₁ - d₀))
        return deg2rad(a₀ + s * (a₁ - a₀)), deg2rad(e₀ + s * (e₁ - e₀))
    end

    rings = land_rings(ne_scale)
    fig, main = new_figure()
    t = Observable(0.0)
    d = @lift 32 * smooth(($t - 0.5) / 10.0)^0.9
    cam = @lift camera($d)
    ax = globe!(main[1, 1], @lift($cam[1]), @lift($cam[2]); width = 860)
    mesh!(ax, vertices, faces; color = @lift(colors($d)), shading = NoShading)
    lines!(ax, @lift(visible_coastlines(rings, $cam...)); color = RGBAf(0.1, 0.1, 0.1, 0.8), linewidth = 0.8)
    text!(fig.scene, Point2f(1880, 1050); text = "computer simulation (sped up)", fontsize = 28, color = DIM,
          align = (:right, :top), space = :pixel)
    captions!(fig, t, [(1, 0.0, 5.6, "On the real Earth, a Kelvin wave crosses the Pacific along the equator…"),
                       (1, 5.6, 99, "…reaches the Americas, and splits into two waves"),
                       (2, 6.4, 99, "that hug the coasts, one heading north and one heading south.")])
    return fig, t, 11.0
end

function scene_closing()
    fig = Figure(size = (1920, 1080))
    t = Observable(0.0)
    Label(fig[1, 1], "Real Kelvin waves take about two months to cross the Pacific."; fontsize = 50,
          color = @lift(fg(smooth(($t - 0.3) / 0.6))), tellwidth = false)
    Label(fig[2, 1], "They help carry the warmth of El Niño from one side to the other."; fontsize = 50,
          color = @lift(fg(smooth(($t - 1.5) / 0.6))), tellwidth = false)
    Label(fig[3, 1], "Simulated with Oceananigans.jl and NumericalEarth.jl  ·  relief: ETOPO 2022  ·  coastlines: Natural Earth";
          fontsize = 26, color = @lift(withalpha(DIM, smooth(($t - 2.6) / 0.6))), tellwidth = false)
    rowgap!(fig.layout, 1, 30)
    rowgap!(fig.layout, 2, 200)
    return fig, t, 5.0
end

builders = Dict("title" => scene_title, "pond" => scene_pond, "turntable" => scene_turntable, "spin" => scene_spin, "coast" => scene_coast,
                "equator" => scene_equator, "globe" => scene_globe, "closing" => scene_closing)

# ---- render ---------------------------------------------------------------------------------
const FF = CairoMakie.Makie.FFMPEG_jll
clips = String[]
for name in scenes
    @info "building $(name)"; flush(stderr)
    fig, t, duration = builders[name]()
    @info "built $(name)"; flush(stderr)
    if preview
        for (k, f) in enumerate((0.2, 0.55, 0.9))
            t[] = f * duration
            @info "  frame at t = $(t[])"; flush(stderr)
            save(joinpath(outdir, "explainer_preview_$(name)_$(k).png"), fig)
        end
        @info "previewed $(name)"
    else
        raw = joinpath(outdir, "explainer_clip_$(name)_raw.mp4")
        s = get(stretch, name, 1.0)
        frames = 1:round(Int, duration * s * fps)
        wall = time_ns()
        record(fig, raw, frames; framerate = fps) do k
            t[] = (k - 1) / (s * fps)          # slowed uniformly: animation and captions together
        end
        duration *= s
        clip = joinpath(outdir, "explainer_clip_$(name).mp4")
        fade = 0.35
        vf = "fade=t=in:st=0:d=$(fade),fade=t=out:st=$(duration - fade):d=$(fade)"
        run(`$(FF.ffmpeg()) -y -loglevel error -i $raw -vf $vf -c:v libx264 -crf 18 -preset slow -pix_fmt yuv420p $clip`)
        rm(raw)
        push!(clips, clip)
        @info @sprintf("rendered %-8s %d frames in %.0f s", name, length(frames), (time_ns() - wall) * 1e-9)
    end
end

if !preview && length(clips) > 1 && get(ENV, "CONCAT", "1") == "1"
    list = joinpath(outdir, "explainer_clips.txt")
    write(list, join(["file '$(c)'" for c in clips], "\n"))
    movie = joinpath(outdir, "kelvin_waves_explained.mp4")
    run(`$(FF.ffmpeg()) -y -loglevel error -f concat -safe 0 -i $list -c copy -movflags +faststart $movie`)
    @info @sprintf("saved %s (%.1f MiB)", movie, filesize(movie) / 2^20)
end
set_theme!()
