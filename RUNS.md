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
| 2026-12-03 | explainer-sims | 185806341.gadi-pbs | expresssr | 00dbcf3 | SCENE=explainer_sims (pond, coast, equator; c=f=1) | done | small runs for the public explainer; 1.1 SU |
| 2026-12-03 | explainer-preview | 185806342.gadi-pbs | expresssr | 00dbcf3 | SCENE=movie_explainer PREVIEW=1, afterok 185806341.gadi-pbs | failed | title, pond, spin stills OK; arrows crashed (abstract Point3 vector); 2.1 SU |
| 2026-12-03 | explainer-preview-2 | 185807270.gadi-pbs | expresssr | ccb7dea | SCENE=movie_explainer PREVIEW=1 (all but title) | done | coast/equator too small, globe label overlap; 2.3 SU |
| 2026-12-03 | explainer-preview-3 | 185807887.gadi-pbs | expresssr | f0653a1 | PREVIEW=1 SCENES=pond:coast:equator:globe | done | coast OK; equator labels overlap, globe label overlap; 2.1 SU |
| 2026-12-03 | explainer-render (A) | 185807888.gadi-pbs | expresssr | f0653a1 | SCENES=title:pond:spin:closing, afterok 185807887.gadi-pbs | done | clips kept; 3.2 SU, 4 min |
| 2026-12-03 | explainer-render (B) | 185807889.gadi-pbs | expresssr | f0653a1 | SCENES=coast:equator, afterok 185807887.gadi-pbs | done | coast clip kept, equator superseded; 6.7 SU |
| 2026-12-03 | explainer-render (C) | 185807890.gadi-pbs | expresssr | f0653a1 | SCENES=globe, afterok 185807887.gadi-pbs | done | superseded (label overlap); 17.7 SU |
| 2026-12-03 | explainer-render-2 (equator) | 185815499.gadi-pbs | expresssr | f7ca986 | SCENES=equator | done | Computer Modern version, superseded by Gill Sans; 3.3 SU |
| 2026-12-03 | explainer-render-2 (globe) | 185815500.gadi-pbs | expresssr | f7ca986 | SCENES=globe | done | Computer Modern version, superseded by Gill Sans; 18.9 SU |
| 2026-12-03 | fetch-fonts | 185815942.gadi-pbs | copyq | f7ca986+dirty | Gillius ADF from CTAN → /g/data/v45/nc3020/fonts | done | fallback font; user then supplied GillSans.ttc (in fonts/gillsans, not in repo) |
| 2026-12-03 | explainer-preview-gill | 185816152.gadi-pbs | expresssr | 52421c7 | PREVIEW=1, Gill Sans | done | Gill Sans + Monokai OK; equator label clipped (fixed in 251ff16 before renders started); 1.4 SU |
| 2026-12-03 | explainer-render-gill (A) | 185816153.gadi-pbs | expresssr | 52421c7 | SCENES=title:pond:spin:closing, Gill Sans, afterok 185816152.gadi-pbs | done | Monokai palette; 2.6 SU |
| 2026-12-03 | explainer-render-gill (B) | 185816154.gadi-pbs | expresssr | 52421c7 | SCENES=coast:equator, Gill Sans, afterok 185816152.gadi-pbs | done | Monokai palette; 7.2 SU |
| 2026-12-03 | explainer-render-gill (C) | 185816155.gadi-pbs | expresssr | 52421c7 | SCENES=globe, Gill Sans, afterok 185816152.gadi-pbs | done | Monokai palette; 19.4 SU → joined: kelvin_waves_explained.mp4 (58 s, 4K, 14.6 MB) + 1080p (3.8 MB) |
| 2026-12-03 | tts-voices | 185820321.gadi-pbs | copyq | 09fbc41 | Piper venv + 6 voices → samples | done | six samples sent to user; ~3 min per voice on copyq |
| 2026-12-03 | explainer-preview-turntable | 185820510.gadi-pbs | expresssr | 89fd636 | PREVIEW=1 SCENES=turntable:spin | failed | out of memory (32 GB) within 2 min; 1.7 SU |
| 2026-12-03 | explainer-debug-turntable | 185821593.gadi-pbs | expresssr | 434b119 | PREVIEW=1 SCENES=turntable | failed | OOM while building: arc_arrow vcat bug |
| 2026-12-03 | explainer-debug-spin | 185821595.gadi-pbs | expresssr | 434b119 | PREVIEW=1 SCENES=spin | failed | OOM while building: arc_arrow vcat bug |
| 2026-12-03 | explainer-preview-turntable-2 | 185822028.gadi-pbs | expresssr | d5d2b2b | PREVIEW=1 SCENES=turntable:spin | done | scenes OK; turntable arrowhead too big (fixed) |
| 2026-12-03 | tts-l2arctic | 185825561.gadi-pbs | copyq | 9fcc663 | VOICES=en_US-l2arctic-medium | done | non-native multi-speaker voice |
| 2026-12-03 | explainer-audio (plan) | 185825562.gadi-pbs | expresssr | 9fcc663 | STEPS=samples:plan SPEAKER=EBVS | done | narration 113 s: far too long; script trimmed |
| 2026-12-03 | explainer-render-audio | 185825563.gadi-pbs 185825564.gadi-pbs 185825565.gadi-pbs 185825566.gadi-pbs | expresssr | 9fcc663 | SCENES A title:pond:closing B turntable:spin C coast:equator D globe; STRETCH_FILE | cancelled | held + deleted before start (narration too long) |
| 2026-12-03 | explainer-audio (mix) | 185825567.gadi-pbs | expresssr | 9fcc663 | STEPS=mix CLIP_DIR=render-audio | cancelled | deleted with the renders |
| 2026-12-03 | explainer-audio-2 (plan) | 185827352.gadi-pbs | expresssr | f9d1fb2 | STEPS=plan SPEAKER=EBVS LENGTH_SCALE=0.9 | cancelled | user picked ZHAA |
| 2026-12-03 | explainer-audio-zhaa (plan) | 185827581.gadi-pbs | expresssr | f9d1fb2 | STEPS=plan SPEAKER=ZHAA LENGTH_SCALE=0.9 | done | 75.4 s; stretch ≤1.12 except closing 1.52; 1.7 SU |
| 2026-12-03 | explainer-render-zhaa | 185827923.gadi-pbs 185827924.gadi-pbs 185827925.gadi-pbs 185827926.gadi-pbs | expresssr | 327db7e | A title:pond:closing B turntable:spin C coast:equator D globe; STRETCH_FILE zhaa | done | all clips OK; 29.6 SU total (globe 22 min) |
| 2026-12-03 | explainer-audio-zhaa (mix) | 185827927.gadi-pbs | expresssr | 327db7e | STEPS=mix CLIP_DIR=render-zhaa | done | kelvin_waves_explained_audio(_1080p).mp4, 75.4 s; 0.6 SU |
