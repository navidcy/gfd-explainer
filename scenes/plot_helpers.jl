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
