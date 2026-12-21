"""Makes the party game sound effects in Dare/Content/sounds.

Everything is synthesized here, so there is no outside audio to license.
Run from the repo folder: python store/make_party_sounds.py
"""
import math
import random
import struct
import wave

RATE = 44100
OUT = "Dare/Content/sounds/"
random.seed(7)


def save(name, samples):
    peak = max(1e-9, max(abs(s) for s in samples))
    scale = 0.85 / peak
    with wave.open(OUT + name + ".wav", "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s * scale)) * 32767)) for s in samples))
    print(name, round(len(samples) / RATE, 2), "s")


def env(t, attack, decay):
    if t < attack:
        return t / attack
    return math.exp(-(t - attack) / decay)


def tone(freq, length, attack=0.005, decay=0.2, harmonics=(1, 0.3, 0.1)):
    out = []
    for i in range(int(length * RATE)):
        t = i / RATE
        v = sum(a * math.sin(2 * math.pi * freq * (k + 1) * t) for k, a in enumerate(harmonics))
        out.append(v * env(t, attack, decay))
    return out


def mix(*tracks, offsets=None):
    offsets = offsets or [0] * len(tracks)
    length = max(int(o * RATE) + len(t) for t, o in zip(tracks, offsets))
    out = [0.0] * length
    for track, offset in zip(tracks, offsets):
        start = int(offset * RATE)
        for i, v in enumerate(track):
            out[start + i] += v
    return out


def noise_burst(length, decay, low=0.0):
    out = []
    last = 0.0
    for i in range(int(length * RATE)):
        t = i / RATE
        n = random.uniform(-1, 1)
        last = last * low + n * (1 - low)
        out.append(last * env(t, 0.002, decay))
    return out


# A card turning over: a quick filtered swish that rises.
def flip():
    out = []
    last = 0.0
    length = 0.22
    for i in range(int(length * RATE)):
        t = i / RATE
        smooth = 0.85 - 0.6 * (t / length)
        last = last * smooth + random.uniform(-1, 1) * (1 - smooth)
        out.append(last * math.sin(math.pi * t / length) ** 1.5)
    click = tone(1800, 0.03, decay=0.01)
    return mix(out, click, offsets=[0, 0.18])


# Passing the phone: a longer, softer swoosh.
def whoosh():
    out = []
    last = 0.0
    length = 0.45
    for i in range(int(length * RATE)):
        t = i / RATE
        smooth = 0.93 - 0.25 * math.sin(math.pi * t / length)
        last = last * smooth + random.uniform(-1, 1) * (1 - smooth)
        out.append(last * math.sin(math.pi * t / length) ** 2)
    return out


# A snare roll that builds, about as long as the suspense card.
def drumroll():
    hits = []
    offsets = []
    t = 0.0
    length = 1.8
    while t < length:
        gap = 0.075 - 0.035 * (t / length)
        loud = 0.35 + 0.65 * (t / length)
        hit = [v * loud for v in noise_burst(0.06, 0.018, low=0.35)]
        hits.append(hit)
        offsets.append(t)
        t += gap
    return mix(*hits, offsets=offsets)


# The result lands: a bright major chord with a cymbal splash.
def reveal():
    notes = [523.25, 659.25, 783.99, 1046.5]
    chord = mix(*[tone(f, 1.0, decay=0.35, harmonics=(1, 0.4, 0.15, 0.05)) for f in notes])
    splash = noise_burst(0.8, 0.25, low=0.1)
    return mix(chord, [v * 0.35 for v in splash])


# The winner: a short rising fanfare.
def fanfare():
    melody = [(392.0, 0.0), (523.25, 0.12), (659.25, 0.24), (783.99, 0.36), (1046.5, 0.5)]
    parts = [tone(f, 0.9 if i == len(melody) - 1 else 0.3, decay=0.4 if i == len(melody) - 1 else 0.12,
                  harmonics=(1, 0.5, 0.3, 0.15)) for i, (f, _) in enumerate(melody)]
    offsets = [o for _, o in melody]
    final = mix(*[tone(f, 1.0, decay=0.45, harmonics=(1, 0.4, 0.2)) for f in (523.25, 659.25, 783.99)])
    return mix(*(parts + [final]), offsets=offsets + [0.5])


# Locking in a vote or an answer: a round little pop.
def pop():
    out = []
    length = 0.12
    for i in range(int(length * RATE)):
        t = i / RATE
        freq = 900 - 500 * (t / length)
        out.append(math.sin(2 * math.pi * freq * t) * env(t, 0.003, 0.03))
    return out


# The air horn: a stack of buzzy tones, two short blasts and a long one.
def airhorn():
    def blast(length):
        out = []
        for i in range(int(length * RATE)):
            t = i / RATE
            bend = 1 - 0.06 * math.exp(-t / 0.03)
            v = 0.0
            for freq in (466.2, 587.3, 698.5):
                phase = (freq * bend * t) % 1.0
                v += 2 * phase - 1
            edge = min(1.0, t / 0.01, (length - t) / 0.03)
            out.append(math.tanh(v * 0.9) * max(0.0, edge))
        return out
    return mix(blast(0.16), blast(0.16), blast(0.7), offsets=[0, 0.22, 0.44])


# A room clapping: hundreds of little claps that swell and thin out.
def applause():
    claps = []
    offsets = []
    length = 2.2
    for _ in range(260):
        t = random.random() ** 1.2 * length
        loud = min(1.0, t / 0.2) * (1 - t / length) ** 0.7 * random.uniform(0.4, 1)
        claps.append([v * loud for v in noise_burst(0.05, 0.012, low=random.uniform(0.1, 0.5))])
        offsets.append(t)
    return mix(*claps, offsets=offsets)


# Somebody lost: four falling notes on a sad horn, the last one wobbling away.
def womp():
    parts = []
    offsets = []
    at = 0.0
    for index, freq in enumerate((311.1, 293.7, 277.2, 261.6)):
        last = index == 3
        length = 1.0 if last else 0.28
        out = []
        phase = 0.0
        for i in range(int(length * RATE)):
            t = i / RATE
            wobble = 1 + (0.025 * math.sin(2 * math.pi * 6 * t) if last else 0)
            phase += freq * wobble * (1 - (0.06 * t if last else 0)) / RATE
            v = sum(a * math.sin(2 * math.pi * phase * (k + 1)) for k, a in enumerate((1, 0.7, 0.5, 0.3, 0.15)))
            out.append(v * min(1.0, t / 0.02, (length - t) / 0.05))
        parts.append(out)
        offsets.append(at)
        at += length + 0.03
    return mix(*parts, offsets=offsets)


# The bad joke: two drum taps and a cymbal.
def rimshot():
    def drum(freq):
        return mix(tone(freq, 0.14, attack=0.002, decay=0.05, harmonics=(1, 0.4)),
                   [v * 0.7 for v in noise_burst(0.1, 0.03, low=0.4)])
    crash = [v * 0.8 for v in noise_burst(0.9, 0.28, low=0.02)]
    return mix(drum(210), drum(160), crash, offsets=[0, 0.16, 0.42])


# Nobody laughed: three chirps from a cricket.
def crickets():
    parts = []
    offsets = []
    for chirp in range(3):
        for pulse in range(4):
            out = []
            length = 0.035
            for i in range(int(length * RATE)):
                t = i / RATE
                out.append(math.sin(2 * math.pi * 4300 * t) * math.sin(math.pi * t / length))
            parts.append(out)
            offsets.append(chirp * 0.55 + pulse * 0.05)
    return mix(*parts, offsets=offsets)


for name, make in [("flip", flip), ("whoosh", whoosh), ("drumroll", drumroll),
                   ("reveal", reveal), ("fanfare", fanfare), ("pop", pop),
                   ("airhorn", airhorn), ("applause", applause), ("womp", womp),
                   ("rimshot", rimshot), ("crickets", crickets)]:
    save(name, make())
