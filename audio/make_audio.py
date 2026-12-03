"""Narration and music for the Kelvin-wave explainer (scenes/movie_explainer.jl).

Two steps:

  plan   read every narration cue with Piper, measure it, and work out how much each scene must be
         slowed down (a uniform time stretch of animation + captions) so its narration fits.
         Writes cues/*.wav and plan.json; prints the STRETCH string for movie_explainer.jl.

  mix    build the narration track from plan.json, synthesize an ambient music bed (chord changes on
         the scene cuts, ducked under the voice), and mux both into the rendered movie.

  python audio/make_audio.py plan --voice /path/en_GB-alan-medium.onnx --out RUN_DIR
  python audio/make_audio.py mix  --out RUN_DIR --video RUN_DIR/kelvin_waves_explained.mp4

Needs numpy and the `piper` CLI (pbs/setup_tts.pbs installs both), and ffmpeg for the final mux.
"""

import argparse
import json
import subprocess
import wave
from pathlib import Path

import numpy as np

RATE = 48_000

# Scenes in order: (name, duration in s before stretching) — must match movie_explainer.jl.
SCENES = [("title", 5.0), ("pond", 7.0), ("turntable", 12.0), ("spin", 9.0), ("coast", 11.0),
          ("equator", 11.0), ("globe", 11.0), ("closing", 5.0)]

# Narration cues: (scene, time in the scene when the matching caption appears, text).
CUES = [
    ("title", 0.9, "Kelvin waves. Why some ocean waves hug coasts, and the equator."),
    ("pond", 0.3, "Drop a hump of water into a still pond,"),
    ("pond", 3.4, "and it spreads out in rings, in every direction."),
    ("turntable", 0.2, "Why a nudge? Roll a ball from the centre of a spinning turntable, toward a friend at the edge."),
    ("turntable", 2.4, "Seen from above, the ball goes straight, and the friend is carried away."),
    ("turntable", 6.4, "But to someone riding the turntable, the ball curves to the right. This is the Coriolis effect."),
    ("spin", 0.2, "Earth is a turntable too. Seen from above, the north turns anticlockwise, and the south, clockwise."),
    ("spin", 3.0, "So moving water is nudged to the right in the north, and to the left in the south."),
    ("coast", 0.3, "Near a coast, the nudge pushes the moving water toward the shore."),
    ("coast", 5.6, "The shore pushes back, so the hump stays pressed against it,"),
    ("coast", 7.0, "and slides along, always with the coast on its right."),
    ("equator", 0.3, "At the equator, the nudge flips: right on the north side, left on the south side."),
    ("equator", 5.6, "Both push the water back toward the equator. An invisible coast,"),
    ("equator", 7.0, "that the hump races along, always eastward."),
    ("globe", 0.3, "On the real Earth, a Kelvin wave crosses the Pacific along the equator,"),
    ("globe", 5.6, "reaches the Americas, and splits into two waves that hug the coasts, one heading north, and one heading south."),
    ("closing", 0.3, "Real Kelvin waves take about two months to cross the Pacific."),
    ("closing", 1.5, "They help carry the warmth of El Niño from one side to the other."),
]
GAP = 0.25        # minimum silence between cues, s
TAIL = 0.5        # silence after a scene's last cue before the cut, s


def read_wav(path):
    with wave.open(str(path)) as w:
        n, rate, width, channels = w.getnframes(), w.getframerate(), w.getsampwidth(), w.getnchannels()
        data = np.frombuffer(w.readframes(n), dtype={2: np.int16, 4: np.int32}[width]).astype(np.float64)
    data = data.reshape(-1, channels).mean(axis=1) / (2 ** (8 * width - 1))
    if rate != RATE:   # linear resampling is fine for speech at these rates
        t_old = np.arange(len(data)) / rate
        data = np.interp(np.arange(int(len(data) * RATE / rate)) / RATE, t_old, data)
    return data


def write_wav(path, stereo):
    pcm = (np.clip(stereo, -1, 1) * 32767).astype(np.int16)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(pcm.tobytes())


def trim(x, threshold=1e-3):
    loud = np.flatnonzero(np.abs(x) > threshold)
    return x[loud[0]:loud[-1] + 1] if len(loud) else x


