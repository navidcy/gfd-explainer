# Render scene 5a: η on the globe (two views) plus checks against theory (Hovmöllers).
#
#   OUTDIR  directory holding sphere_idealized_{native,latlon}.jld2 (".")
#   C       gravity-wave speed used in the run, m/s (10)  — for theory lines

using Oceananigans
using Oceananigans.Units
using CairoMakie
using Printf

getenv(name, default) = parse(typeof(default), get(ENV, name, string(default)))
outdir = get(ENV, "OUTDIR", ".")
c = getenv("C", 10.0)

const λc, hw = 60, 12          # continent, as in sphere_idealized.jl
const λ₀ = -60
Ω = Oceananigans.defaults.planet_rotation_rate
R = Oceananigans.defaults.planet_radius
deg_per_day = c * 86400 / (R * π / 180)

η_native = FieldTimeSeries(joinpath(outdir, "sphere_idealized_native.jld2"), "η")
η_ll     = FieldTimeSeries(joinpath(outdir, "sphere_idealized_latlon.jld2"), "η")
times = η_native.times
Nt = length(times)

# colour range: set by the wave field after the initial adjustment
n10 = searchsortedfirst(times, 10days)
crange = 0.8 * maximum(abs, interior(η_ll[min(n10, Nt)]))
crange = round(crange, sigdigits = 1)
@info "colour range ± $crange"

# ---- Hovmöllers on the lat-lon remapped field -------------------------------
λ = λnodes(η_ll.grid, Center())
φ = φnodes(η_ll.grid, Center())
jeq = searchsortedfirst(φ, 0)                               # first row north of the equator
ηeq = [ (η_ll[n][i, jeq, 1] + η_ll[n][i, jeq - 1, 1]) / 2 for i in eachindex(λ), n in 1:Nt ]

# ocean column just west of the west coast (one grid cell offshore)
icoast = findlast(λ .< λc - hw) - 1
ηcoast = [ η_ll[n][icoast, j, 1] for j in eachindex(φ), n in 1:Nt ]

tdays = times ./ days
fig = Figure(size = (1200, 500))
ax1 = Axis(fig[1, 1]; xlabel = "longitude (°E)", ylabel = "time (days)",
           title = "η on the equator")
heatmap!(ax1, λ, tdays, ηeq; colormap = :balance, colorrange = (-crange, crange))
lines!(ax1, λ₀ .+ deg_per_day .* tdays, tdays; color = :black, linestyle = :dash, label = "Kelvin, +c")
lines!(ax1, λ₀ .- deg_per_day / 3 .* tdays, tdays; color = :gray30, linestyle = :dot, label = "Rossby, −c/3")
vlines!(ax1, [λc - hw, λc + hw]; color = :gray50)
xlims!(ax1, -180, 180); ylims!(ax1, 0, tdays[end])
axislegend(ax1; position = :rb)

ax2 = Axis(fig[1, 2]; xlabel = "latitude (°N)", ylabel = "time (days)",
           title = @sprintf("η along the west coast (λ = %.1f°E)", λ[icoast]))
heatmap!(ax2, φ, tdays, ηcoast; colormap = :balance, colorrange = (-crange, crange))
t_arrive = (λc - hw - λ₀) / deg_per_day
tc = filter(≥(t_arrive), tdays)
lines!(ax2, deg_per_day .* (tc .- t_arrive), tc; color = :black, linestyle = :dash)
lines!(ax2, -deg_per_day .* (tc .- t_arrive), tc; color = :black, linestyle = :dash)
xlims!(ax2, -90, 90); ylims!(ax2, 0, tdays[end])
save(joinpath(outdir, "sphere_idealized_hovmoller.png"), fig)

# ---- globe movie -------------------------------------------------------------
function globe!(position, azimuth, elevation; width = 450)
    ax = Axis3(position; width, height = width, aspect = :data, azimuth, elevation,
               limits = (-0.6, 0.6, -0.6, 0.6, -0.6, 0.6), viewmode = :fit, clip = false, protrusions = 0)
    hidedecorations!(ax)
    hidespines!(ax)
    return ax
end

frame = Observable(1)
ηn  = @lift η_native[$frame]
ηlln = @lift interior(η_ll[$frame], :, :, 1)
title = @lift @sprintf("Kelvin waves on a rotating sphere — day %.1f", times[$frame] / days)

colormap = :balance
colorrange = (-crange, crange)

fig = Figure(size = (1100, 950))
Label(fig[0, 1:2], title, fontsize = 22, tellwidth = false)
Label(fig[1, 1], "Equatorial view", fontsize = 16, tellwidth = false)
Label(fig[1, 2], "From the north-east: coastal Kelvin waves", fontsize = 16, tellwidth = false)
ax_a = globe!(fig[2, 1], deg2rad(0),  deg2rad(10))
ax_b = globe!(fig[2, 2], deg2rad(30), deg2rad(40))
for ax in (ax_a, ax_b)
    quadmesh!(ax, ηn; colormap, colorrange, nan_color = :gray70)
end

ax_m = Axis(fig[3, 1:2]; aspect = DataAspect(), xlabel = "longitude (°E)", ylabel = "latitude (°N)",
            xticks = -180:60:180, yticks = -90:30:90)
heatmap!(ax_m, λ, φ, ηlln; colormap, colorrange, nan_color = :gray70)
poly!(ax_m, Rect(λc - hw, -70, 2hw, 140); color = :gray70)   # continent (remapped field is 0 on land)
xlims!(ax_m, -180, 180); ylims!(ax_m, -90, 90)
Colorbar(fig[4, 1:2]; colormap, colorrange, vertical = false, width = 500, label = "sea-surface height η (arbitrary units)")

record(fig, joinpath(outdir, "sphere_idealized.mp4"), 1:Nt; framerate = 16) do n
    frame[] = n
end

@info "rendered $(Nt) frames"
