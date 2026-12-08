# Shared plotting helpers for the globe scenes (include after `using CairoMakie, NaturalEarth`).

const GJ = NaturalEarth.GeoJSON

"Outer rings of every (multi)polygon of the NaturalEarth `land` dataset at `scale` (110, 50 or 10)."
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

on_sphere(p; r = 1.003) = Point3f(r * cosd(p[2]) * cosd(p[1]), r * cosd(p[2]) * sind(p[1]), r * sind(p[2]))

"Unit vector from the sphere's centre towards an `Axis3` camera at `azimuth`, `elevation` (radians)."
camera_direction(azimuth, elevation) = Point3f(cos(elevation) * cos(azimuth), cos(elevation) * sin(azimuth), sin(elevation))

"""
    visible_coastlines(rings, azimuth, elevation)

Coastlines on the hemisphere facing the camera, as one `Vector{Point3f}` with `NaN` breaks.
CairoMakie does not depth-test lines against the sphere mesh, so far-side coastlines would
otherwise show through the globe (mirrored) and appear to slide as the camera moves.
"""
function visible_coastlines(rings, azimuth, elevation; margin = 0.02)
    e = camera_direction(azimuth, elevation)
    gap = Point3f(NaN, NaN, NaN)
    points = Point3f[]
    for ring in rings
        previous_visible = false
        for p in ring
            q = on_sphere(p)
            visible = q[1] * e[1] + q[2] * e[2] + q[3] * e[3] > margin
            if visible
                push!(points, q)
            elseif previous_visible
                push!(points, gap)
            end
            previous_visible = visible
        end
        push!(points, gap)
    end
    return points
end

function globe!(position, azimuth, elevation; width = 480)
    ax = Axis3(position; width, height = width, aspect = :data, azimuth, elevation,
               limits = (-0.6, 0.6, -0.6, 0.6, -0.6, 0.6), viewmode = :fit, clip = false, protrusions = 0)
    hidedecorations!(ax)
    hidespines!(ax)
    return ax
end

# ---- sculpted relief -------------------------------------------------------------------------
# With RELIEF > 0 the movies draw sea-surface height as a lit 3D surface, like a sculpture: the
# globe is pushed out where η > 0 and in where η < 0 (land rises with its ETOPO elevation), and
# every vertex is coloured with the usual colormap, then lit by one lamp (ambient + diffuse +
# a soft specular glint). The colormaps are unchanged: only the lighting varies across them.
# The lighting is computed here (not by CairoMakie) so every frame shades the same way.

vdot(a, b) = a[1] * b[1] + a[2] * b[2] + a[3] * b[3]
vcross(a, b) = Vec3f(a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1])
vunit(a) = (n = sqrt(vdot(a, a)); n > 0 ? Vec3f(a[1] / n, a[2] / n, a[3] / n) : Vec3f(0, 0, 1))

"Lighting constants of the relief look."
const RELIEF_LIGHT = (ambient = 0.42f0, diffuse = 0.72f0, specular = 0.10f0, shininess = 30f0)

"""
    corner_heights!(hc, hcell)

Heights at the (Nx+1)×(Ny+1) cell corners: the mean of the cells around each corner
(i is periodic; corner Nx+1 is corner 1).
"""
function corner_heights!(hc, hcell)
    Nx, Ny = size(hcell)
    Threads.@threads for j in 1:Ny+1
        for i in 1:Nx+1
            s, n = 0f0, 0
            for jj in (j - 1, j), ii in (i - 1, i)
                1 <= jj <= Ny || continue
                s += hcell[mod1(ii, Nx), jj]
                n += 1
            end
            hc[i, j] = s / n
        end
    end
    return hc
end

"""
    relief_positions!(P, û, hc)

Corners pushed out from the unit sphere: P = (1 + h) û.
"""
function relief_positions!(P, û, hc)
    Threads.@threads for k in eachindex(P)
        P[k] = (1 + hc[k]) * û[k]
    end
    return P
end