def resolve_speaker(voice, speaker):
    """Speaker id for a multi-speaker voice, from a name in the voice's speaker_id_map or an integer."""
    if speaker is None:
        return 0
    if str(speaker).isdigit():
        return int(speaker)
    ids = json.loads(Path(voice + ".json").read_text()).get("speaker_id_map", {})
    if speaker not in ids:
        raise SystemExit(f"speaker {speaker!r} not in {sorted(ids)}")
    return ids[speaker]


def plan(args):
    out = Path(args.out)
    cues_dir = out / "cues"
    cues_dir.mkdir(parents=True, exist_ok=True)
    speaker = resolve_speaker(args.voice, args.speaker)
    durations = []
    for k, (scene, _, text) in enumerate(CUES):
        wav = cues_dir / f"cue{k:02d}_{scene}.wav"
        subprocess.run([args.piper, "-m", args.voice, "-f", str(wav), "-s", str(speaker),
                        "--length-scale", str(args.length_scale)],
                       input=text.encode(), check=True, capture_output=True)
        durations.append(len(trim(read_wav(wav))) / RATE)

    stretches, placements = {}, []
    for scene, duration in SCENES:
        ks = [k for k, c in enumerate(CUES) if c[0] == scene]
        s = 1.0
        while True:   # smallest stretch (steps of 0.02) for which this scene's cues fit
            end, starts = 0.0, []
            for k in ks:
                start = max(s * CUES[k][1], end + GAP if starts else s * CUES[k][1])
                starts.append(start)
                end = start + durations[k]
            if end + TAIL <= s * duration or s > 3:
                break
            s = round(s + 0.02, 2)
        stretches[scene] = s
        placements += [(k, st) for k, st in zip(ks, starts)]

    offsets, t = {}, 0.0
    for scene, duration in SCENES:
        offsets[scene] = t
        t += stretches[scene] * duration
    cues = [{"wav": str(cues_dir / f"cue{k:02d}_{CUES[k][0]}.wav"), "scene": CUES[k][0], "text": CUES[k][2],
             "start": offsets[CUES[k][0]] + st, "duration": durations[k]} for k, st in placements]
    plan = {"voice": args.voice, "speaker": args.speaker, "speaker_id": speaker, "length_scale": args.length_scale, "stretch": stretches,
            "offsets": offsets, "total": t, "cues": cues}
    (out / "plan.json").write_text(json.dumps(plan, indent=1))
    for c in cues:
        print(f"{c['start']:6.2f}–{c['start'] + c['duration']:6.2f}  {c['scene']:8s} {c['text']}")
    print(f"total {t:.1f} s")
    stretch = ":".join(f"{k}={v}" for k, v in stretches.items())
    (out / "stretch.txt").write_text(stretch + "\n")
    print("STRETCH=" + stretch)


