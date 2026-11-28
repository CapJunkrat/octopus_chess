"""Generates assets/audio/ocean_lullaby.wav, the looping background track.

A calm underwater lullaby: C major, 84 BPM, 16 bars (~46 s), loops seamlessly.
Layers: soft pad chords, a round bass, a marimba-like pentatonic melody, slow wave swells
of filtered noise and a few bubble chirps. Pure Python (no numpy), deterministic.

    python3 tools/make_music.py
"""
import array
import math
import os
import random
import wave

SR = 22050
BPM = 84
BEAT = 60.0 / BPM
BAR = 4 * BEAT
BARS = 16
LENGTH = int(BARS * BAR * SR)
TAIL = int(3 * SR)  # rendered past the loop point, then wrapped to the start
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio", "ocean_lullaby.wav")

rng = random.Random(20261128)
buf = array.array("d", [0.0]) * (LENGTH + TAIL)

# chord per bar (MIDI notes of the triad, root first)
CHORDS = {
    "C": [48, 52, 55], "Am": [45, 48, 52], "F": [41, 45, 48], "G": [43, 47, 50], "Em": [40, 43, 47],
}
PROGRESSION = ["C", "Am", "F", "G", "C", "Em", "F", "G", "Am", "Em", "F", "C", "F", "G", "C", "C"]
PENTA = [60, 62, 64, 67, 69, 72, 74, 76, 79]  # C D E G A, two octaves


def hz(midi):
    return 440.0 * 2 ** ((midi - 69) / 12.0)


def add(start_s, length_s, fn):
    """Adds fn(t) for t in [0, length) seconds starting at start_s."""
    i0 = int(start_s * SR)
    n = int(length_s * SR)
    for k in range(n):
        i = i0 + k
        if i >= len(buf):
            break
        buf[i] += fn(k / SR)


def pad(start, length, midi, amp=0.032):
    f1, f2 = hz(midi), hz(midi) * 1.004
    att, rel = 0.9, 1.0
    total = length + rel

    def fn(t):
        env = min(1.0, t / att) * (1.0 if t < length else max(0.0, 1 - (t - length) / rel))
        return amp * env * (math.sin(2 * math.pi * f1 * t) + 0.8 * math.sin(2 * math.pi * f2 * t))
    add(start, total, fn)


def bass(start, midi, amp=0.15):
    f = hz(midi)

    def fn(t):
        env = min(1.0, t / 0.012) * math.exp(-t / 0.55)
        return amp * env * (math.sin(2 * math.pi * f * t) + 0.25 * math.sin(4 * math.pi * f * t))
    add(start, 1.6, fn)


def marimba(start, midi, amp=0.10):
    f = hz(midi)

    def fn(t):
        env = min(1.0, t / 0.004) * math.exp(-t * 4.2)
        bright = math.exp(-t * 22)
        return amp * env * (math.sin(2 * math.pi * f * t)
                            + 0.28 * bright * math.sin(2 * math.pi * 4 * f * t)
                            + 0.06 * bright * math.sin(2 * math.pi * 9.8 * f * t))
    add(start, 1.3, fn)


def bubble(start, amp=0.03):
    def fn(t):
        f = 520 + 1300 * (t / 0.07)
        return amp * math.sin(2 * math.pi * f * t) * math.sin(math.pi * t / 0.07)
    add(start, 0.07, fn)


def voicing(chord):
    """Pad voicing: triad moved into roughly E3..G4 so chords stay smooth."""
    return [n + 12 if n < 52 else n for n in chord]


# ---- pad + bass
for b, name in enumerate(PROGRESSION):
    chord = CHORDS[name]
    t = b * BAR
    for n in voicing(chord):
        pad(t, BAR, n)
    root = chord[0]
    while root > 47:
        root -= 12
    while root < 36:
        root += 12
    bass(t, root)
    bass(t + 2 * BEAT, root + 7 if b % 2 else root)

# ---- melody: phrases A A' B A'' (4 bars each), eighth-note grid, chord tones on strong beats
RHYTHMS = [
    [0, 2, 3, 4, 6],
    [0, 3, 4, 6, 7],
    [0, 2, 4, 5, 6],
    [0, 4, 6],
    [0, 1, 2, 4],
]


def chord_tones(name):
    pcs = {n % 12 for n in CHORDS[name]}
    return [m for m in PENTA if m % 12 in pcs] or PENTA


def phrase(start_bar, seed, last=None, end_on_c=False):
    r = random.Random(seed)
    note = last if last is not None else 67
    for b in range(4):
        name = PROGRESSION[start_bar + b]
        rhythm = r.choice(RHYTHMS) if b < 3 else [0, 2, 4]
        for slot in rhythm:
            strong = slot in (0, 4)
            if strong:
                options = chord_tones(name)
            else:
                idx = PENTA.index(min(PENTA, key=lambda m: abs(m - note)))
                options = [PENTA[j] for j in (idx - 1, idx + 1) if 0 <= j < len(PENTA)]
            note = min(options, key=lambda m: abs(m - note) + r.random() * 4)
            if end_on_c and b == 3 and slot == 4:
                note = 72
            accent = 1.0 if strong else 0.75
            marimba((start_bar + b) * BAR + slot * BEAT / 2, note, 0.10 * accent)
    return note


n = phrase(0, 11)
n = phrase(4, 11, n)        # A' (same rhythm seed, continues from where A ended)
n = phrase(8, 23, n)        # B
phrase(12, 11, n, end_on_c=True)

# ---- slow wave swells: low-passed noise, two swells per 4 bars
lp = 0.0
noise_rng = random.Random(7)
for i in range(LENGTH + TAIL):
    lp += 0.04 * (noise_rng.uniform(-1, 1) - lp)
    swell = 0.5 - 0.5 * math.cos(2 * math.pi * (i / SR) / (2 * BAR))
    buf[i] += 0.11 * lp * swell

# ---- a few bubble chirps on off-beats
for _ in range(9):
    t = (rng.randrange(BARS * 8) + 0.5) * BEAT / 2
    bubble(t)
    bubble(t + 0.09, 0.02)

# ---- wrap the tail so the loop is seamless, soften highs, normalise
for i in range(TAIL):
    buf[i] += buf[LENGTH + i]
out = buf[:LENGTH]
y = 0.0
for i in range(LENGTH):
    y += 0.55 * (out[i] - y)
    out[i] = y
peak = max(abs(v) for v in out) or 1.0
scale = 0.72 / peak

os.makedirs(os.path.dirname(OUT), exist_ok=True)
with wave.open(OUT, "wb") as w:
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes(array.array("h", (int(v * scale * 32767) for v in out)).tobytes())
print(f"wrote {OUT}: {LENGTH / SR:.1f} s, {BARS} bars at {BPM} BPM")