"""
    corner_normals!(N, P)

Outward unit normals of the displaced surface at every corner, from centred differences along
the grid lines (i periodic, one-sided at the first and last rows).
"""
function corner_normals!(N, P)
    Nxp, Nyp = size(P)
    Threads.@threads for j in 1:Nyp
        jp, jm = min(j + 1, Nyp), max(j - 1, 1)
        for i in 1:Nxp
            ip = i == Nxp ? 2 : i + 1          # corner Nx+1 coincides with corner 1
            im = i == 1 ? Nxp - 1 : i - 1
            n = vcross(P[ip, j] - P[im, j], P[i, jp] - P[i, jm])
            N[i, j] = vunit(vdot(n, P[i, j]) < 0 ? -n : n)
        end
    end
    return N
end

"""
    camera_light(azimuth, elevation; left = 0.45, up = 0.55)

Lamp direction for a globe seen from an `Axis3` camera at `azimuth`, `elevation` (radians): from
over the viewer's left shoulder, a little above, so the lit side faces the viewer.
"""
function camera_light(azimuth, elevation; left = 0.45, up = 0.55)
    E = Vec3f(camera_direction(azimuth, elevation))
    R = vcross(-E, Vec3f(0, 0, 1))                       # screen right (z is up in Axis3)
    R = sum(abs2, R) < 1f-6 ? Vec3f(0, 1, 0) : vunit(R)
    U = vcross(R, -E)                                    # screen up
    return vunit(E + up * U - left * R), E
end

"Colour `base` lit with unit normal `n`, lamp `L` and viewer `V` (all unit vectors)."
function lit(base, n, L, V; k = RELIEF_LIGHT, flat = 1f0)
    d = max(vdot(n, L), 0f0)
    h = vunit(L + V)
    s = k.specular * max(vdot(n, h), 0f0)^k.shininess
    a = (k.ambient + k.diffuse * d) / flat
    return RGBAf(clamp(a * base.r + s, 0, 1), clamp(a * base.g + s, 0, 1), clamp(a * base.b + s, 0, 1), base.alpha)
end

"""
    map_light(û, east, north)

Lamp for a flat map, from the upper left of the screen and 45° up, as a 3D vector at the corner
with unit position `û`. `east` and `north` are the screen directions (2-vectors) of local east and
north on the map. Returns the lamp, the viewer (straight above) and the brightness of flat ground,
which `lit` divides by so that a flat sea keeps its colormap colour.
"""
function map_light(û, east, north)
    ê = vcross(Vec3f(0, 0, 1), û)
    ê = sum(abs2, ê) < 1f-12 ? Vec3f(1, 0, 0) : vunit(ê)
    n̂ = vcross(û, ê)
    s = (-1 / sqrt(2f0), 1 / sqrt(2f0))                 # screen direction towards the lamp
    le = s[1] * east[1] + s[2] * east[2]
    ln = s[1] * north[1] + s[2] * north[2]
    L = vunit(le * ê + ln * n̂ + û)                      # 45° above the horizon
    flat = RELIEF_LIGHT.ambient + RELIEF_LIGHT.diffuse * vdot(û, L)
    return L, Vec3f(û), flat
end

"Colour of η from a colormap lookup table spanning ±crange (NaN: the middle colour)."
lut_color(lut, η, crange) = isnan(η) ? lut[length(lut) ÷ 2 + 1] :
                            lut[1 + round(Int, (length(lut) - 1) * clamp((η + crange) / 2crange, 0, 1))]

const CELL_CORNERS = ((0, 0), (1, 0), (1, 1), (0, 1))   # vertex order of each cell's quad

"Smooth saturation: ≈ x for |x| < 0.7, levelling off at ±1 (0.84 at x = 1)."
softclip(x) = x / sqrt(sqrt(1 + x^4))

"""
    coast_taper(land, n)

1 in open sea, easing to 0 (smoothstep) over the last `n` cells before land (grid steps, periodic in i).
"""
function coast_taper(land, n)
    Nx, Ny = size(land)
    d = fill(n, Nx, Ny)
    d[land] .= 0
    for k in 1:n, j in 1:Ny, i in 1:Nx   # sweep until each sea cell knows its distance to land (≤ n)
        d[i, j] > k - 1 || continue
        for (di, dj) in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1))
            jj = j + dj
            1 <= jj <= Ny && d[mod1(i + di, Nx), jj] == k - 1 && (d[i, j] = k; break)
        end
    end
    t = Float32.(d ./ n)
    return @. t^2 * (3 - 2t)
end