def music(boundaries, total, seed=1):
    """Ambient pad: soft detuned partials, one chord per scene, slow crossfades, a little air."""
    rng = np.random.default_rng(seed)
    n = int(total * RATE)
    t = np.arange(n) / RATE
    # chords as MIDI notes (D major colour): title, pond, turntable, spin, coast, equator, globe, closing
    chords = [[50, 57, 62, 66, 69, 76], [47, 54, 59, 62, 66, 73], [45, 52, 57, 62, 64, 69], [43, 50, 55, 59, 62, 69],
              [40, 47, 52, 55, 59, 66], [43, 50, 55, 59, 64, 71], [45, 52, 57, 61, 64, 71],
              [50, 57, 62, 66, 69, 74]]
    hz = lambda m: 440.0 * 2 ** ((m - 69) / 12)
    left, right = np.zeros(n), np.zeros(n)
    fade = 1.6
    for i, chord in enumerate(chords):
        t0, t1 = boundaries[i], boundaries[i + 1]
        env = np.clip((t - (t0 - fade / 2)) / fade, 0, 1) * np.clip(((t1 + fade / 2) - t) / fade, 0, 1)
        env = env ** 1.5
        live = env > 0
        for j, m in enumerate(chord):
            f = hz(m)
            amp = (0.9 if j == 0 else 0.5) / (1 + 0.15 * j)
            for detune, pan in ((-0.004, 0.25), (0.0, 0.5), (0.004, 0.75)):
                phase = rng.uniform(0, 2 * np.pi)
                trem = 1 + 0.08 * np.sin(2 * np.pi * rng.uniform(0.05, 0.15) * t[live] + phase)
                tone = np.sin(2 * np.pi * f * (1 + detune) * t[live] + phase)
                tone += 0.25 * np.sin(2 * np.pi * 2 * f * (1 + detune) * t[live] + 2 * phase)   # soft 2nd harmonic
                v = amp * env[live] * trem * tone
                left[live] += (1 - pan) * v
                right[live] += pan * v
    # "air": low-passed noise with a slow swell, like distant surf
    noise = rng.standard_normal((2, n))
    for ch in noise:
        y = 0.0
        a = np.exp(-2 * np.pi * 900 / RATE)
        out = np.empty(n)
        for k in range(0, n, 4096):      # one-pole low-pass, blockwise
            seg = ch[k:k + 4096]
            for i in range(len(seg)):
                y = a * y + (1 - a) * seg[i]
                out[k + i] = y
        ch[:] = out
    swell = 0.5 + 0.5 * np.sin(2 * np.pi * t / 9.0 - np.pi / 2)
    left += 0.6 * swell * noise[0]
    right += 0.6 * swell * noise[1]
    stereo = np.stack([left, right], axis=1)
    stereo /= np.max(np.abs(stereo))
    ramp_in = np.clip(t / 2.0, 0, 1)[:, None]
    ramp_out = np.clip((total - t) / 3.0, 0, 1)[:, None]
    return 0.5 * stereo * ramp_in * ramp_out


def mix(args):
    out = Path(args.out)
    p = json.loads((out / "plan.json").read_text())
    total = p["total"]
    n = int(total * RATE)
    voice = np.zeros(n)
    for c in p["cues"]:
        x = trim(read_wav(c["wav"]))
        i = int(c["start"] * RATE)
        voice[i:i + len(x)] += x[:max(0, n - i)]
    voice *= 0.9 / max(1e-9, np.max(np.abs(voice)))

    # duck the music under the voice: smoothed envelope of where the voice is active
    active = np.convolve(np.abs(voice) > 0.01, np.ones(int(0.3 * RATE)), mode="same") > 0
    duck = np.where(active, args.duck, 1.0)
    k = int(0.25 * RATE)
    duck = np.convolve(duck, np.ones(k) / k, mode="same")

    boundaries = [p["offsets"][s] for s, _ in SCENES] + [total]
    bed = music(boundaries, total) * 10 ** (args.music_db / 20) * duck[:, None]
    stereo = bed + voice[:, None]
    stereo *= 0.95 / np.max(np.abs(stereo))
    write_wav(out / "explainer_audio.wav", stereo)

    video = Path(args.video)
    final = out / (video.stem + "_audio.mp4")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(video), "-i", str(out / "explainer_audio.wav"),
                    "-map", "0:v", "-map", "1:a", "-c:v", "copy", "-c:a", "aac", "-b:a", "192k",
                    "-shortest", "-movflags", "+faststart", str(final)], check=True)
    print(f"wrote {final}")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="step", required=True)
    a = sub.add_parser("plan")
    a.add_argument("--voice", required=True)
    a.add_argument("--out", required=True)
    a.add_argument("--piper", default="/g/data/v45/nc3020/venvs/piper/bin/piper")
    a.add_argument("--length_scale", type=float, default=1.0, help="> 1 speaks more slowly")
    a.add_argument("--speaker", default=None, help="speaker name or id for multi-speaker voices")
    b = sub.add_parser("mix")
    b.add_argument("--out", required=True)
    b.add_argument("--video", required=True)
    b.add_argument("--music_db", type=float, default=-14.0, help="music level relative to full scale")
    b.add_argument("--duck", type=float, default=0.35, help="music gain while the narrator speaks")
    args = ap.parse_args()
    plan(args) if args.step == "plan" else mix(args)
