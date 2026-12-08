#!/bin/bash
# Submit the four Kelvin-wave movies in the sculpted relief look (RELIEF > 0; see the header of
# scenes/movie_sphere_tripolar.jl). Each movie gets its own run dir; the data come from the
# existing simulation run dirs, so nothing is re-simulated.
#
#   MODE=preview  (default) six PNG frames per movie
#   MODE=full     the movies (names end in _relief) plus 1080p copies
#   ACCOUNT=v46   (default) or fy29 if v46 is out of quota (nci_account -P v46)
#   RELIEF=0.03 SHADE=4 LAND_EXAG=25   look knobs, passed to every movie
#   QUEUE=expresssr
#
# Run from the repo root with everything committed (jobs run the tree as it is when they start):
#   MODE=preview pbs/relief_movies.sh
#   MODE=full ACCOUNT=fy29 pbs/relief_movies.sh
# Writes run.yaml in each run dir and prints one RUNS.md line per job.
# Memory: the tide-gauge movie peaks near 44 GB, so full renders ask for 64 GB.
# Cost on expresssr (6 SU per core-hour, 8 cores): preview at most 36 SU per movie, full at most
# 240 (64 GB counts as 13 cores); a full render takes about 30 min.
set -euo pipefail
PROJECT=${ACCOUNT:-v46}   # not $PROJECT: Gadi login shells already set it (to v45)
MODE=${MODE:-preview}
QUEUE=${QUEUE:-expresssr}
RELIEF=${RELIEF:-0.03}
SHADE=${SHADE:-4}
LAND_EXAG=${LAND_EXAG:-25}

RUNS=/scratch/v46/nc3020/gfd-explainer/runs
ROT=$RUNS/2026-12-03-sphere-tripolar-0p25
NOROT=$RUNS/2026-12-07-sphere-tripolar-0p25-norotation
ANT=$RUNS/2026-12-07-sphere-tripolar-0p25-antarctic-c40
for d in "$ROT" "$NOROT" "$ANT"; do
  [[ -f $d/sphere_tripolar.jld2 ]] || { echo "missing $d/sphere_tripolar.jld2: set ROT/NOROT/ANT in this script" >&2; exit 1; }
done
git diff --quiet HEAD -- scenes pbs || { echo "commit scenes/ and pbs/ first" >&2; exit 1; }
sha=$(git rev-parse --short HEAD)

style="RELIEF=$RELIEF,SHADE=$SHADE,LAND_EXAG=$LAND_EXAG"
case $MODE in
  preview) walltime=00:45:00; mem=48GB; frames="PREVIEW=1:41:81:121:161:221," ;;
  full)    walltime=03:00:00; mem=64GB; frames="" ;;
  *) echo "MODE is preview or full" >&2; exit 1 ;;
esac

submit() {   # slug, movie file (full mode), qsub -v list
  local slug=$1 movie=$2 vars=$3
  local dir=$RUNS/$(date +%F)-relief-$slug-$MODE
  mkdir -p "$dir"
  local id
  id=$(qsub -P "$PROJECT" -q "$QUEUE" -l walltime=$walltime,mem=$mem -o "$dir/pbs.out" -e "$dir/pbs.err" \
            -v "RUN_DIR=$dir,RENDER=0,$frames$style,$vars" pbs/sim.pbs)
  cat > "$dir/run.yaml" <<YAML
run: $(basename "$dir")
repo: gfd-explainer
git_sha: $(git rev-parse HEAD)
git_dirty: $(git diff --quiet HEAD && echo false || echo true)
job_id: $id
submitted: $(date -Iseconds)
script: pbs/sim.pbs
project: $PROJECT
queue: $QUEUE
resources: {ncpus: 8, mem: $mem, walltime: "$walltime"}
params: "RENDER=0,$frames$style,$vars"
YAML
  echo "| $(date +%F) | relief-$slug-$MODE | $id | $QUEUE ($PROJECT) | $sha | $frames$style $vars | queued | |"
  if [[ $MODE == full ]]; then
    local id2
    id2=$(qsub -P "$PROJECT" -q "$QUEUE" -l ncpus=1,mem=4GB,walltime=00:20:00,storage=scratch/v46 \
               -W depend=afterok:$id -o "$dir/ffmpeg.out" -e "$dir/ffmpeg.err" -- /bin/bash -lc \
               "module load ffmpeg/4.3.1 && ffmpeg -y -i $dir/$movie.mp4 -vf scale=1920:1080 -c:v libx264 -crf 20 -pix_fmt yuv420p $dir/${movie}_1080p.mp4")
    echo "| $(date +%F) | relief-$slug-1080p | $id2 | $QUEUE ($PROJECT) | $sha | ffmpeg 1080p copy, afterok $id | queued | |"
  fi
}

submit earth       kelvin_waves_earth_relief            "SCENE=movie_sphere_tripolar,CASE=rotating,DATA_DIR=$ROT"
submit norotation  kelvin_waves_earth_norotation_relief "SCENE=movie_sphere_tripolar,CASE=norotation,DATA_DIR=$NOROT"
submit antarctica  kelvin_waves_antarctica_relief       "SCENE=movie_sphere_tripolar,CASE=antarctic,C=40,CRANGE=0.4,FPS=10,DATA_DIR=$ANT"
submit tide-gauges kelvin_waves_tide_gauges_relief      "SCENE=movie_tide_gauge,FPS=10,DATA_DIR=$ROT,NOROT_DIR=$NOROT"