"""
    relief_state(û, land, land_h, land_colors, ocean_lut, crange, relief; shade = 4, cap0 = 0, ice = RGBAf(0.9, 0.93, 0.96, 1))

Buffers for the relief look on a grid whose corners have unit positions `û` ((Nx+1)×(Ny+1)).
`land_h` is the height of each land cell (Earth radii), `relief` the height of the sea where η = `crange`
(the sea levels off past it, like the colours, and eases down to the land over the last
`coast_cells` cells before the coast; the lighting sees the full height).
The lighting sees the sea `shade` times steeper than it is drawn, so broad waves read as relief
without bulging the globe's outline (a hillshade "z-factor"; the land is lit as drawn).
`cap0` is the index of the polar-cap centre vertex (0: no cap).
"""
function relief_state(û, land, land_h, land_colors, ocean_lut, crange, relief; shade = 4, cap0 = 0, ice = RGBAf(0.9, 0.93, 0.96, 1),
                      coast_cells = 6)
    Nx, Ny = size(land)
    nv = 4Nx * Ny + (cap0 > 0 ? Nx + 2 : 0)
    return (; û, land, land_h = Float32.(land_h), land_colors, ocean_lut, crange = Float32(crange), relief = Float32(relief),
            taper = coast_taper(land, coast_cells),
            shade = Float32(shade), hcell = zeros(Float32, Nx, Ny), hc = zeros(Float32, Nx + 1, Ny + 1), P = copy(û),
            hscell = zeros(Float32, Nx, Ny), hsc = zeros(Float32, Nx + 1, Ny + 1), Ps = copy(û),
            N = Matrix{Vec3f}(undef, Nx + 1, Ny + 1),
            vertices = Vector{Point3f}(undef, nv), colors = Vector{RGBAf}(undef, nv), cap0, ice)
end

"Heights, displaced corners and normals for the sea-surface height `η` (Nx×Ny)."
function relief_heights!(st, η)
    (; land, land_h, relief, crange, shade, taper, hcell, hc, P, hscell, hsc, Ps, N, û) = st
    Nx, Ny = size(hcell)
    Threads.@threads for j in 1:Ny
        for i in 1:Nx
            ηij = Float32(η[i, j])
            # the sea levels off past ±crange like the colours (coastal Kelvin waves reach η ≈ 3 crange),
            # and the drawn surface eases down to the land near the coast so it doesn't stand up as a
            # cliff; the lighting still sees the full relief there
            sea = isnan(ηij) ? 0f0 : relief * softclip(ηij / crange)
            hcell[i, j] = land[i, j] ? land_h[i, j] : taper[i, j] * sea
            hscell[i, j] = land[i, j] ? land_h[i, j] : shade * sea
        end
    end
    corner_heights!(hc, hcell)
    relief_positions!(P, û, hc)
    corner_heights!(hsc, hscell)
    relief_positions!(Ps, û, hsc)
    corner_normals!(N, Ps)
    return st
end

"""
    relief_globe!(st, η, L, V)

Vertices (4 per cell, then the polar cap) and lit colours of the displaced globe for lamp `L` and
viewer `V`. Call `relief_heights!(st, η)` first.
"""
function relief_globe!(st, η, L, V)
    (; land, land_colors, ocean_lut, crange, P, N, hc, vertices, colors, cap0, ice) = st
    Nx, Ny = size(land)
    Threads.@threads for j in 1:Ny
        for i in 1:Nx
            base = land[i, j] ? land_colors[i, j] : lut_color(ocean_lut, η[i, j], crange)
            v = 4((i + (j - 1) * Nx) - 1)
            for (k, (di, dj)) in enumerate(CELL_CORNERS)
                vertices[v+k] = P[i+di, j+dj]
                colors[v+k] = lit(base, N[i+di, j+dj], L, V)
            end
        end
    end
    if cap0 > 0   # the cap over the pole follows the first row of corners
        vertices[cap0+1] = Point3f(0, 0, -(1 + sum(view(hc, :, 1)) / (Nx + 1)))
        colors[cap0+1] = lit(ice, Vec3f(0, 0, -1), L, V)
        for i in 1:Nx+1
            vertices[cap0+1+i] = P[i, 1]
            colors[cap0+1+i] = lit(ice, N[i, 1], L, V)
        end
    end
    return vertices, colors
