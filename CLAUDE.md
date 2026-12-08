# gfd-explainer

Explainer movies of geophysical fluid dynamics for the public, starting with Kelvin waves.
Simulations use Oceananigans + NumericalEarth (ETOPO coastlines); rendering uses CairoMakie +
NaturalEarth. The global Gadi rules in ~/.claude/CLAUDE.md apply. Use the gadi-submit,
gadi-status and gadi-analyse skills.

## Branches
- `main`: the sphere scenes, PBS scripts and all four Earth movies (PRs #1 and #2).
- `kelvin-explainer-public`: builds on PR #1 and adds the narrated 75 s explainer
  (scenes/explainer_sims.jl, scenes/movie_explainer.jl, audio/, pbs/audio.pbs). It exists only
  on Gadi and has not been pushed yet.

Simulations and renders need Gadi (PBS, /scratch, /g/data). A cloud session can edit code,
captions and narration text, but it can't run jobs or see the outputs.

## Model (scenes/sphere_*.jl)
- Linear, single-layer, reduced-gravity shallow water: HydrostaticFreeSurfaceModel with Nz = 1,
  no momentum advection, ExplicitFreeSurface(g′ = c²/H), SplitRungeKutta3.
- sphere_idealized.jl / sphere_realistic.jl use a Yin-Yang grid. sphere_realistic.jl went
  unstable next to New Guinea where the Yin-Yang panels overlap.
- sphere_tripolar.jl is the production scene: TripolarGrid plus an ImmersedBoundaryGrid with an
  ETOPO land mask. One-cell inlets are filled by clean_mask.
- Every knob is an ENV var, documented in the file header:
  - RES, C, H, NU, DAYS, CFL, OUTPUT_HOURS
  - IC = kelvin | bump | southern, with LON0, LAT0, SIGMA, SIGMA_KM
  - ROTATING (0 sets coriolis = nothing)
- Δt = CFL·Δmin/c, so cost scales with c. At 0.25° and 16 CPUs on expresssr:
  - c = 10, 60 days: about 150 SU
  - c = 40, 20 days: about 220 SU

## Movies
All movies are 3200×1800, then transcoded to a 1080p copy with ffmpeg/4.3.1 (crf 20).

| movie | script | run | lesson |
|---|---|---|---|
| kelvin_waves_earth | movie_sphere_tripolar.jl, CASE=rotating | IC=kelvin, C=10 | — |
| kelvin_waves_earth_norotation | CASE=norotation | ROTATING=0, same camera | — |
| kelvin_waves_antarctica | CASE=antarctic | IC=southern, C=40, LAT0=-67, OUTPUT_HOURS=2 | see below |
| kelvin_waves_tide_gauges | movie_tide_gauge.jl | the IC=kelvin run (DATA_DIR) and the norotation run (NOROT_DIR) | — |

- **Antarctica lesson:** with c = 10 the deformation radius near Antarctica is about 75 km. A
  300 km hump then stays put as an eddy, and the Kelvin wave is a 3-cell thread. Making c/f
  about the hump size and centring the hump on the coast turns most of it into the wave.
- **Antarctic camera and caption times** are written for c = 10 and scaled by 10/c.
- **Public explainer:** the narrated 75 s film lives on branch kelvin-explainer-public:
  - scripts: scenes/explainer_sims.jl, scenes/movie_explainer.jl
  - audio: audio/make_audio.py and pbs/audio.pbs, with Piper TTS and the L2-ARCTIC voice,
    speaker ZHAA
  - The narration is a placeholder: the user will record their own voice, and swapping it in is
    just the `mix` step.
- **Relief look:** RELIEF > 0 (e.g. 0.03) draws η as a lit 3D surface on the globe, and lights the
  maps and Hovmöller as relief, with the colormaps unchanged (helpers in scenes/plot_helpers.jl).
  SHADE steepens only the lighting; LAND_EXAG lifts the land. Output names end in `_relief`.
  pbs/relief_movies.sh submits all four (MODE=preview|full, ACCOUNT=v46|fy29; not PROJECT, which Gadi login shells set to v45).
- **Style for public movies:** Gill Sans and the Monokai palette. The licensed GillSans.ttc in
  /g/data/v45/nc3020/fonts/gillsans/ must never enter the repo.

## Running
- pbs/sim.pbs runs scenes/$SCENE.jl, then scenes/plot_$SCENE.jl unless RENDER=0. It defaults to
  expresssr (prototyping). Movies go through the same script with
  SCENE=movie_sphere_tripolar or SCENE=movie_tide_gauge.
- `qsub -v` values can't contain commas or spaces, so list values use ':'
  (e.g. PREVIEW=1:61:121). PREVIEW renders only those frames as PNGs: check them before a full
  render.
- Short one-off jobs (e.g. an ffmpeg transcode) go inline as
  `qsub ... -- /bin/bash -lc "module load ffmpeg/4.3.1 && ..."`, chained with
  `-W depend=afterok:<id>`.
- pbs/setup_env.pbs (copyq) handles Pkg instantiate/precompile with JULIA_CPU_TARGET.
  pbs/fetch_data.pbs (copyq) downloads NaturalEarth land polygons; ETOPO 2022 is already in
  ETOPO_DIR (see sphere_tripolar.jl).
- pbs/worker.pbs with tools/worker.jl is a warm Julia session that runs every *.jl dropped into
  SANDBOX. Stop it with SANDBOX/STOP when idle.
- Jobs run the working tree as it is when they START: commit before submitting, and don't
  switch branches while jobs are queued.

## Pitfalls
- **The TripolarGrid is lat-lon only in the south and near the equator.** North of about 20°N,
  use the real λnode/φnode 2D coordinates. Assuming lat-lon misplaces the northern coasts by
  1–2°.
- **The grid stops at 80°S.** Globe renders close the hole with an ice cap inside the same mesh
  (CairoMakie depth-sorts only within one plot). Drop NaturalEarth's polar ring (lat < -85).
- **η lives on the top face** (windowed field): copy it into a CenterField before output or
  remapping.
- **Compute nodes have no internet:** data and packages are fetched in copyq jobs only.

## Records
- RUNS.md has one line per job.
- Run dirs are /scratch/v46/nc3020/gfd-explainer/runs/<date>-<slug>/, each with a run.yaml.
- Keeper movies are copied to /g/data/v46/nc3020/gfd-explainer/<run>/.
