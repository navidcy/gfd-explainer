# Runs

One line per submitted job. Run dirs: /scratch/v46/nc3020/gfd-explainer/runs/<date>-<slug>/ (see run.yaml there).
Kept results: /g/data/v46/nc3020/gfd-explainer/.

| date | slug | job id | queue | sha | key params | status | notes |
|------|------|--------|-------|-----|------------|--------|-------|
| 2026-12-02 | setup-env | 185726451.gadi-pbs | copyq | ea769e6+dirty | — | cancelled | qdel: no JULIA_CPU_TARGET; superseded by setup-env-2 |
| 2026-12-02 | sphere-yinyang-proto | 185726525.gadi-pbs | normal | d754feb | RES=0.5 C=10 H=1000 NU=1000 IC=bump DAYS=60 | cancelled | qdel before start; superseded by sphere-yinyang-proto-2 |
| 2026-12-02 | setup-env-2 | 185726704.gadi-pbs | copyq | 07c5f7a | JULIA_CPU_TARGET set | done (0.07 SU) | env OK; REPL stdlib precompile errors are harmless |
| 2026-12-02 | sphere-yinyang-proto-2 | 185726705.gadi-pbs | normalsr | 07c5f7a | RES=0.5 C=10 H=1000 NU=1000 IC=bump DAYS=60 | cancelled | qdel before start: moved to expresssr as sphere-yinyang-proto-3 |
| 2026-12-02 | sphere-yinyang-proto-3 | 185726986.gadi-pbs | expresssr | f89f518 | RES=0.5 C=10 H=1000 NU=1000 IC=bump DAYS=60 | failed | remapped_field(η): vertical size mismatch (η on top face) |
| 2026-12-02 | sphere-yinyang-proto-4 | 185727731.gadi-pbs | expresssr | 4e6136c | RES=0.5 C=10 H=1000 NU=1000 IC=bump DAYS=60 | failed | KernelFunctionOperation over windowed η: index intersection error |
| 2026-12-02 | sphere-yinyang-proto-5 | 185727981.gadi-pbs | expresssr | 07a792e | RES=0.5 C=10 H=1000 NU=1000 IC=bump DAYS=60 | cancelled | qdel: superseded by worker (sandbox) run |
| 2026-12-02 | worker | 185728035.gadi-pbs | expresssr | 4862d6d | 8 CPU, 10 h, SANDBOX=/scratch/v46/nc3020/gfd-explainer/sandbox | stopped | used for scene 5a/5b prototyping; stopped for image rebuild |
| 2026-12-02 | fetch-naturalearth | 185732415.gadi-pbs | copyq | 4862d6d+dirty | land 110m, 50m | done | downloaded OK, but compiled ~400 pkg images without JULIA_CPU_TARGET |
| 2026-12-02 | rebuild-images | 185733266.gadi-pbs | copyq | 78eefc3 | FORCE_REBUILD=true | done (0.64 SU) | rebuild pkg images with JULIA_CPU_TARGET |
| 2026-12-02 | worker-2 | 185733270.gadi-pbs | expresssr | d160121 | 8 CPU, 10 h, SANDBOX=/scratch/v46/nc3020/gfd-explainer/sandbox | stopped | rendered scene 5b movie; stopped when idle |
| 2026-12-02 | worker-3 | 185741641.gadi-pbs | expresssr | 3586cec | 8 CPU, 10 h, SANDBOX=/scratch/v46/nc3020/gfd-explainer/sandbox | stopped | tripolar realistic run + movie; stopped when idle |
| 2026-12-02 | worker-4 | 185749457.gadi-pbs | expresssr | c6beb4b | 8 CPU, 10 h, SANDBOX=/scratch/v46/nc3020/gfd-explainer/sandbox | stopped | movie polish: kelvin_waves_earth.mp4 (3200×1800, 11 MB) + 1080p copy (2.5 MB) |
| 2026-12-03 | sphere-tripolar-0p25 | 185792211.gadi-pbs | expresssr | 3fbb776 | RES=0.25 C=10 NU=1000 IC=kelvin LON0=160 DAYS=60, 16 CPU | done | 0.25° tripolar run for the final movie; 146.4 SU, 1h31 |
| 2026-12-03 | sphere-tripolar-0p25 (movie) | 185792212.gadi-pbs | expresssr | 3fbb776 | SCENE=movie_sphere_tripolar NE_SCALE=50, afterok 185792211.gadi-pbs | done | kelvin_waves_earth.mp4 at 0.25° (3200×1800, 12 MB) + 1080p (2.7 MB); 24.6 SU |
| 2026-12-07 | sphere-tripolar-0p25-norotation | 186213975.gadi-pbs | expresssr | 20533d2 | RES=0.25 C=10 NU=1000 IC=kelvin LON0=160 ROTATING=0 DAYS=60 | done | 1 h 17 min, 123 SU |
| 2026-12-07 | sphere-tripolar-0p25-antarctic | 186213976.gadi-pbs | expresssr | 20533d2 | RES=0.25 C=10 NU=1000 IC=southern LON0=140 LAT0=-63 SIGMA_KM=300 DAYS=60 | done | 1 h 38 min, 156 SU; eddy stays, coastal Kelvin wave laps Antarctica westward in ~24 days |
| 2026-12-07 | movie-antarctic-codetest | 186214016.gadi-pbs | expresssr | 54aee17 | CASE=antarctic PREVIEW on the 12-03 run's data | done | code paths OK; pole hole + map size fixed; 2.6 SU |
| 2026-12-07 | movie-norotation-preview | 186215162.gadi-pbs | expresssr | a8dd0fb | CASE=norotation PREVIEW (10 frames) | done | 3.5 SU |
| 2026-12-07 | movie-antarctic-preview | 186215163.gadi-pbs | expresssr | a8dd0fb | CASE=antarctic PREVIEW (10 frames) | done | 3.4 SU |
| 2026-12-07 | movie-tide-gauge-codetest | 186216556.gadi-pbs | expresssr | 50a0efd | PREVIEW on the 12-03 rotating run | done | map misaligned north of ~20°N (grid not lat-lon); 2.4 SU |
| 2026-12-07 | movie-tide-gauge-codetest-2 | 186217702.gadi-pbs | expresssr | e5e42b0 | PREVIEW, real cell coordinates | done | map + gauges right; 1.6 SU |
| 2026-12-07 | movie: sphere-tripolar-0p25-norotation | 186221437.gadi-pbs | expresssr | 67d0dd6 | CASE=norotation | done | kelvin_waves_earth_norotation(_1080p).mp4; 28.5 SU |
| 2026-12-07 | movie: sphere-tripolar-0p25-antarctic | 186221438.gadi-pbs | expresssr | 67d0dd6 | CASE=antarctic CRANGE=0.3 FPS=10 | done | kelvin_waves_antarctica(_1080p).mp4; 22.4 SU |
| 2026-12-07 | movie-tide-gauges | 186221439.gadi-pbs | expresssr | 67d0dd6 | DATA_DIR=12-03 0.25° run, NOROT_DIR=norotation, FPS=10 | done | kelvin_waves_tide_gauges(_1080p).mp4; no-rotation San Diego peak 0.43 on day 10 vs 1.39 on day 22.8; 8.4 SU |
| 2026-12-07 | movies-1080p | 186221440.gadi-pbs | expresssr | 67d0dd6 | ffmpeg 1080p copies of the three movies | done | 0.15 SU |
| 2026-12-07 | sphere-tripolar-0p25-antarctic-c40 | 186234422.gadi-pbs | expresssr | d1b87bc | C=40 DAYS=20 IC=southern LAT0=-67 SIGMA_KM=300 OUTPUT_HOURS=2 | done | 2 h 18 min, 222 SU; most of the hump becomes a coastal Kelvin wave, lap ~6 days, small eddy left |
| 2026-12-07 | movie-antarctic-c40-preview | 186234482.gadi-pbs | expresssr | 5f562db | CASE=antarctic C=40 CRANGE=0.4 PREVIEW (11 frames) | done | looks right; 4 SU |
| 2026-12-07 | movie: sphere-tripolar-0p25-antarctic-c40 | 186240771.gadi-pbs (+ 1080p 186240772.gadi-pbs) | expresssr | 214d236 | CASE=antarctic C=40 CRANGE=0.4 FPS=10 | done | kelvin_waves_antarctica(_1080p).mp4, 24 s; 23.6 SU |
| 2026-12-09 | relief-earth-preview | 186406667.gadi-pbs | expresssr (v46) | 49b4070 | PREVIEW=1:41:81:121:161:221,RELIEF=0.03,SHADE=4,LAND_EXAG=25 SCENE=movie_sphere_tripolar,CASE=rotating,DATA_DIR=/scratch/v46/nc3020/gfd-explainer/runs/2026-12-03-sphere-tripolar-0p25 | done | 4.5 SU; coastal Kelvin waves stand up as walls (η ≫ CRANGE) |
| 2026-12-09 | relief-norotation-preview | 186406668.gadi-pbs | expresssr (v46) | 49b4070 | PREVIEW=1:41:81:121:161:221,RELIEF=0.03,SHADE=4,LAND_EXAG=25 SCENE=movie_sphere_tripolar,CASE=norotation,DATA_DIR=/scratch/v46/nc3020/gfd-explainer/runs/2026-12-07-sphere-tripolar-0p25-norotation | done | 3.9 SU; looks right |
| 2026-12-09 | relief-antarctica-preview | 186406669.gadi-pbs | expresssr (v46) | 49b4070 | PREVIEW=1:41:81:121:161:221,RELIEF=0.03,SHADE=4,LAND_EXAG=25 SCENE=movie_sphere_tripolar,CASE=antarctic,C=40,CRANGE=0.4,FPS=10,DATA_DIR=/scratch/v46/nc3020/gfd-explainer/runs/2026-12-07-sphere-tripolar-0p25-antarctic-c40 | done | 3.4 SU; looks right |
| 2026-12-09 | relief-tide-gauges-preview | 186406670.gadi-pbs | expresssr (v46) | 49b4070 | PREVIEW=1:41:81:121:161:221,RELIEF=0.03,SHADE=4,LAND_EXAG=25 SCENE=movie_tide_gauge,FPS=10,DATA_DIR=/scratch/v46/nc3020/gfd-explainer/runs/2026-12-03-sphere-tripolar-0p25,NOROT_DIR=/scratch/v46/nc3020/gfd-explainer/runs/2026-12-07-sphere-tripolar-0p25-norotation | done | 3.8 SU; looks right |
| 2026-12-09 | relief-earth-preview-2 | 186406931.gadi-pbs | expresssr (v46) | 8c84d3b | PREVIEW=1:81:121:141:161:221 RELIEF=0.03 SHADE=4 LAND_EXAG=25 CASE=rotating, sea height clamped | queued | |
| 2026-12-09 | relief-earth-preview-3 | 186407041.gadi-pbs | expresssr (v46) | 58059f1 | PREVIEW=1:81:121:141:161:221 RELIEF=0.03 SHADE=4 LAND_EXAG=25 CASE=rotating, height and lighting clamped | done | 2.2 SU; same coastal cliffs: the cause is the sea-land height step, not the lighting |
| 2026-12-09 | relief-norotation-preview-2 | 186407048.gadi-pbs | expresssr (v46) | 58059f1 | RENDER=0,PREVIEW=1:41:121:221,RELIEF=0.03,SHADE=4,LAND_EXAG=25 SCENE=movie_sphere_tripolar,CASE=norotation,DATA_DIR=/scratch/v46/nc3020/gfd-explainer/runs/2026-12-07-sphere-tripolar-0p25-norotation | done | 2.4 SU; fine |
| 2026-12-09 | relief-antarctica-preview-2 | 186407049.gadi-pbs | expresssr (v46) | 58059f1 | RENDER=0,PREVIEW=1:41:121:221,RELIEF=0.03,SHADE=4,LAND_EXAG=25 SCENE=movie_sphere_tripolar,CASE=antarctic,C=40,CRANGE=0.4,FPS=10,DATA_DIR=/scratch/v46/nc3020/gfd-explainer/runs/2026-12-07-sphere-tripolar-0p25-antarctic-c40 | done | 2.1 SU; fine |
| 2026-12-09 | relief-tide-gauges-preview-2 | 186407050.gadi-pbs | expresssr (v46) | 58059f1 | RENDER=0,PREVIEW=1:41:121:221,RELIEF=0.03,SHADE=4,LAND_EXAG=25 SCENE=movie_tide_gauge,FPS=10,DATA_DIR=/scratch/v46/nc3020/gfd-explainer/runs/2026-12-03-sphere-tripolar-0p25,NOROT_DIR=/scratch/v46/nc3020/gfd-explainer/runs/2026-12-07-sphere-tripolar-0p25-norotation | done | 1.9 SU; hard clamp makes the day-0 hump a flat disc |