end

"""
    map_lamps(û, east, north)

Lamp and flat-ground brightness at every corner of a flat map (see `map_light`); `east(a, b)` and
`north(a, b)` give the screen directions of local east and north at corner (a, b).
"""
function map_lamps(û, east, north)
    lamps = [map_light(û[a, b], east(a, b), north(a, b)) for a in axes(û, 1), b in axes(û, 2)]
    return first.(lamps), getindex.(lamps, 3)
end

land_base(c, i, j) = c
land_base(m::AbstractMatrix, i, j) = m[i, j]

"""
    relief_map!(out, cells, st, η, land_color, lamps, flats)

Colours of the quads of `cells` (a vector of (i, j), 4 vertices each, in order) on a flat map, lit
by the map lamps; no glint, so a flat sea keeps its colormap colour. Call `relief_heights!` first.
`land_color` is one colour or a matrix of colours per cell.
"""
function relief_map!(out, cells, st, η, land_color, lamps, flats)
    (; land, ocean_lut, crange, N, û) = st
    k = merge(RELIEF_LIGHT, (; specular = 0f0))
    Threads.@threads for q in eachindex(cells)
        i, j = cells[q]
        base = land[i, j] ? RGBAf(land_base(land_color, i, j)) : lut_color(ocean_lut, η[i, j], crange)
        for (m, (di, dj)) in enumerate(CELL_CORNERS)
            a, b = i + di, j + dj
            out[4(q-1)+m] = lit(base, N[a, b], lamps[a, b], û[a, b]; k, flat = flats[a, b])
        end
    end
    return out
end

"""
    map_mesh(cells, λf, φf; wrap = identity, max_spread = 10)

Quads of `cells` at their real corners on a longitude-latitude map. Each corner takes the copy of
its longitude nearest the cell's first corner, so cells on the wrap seam are drawn whole; cells
spanning more than `max_spread` degrees of longitude (next to the tripolar grid's north poles) are
dropped. Returns the kept cells, vertices and faces.
"""
function map_mesh(cells, λf, φf; wrap = identity, max_spread = 10)
    kept = Tuple{Int, Int}[]
    vertices = Point2f[]
    for (i, j) in cells
        λ₁ = wrap(λf[i, j])
        quad = map(CELL_CORNERS) do (di, dj)
            λ = wrap(λf[i+di, j+dj])
            Point2f(λ + 360 * round((λ₁ - λ) / 360), φf[i+di, j+dj])
        end
        maximum(p[1] for p in quad) - minimum(p[1] for p in quad) < max_spread || continue
        push!(kept, (i, j))
        append!(vertices, quad)
    end
    faces = [f for q in eachindex(kept) for f in (Makie.GLTriangleFace(4q - 3, 4q - 2, 4q - 1), Makie.GLTriangleFace(4q - 3, 4q - 1, 4q))]
    return kept, vertices, faces
end

"""
    relief_hovmoller(η, ocean_lut, crange, relief; xreversed = false)

Colours of a Hovmöller η[x, t] (NaN: transparent) lit as a relief, with the lamp at the upper left
of the screen. The slopes are exaggerated in proportion to `relief`.
"""
function relief_hovmoller(η, ocean_lut, crange, relief; xreversed = false)
    nx, nt = size(η)
    h(i, n) = (v = η[clamp(i, 1, nx), clamp(n, 1, nt)]; isnan(v) ? 0f0 : softclip(Float32(v / crange)))
    s = 12f0 * relief / 0.03f0   # about as steep as the maps with SHADE = 4
    L = vunit(Vec3f(xreversed ? 1 : -1, 1, sqrt(2f0)))
    up = Vec3f(0, 0, 1)
    k = merge(RELIEF_LIGHT, (; specular = 0f0))
    flat = k.ambient + k.diffuse * vdot(up, L)
    return [isnan(η[i, n]) ? RGBAf(0, 0, 0, 0) :
            lit(lut_color(ocean_lut, η[i, n], crange),
                vunit(Vec3f(-s * (h(i + 1, n) - h(i - 1, n)) / 2, -s * (h(i, n + 1) - h(i, n - 1)) / 2, 1)), L, up; k, flat)
            for i in 1:nx, n in 1:nt]
end
