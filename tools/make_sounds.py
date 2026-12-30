"""Makes every alarm sound and dance track from scratch, plus the Swift list of them.

    python tools/make_sounds.py

Never plays anything. Needs numpy and ffmpeg. Output: App/Resources/Sounds/*.caf (IMA4, mono, under 30 s,
the limit iOS sets for alert sounds) and Core/Sources/RoosterCore/Sounds.swift.
"""
import pathlib, subprocess, sys, zlib
import numpy as np

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "App" / "Resources" / "Sounds"
SR = 22050
LEN = 24.0


def freq(note):
    """Midi number to pitch."""
    return 440.0 * 2 ** ((np.asarray(note, float) - 69) / 12)


def t(sec):
    return np.arange(int(sec * SR)) / SR


def env(n, a=0.005, r=0.05):
    e = np.ones(n)
    k, m = min(n, max(1, int(a * SR))), min(n, max(1, int(r * SR)))
    e[:k] = np.linspace(0, 1, k)
    e[-m:] *= np.linspace(1, 0, m)
    return e


def tone(f, sec, kind="sine", a=0.005, r=0.05, decay=0.0, vib=0.0):
    x = t(sec)
    ph = 2 * np.pi * (f * x + (vib * f / 5 / (2 * np.pi)) * np.sin(2 * np.pi * 5 * x))
    if kind == "sine":
        y = np.sin(ph)
    elif kind == "square":
        y = sum(np.sin(k * ph) / k for k in range(1, 16, 2) if k * f < SR / 2.2) * 1.1
    elif kind == "saw":
        y = sum(np.sin(k * ph) / k for k in range(1, 16) if k * f < SR / 2.2) * 0.65
    elif kind == "bell":
        y = sum(w * np.sin(ph * m) * np.exp(-x * d) for m, w, d in
                [(1, 1, 3), (2.0, .6, 4), (2.76, .45, 6), (5.4, .25, 9), (8.9, .12, 14)] if m * f < SR / 2.2)
    elif kind == "pluck":
        y = sum(np.sin(k * ph) / k * np.exp(-x * (3 + 2.5 * k)) for k in range(1, 9) if k * f < SR / 2.2)
    elif kind == "marimba":
        y = np.sin(ph) * np.exp(-x * 7) + .35 * np.sin(3.9 * ph) * np.exp(-x * 18)
    elif kind == "pad":
        y = sum(np.sin(ph * (1 + d)) for d in (-.004, 0, .005)) / 3 + .3 * np.sin(2 * ph)
    else:
        raise ValueError(kind)
    if decay:
        y = y * np.exp(-x * decay)
    return y * env(len(y), a, r)


def sweep(f0, f1, sec, kind="sine"):
    f = np.linspace(f0, f1, int(sec * SR))
    ph = 2 * np.pi * np.cumsum(f) / SR
    y = np.sin(ph)
    if kind == "square":
        y = np.tanh(4 * y)
    return y * env(len(y))


def noise(sec, rng, decay=0.0, smooth=1):
    y = rng.uniform(-1, 1, int(sec * SR))
    if smooth > 1:
        y = np.convolve(y, np.ones(smooth) / smooth, "same") * smooth ** .5
    return y * np.exp(-t(sec)[: len(y)] * decay) * env(len(y))


class Track:
    def __init__(self, sec=LEN):
        self.y = np.zeros(int(sec * SR))

    def put(self, at, y, g=1.0):
        i = int(at * SR)
        if i >= len(self.y):
            return
        y = y[: len(self.y) - i]
        self.y[i:i + len(y)] += g * y


def loop(step, fn, sec=LEN):
    """Calls fn(track, start, n) for each step."""
    tr = Track(sec)
    n = 0
    while n * step < sec - 0.02:
        fn(tr, n * step, n)
        n += 1
    return tr.y


# ---- families -------------------------------------------------------------
def beeps(f, on, off, count, rest, kind="square"):
    group = count * (on + off) + rest

    def one(tr, s, n):
        for i in range(count):
            tr.put(s + i * (on + off), tone(f if np.isscalar(f) else f[i % len(f)], on, kind))
    return lambda rng: loop(group, one)


def siren(f0, f1, up, down, kind="square"):
    def one(tr, s, n):
        tr.put(s, sweep(f0, f1, up, kind))
        tr.put(s + up, sweep(f1, f0, down, kind))
    return lambda rng: loop(up + down, one)


def melody(notes, beat, kind, octave=0, bass=None, ring=1.0, rest=1):
    """notes: list of midi numbers or None. One beat each."""
    size = (len(notes) + rest) * beat

    def one(tr, s, n):
        for i, m in enumerate(notes):
            if m is not None:
                tr.put(s + i * beat, tone(freq(m + 12 * octave), beat * ring + .25, kind, r=.12), .8)
        if bass:
            for i, m in enumerate(bass):
                tr.put(s + i * size / len(bass), tone(freq(m), size / len(bass), "pad", a=.05, r=.2), .35)
    return lambda rng: loop(size, one)


def ringer(f1, f2, rate, on, off):
    def one(tr, s, n):
        x = t(on)
        gate = (np.sin(2 * np.pi * rate * x) > -.2).astype(float)
        gate = np.convolve(gate, np.ones(60) / 60, "same")
        tr.put(s, (tone(f1, on, "bell", decay=0) * 0 + np.sin(2 * np.pi * f1 * x) + .8 * np.sin(2 * np.pi * f2 * x)
                   + .3 * np.sin(2 * np.pi * f1 * 2.76 * x)) * gate * env(len(x)))
    return lambda rng: loop(on + off, one)


def drums(pattern, step, lead=None):
    """pattern: strings of k (kick), s (snare), h (hat), x (both), . (rest)"""
    def make(rng):
        def one(tr, s, n):
            c = pattern[n % len(pattern)]
            if c in "kx":
                tr.put(s, sweep(150, 45, .16) * np.exp(-t(.16) * 12), 1.6)
            if c in "sx":
                tr.put(s, noise(.14, rng, 22) + .5 * tone(190, .14, decay=20), .9)
            if c == "h":
                tr.put(s, noise(.05, rng, 60), .4)
            if lead and lead[n % len(lead)] is not None:
                tr.put(s, tone(freq(lead[n % len(lead)]), step * .9, "saw"), .6)
        return loop(step, one)
    return make


def rooster(rng):
    def one(tr, s, n):
        at = s
        for f0, f1, d in [(620, 760, .16), (760, 700, .12), (820, 980, .22), (980, 560, .75)]:
            f = np.linspace(f0, f1, int(d * SR)) * (1 + .025 * np.sin(2 * np.pi * 26 * t(d)[: int(d * SR)]))
            ph = 2 * np.pi * np.cumsum(f) / SR
            tr.put(at, sum(np.sin(k * ph) / k for k in range(1, 10)) * env(len(f), .02, .08))
            at += d + .03
    return loop(2.6, one)


def birds(rng):
    def one(tr, s, n):
        base = rng.uniform(2300, 4200)
        for i in range(rng.integers(2, 7)):
            tr.put(s + i * .11, sweep(base * rng.uniform(.9, 1.3), base, .08), .8)
    return loop(.75, one)


def waves(rng):
    y = noise(LEN, rng, smooth=12)
    x = t(LEN)[: len(y)]
    y *= .25 + .75 * np.sin(np.pi * x / 6) ** 2
    tr = Track()
    tr.y += y
    for i, m in enumerate([60, 64, 67, 72] * 2):
        tr.put(i * 3, tone(freq(m), 3.2, "pad", a=.6, r=1), .5)
    return tr.y


def typing(rng):
    def one(tr, s, n):
        tr.put(s + rng.uniform(0, .03), noise(.03, rng, 120), 1)
        if n % 16 == 15:
            tr.put(s, tone(2200, .5, "bell"), .8)
    return loop(.12, one)


def rise(kind, notes, beat):
    """Gets louder and higher."""
    def make(rng):
        def one(tr, s, n):
            up = min(12, n // len(notes) * 2)
            tr.put(s, tone(freq(notes[n % len(notes)] + up), beat * 1.6, kind), .3 + .7 * min(1, s / (LEN * .7)))
        return loop(beat, one)
    return make


def geiger(rng):
    tr = Track()
    s = 0.0
    while s < LEN:
        tr.put(s, tone(1900, .02, "square"), 1)
        s += max(.03, .35 * (1 - (s % 6) / 6)) * rng.uniform(.8, 1.2)
    return tr.y


def heartbeat(rng):
    def one(tr, s, n):
        for at, g in ((0, 1.8), (.22, 1.3)):
            tr.put(s + at, sweep(110, 50, .18) * np.exp(-t(.18) * 10), g)
        tr.put(s, tone(1000, .09, "sine"), .7)
    return loop(.85, one)


C, G = "Classic", "Aggressive"
SOUNDS = [
    # id, name, group, colour, maker
    ("standard", "Standard", C, "6B7785", beeps(880, .12, .08, 4, .5)),
    ("twinbell", "Twin Bell", C, "B07A45", ringer(1180, 1480, 14, 1.8, .7)),
    ("oldphone", "Old Telephone", C, "8D6E63", ringer(440, 480, 20, 1.6, 1.0)),
    ("quartz", "Quartz", C, "546E7A", beeps(2048, .05, .07, 4, .55)),
    ("digital", "Digital", C, "455A64", beeps(1000, .25, .25, 2, .5)),
    ("cuckoo", "Cuckoo", C, "7CB342", melody([76, 72, None, 76, 72, None], .32, "sine", ring=.9)),
    ("mantel", "Mantel Clock", C, "A1887F", melody([68, 64, 66, 59, None, 59, 66, 68, 64], .5, "bell", ring=1.6)),
    ("kitchen", "Kitchen Timer", C, "FF8A65", ringer(2100, 2350, 24, 1.2, .5)),
    ("school", "School Bell", C, "FBC02D", ringer(820, 1230, 30, 2.6, .8)),
    ("doorbell", "Doorbell", C, "90A4AE", melody([76, 72, None, None], .55, "bell", ring=2)),
    ("rooster", "Rooster", C, "E4572E", rooster),

    ("klaxon", "Klaxon", G, "FF5722", siren(300, 520, .55, .15)),
    ("chaos", "Chaos", G, "E91E63", beeps([700, 1300, 500, 1700, 900, 2100], .07, .02, 12, .1)),
    ("redalert", "Red Alert", G, "F44336", siren(500, 1100, .9, .1)),
    ("barracks", "Barracks", G, "7A8B46", melody([67, 72, 76, 72, 67, 72, 76, 72, 79, 76, 72, 67], .17, "saw", ring=.8)),
    ("evacuate", "Evacuate", G, "D32F2F", beeps(520, .5, .5, 3, 1.0)),
    ("policecar", "Pull Over", G, "3F51B5", siren(650, 1500, .35, .35)),
    ("ambulance", "Two Tone", G, "1E88E5", melody([82, 77, 82, 77], .5, "square", ring=.5, rest=0)),
    ("jackhammer", "Jackhammer", G, "795548", drums("xsxsxsxsxsxs....", .055)),
    ("trucker", "Truck Horn", G, "5D4037", melody([53, None, 53, 53, None, None], .45, "saw", ring=.7)),
    ("reactor", "Reactor", G, "FFB300", siren(180, 420, 1.1, 1.1, "square")),
    ("geiger", "Geiger", G, "9E9D24", geiger),
    ("smoke", "Smoke Detector", G, "BDBDBD", beeps(3100, .5, .45, 3, 1.1)),
    ("buzzer", "Buzzer", G, "C62828", beeps(155, .7, .3, 2, .2, "saw")),
    ("shred", "Shred", G, "AD1457", drums("xhshxhsh", .12, [52, 52, 55, 52, 57, 52, 58, 57])),
    ("overtime", "Overtime", G, "EF6C00", beeps([392, 392, 392, 311], .16, .05, 4, .2, "saw")),
    ("panic", "Panic Button", G, "FF1744", siren(1400, 2400, .09, .09)),

    ("daybreak", "Daybreak", "Gentle", "F6B73C", melody([60, 64, 67, 72, 76, 72, 67, 64], .4, "pluck", bass=[48, 53], ring=2)),
    ("dew", "Dew", "Gentle", "80CBC4", melody([84, None, 79, None, 88, 86, None, 79], .35, "marimba", ring=2)),
    ("harbour", "Harbour", "Gentle", "4FC3F7", waves),
    ("birds", "Hedgerow", "Gentle", "8BC34A", birds),
    ("lullaby", "Reverse Lullaby", "Gentle", "CE93D8", melody([72, 71, 67, 64, 67, 71, 72, 76], .45, "bell", ring=1.8)),
    ("linen", "Linen", "Gentle", "D7CCC8", melody([65, 69, 72, 77, 72, 69], .6, "pad", bass=[41, 48], ring=1.6)),
    ("windchime", "Wind Chime", "Gentle", "B2DFDB", melody([91, 88, None, 86, 93, None, 84, 88, None], .28, "bell", ring=3)),
    ("slowsun", "Slow Sun", "Gentle", "FFD54F", rise("pad", [60, 64, 67, 71], .8)),
    ("porcelain", "Porcelain", "Gentle", "ECEFF1", melody([79, 83, 86, 91, 86, 83], .3, "marimba", ring=2)),

    ("goodfoot", "Good Foot", "Upbeat", "FF7043", melody([64, None, 67, 69, None, 67, 71, 69], .19, "square", bass=[40, 45], ring=.8)),
    ("poolside", "Poolside", "Upbeat", "26C6DA", melody([67, 71, 74, 71, 76, 74, 71, 74], .2, "marimba", bass=[43, 48], ring=2)),
    ("arcade", "Arcade", "Upbeat", "7E57C2", melody([72, 76, 79, 84, 79, 76, 72, 67], .1, "square", ring=.8, rest=2)),
    ("marching", "Marching Band", "Upbeat", "EF5350", drums("xhshxhshxhshxsxs", .13, [60, None, 64, None, 67, None, 64, None, 65, None, 69, None, 67, 67, 67, None])),
    ("skipping", "Skipping", "Upbeat", "FFCA28", melody([72, None, 72, 74, 76, None, 74, 72, 79], .17, "pluck", bass=[48, 43], ring=2)),
    ("bigday", "Big Day", "Upbeat", "FFA726", melody([60, 60, 67, 67, 72, 72, 76, 79], .22, "saw", bass=[36, 41], ring=.8)),
    ("bubblegum", "Bubblegum", "Upbeat", "F48FB1", melody([79, 77, 76, 77, 79, 84, 79, 76], .16, "marimba", bass=[48, 53], ring=2)),
    ("engine", "Warm Up", "Upbeat", "FF8F00", rise("saw", [48, 55, 60, 55], .2)),
    ("tambourine", "Tambourine", "Upbeat", "C0CA33", drums("khshkhshkhshkssh", .125)),

    ("orbit", "Orbit", "Sci-Fi", "00ACC1", siren(400, 1600, .5, .9, "sine")),
    ("scanner", "Scanner", "Sci-Fi", "26A69A", beeps([1800, 1200], .06, .3, 2, .3, "sine")),
    ("teleport", "Teleport", "Sci-Fi", "5C6BC0", rise("square", [60, 67, 72, 79, 84], .09)),
    ("robot", "Robot Butler", "Sci-Fi", "78909C", beeps([330, 440, 294, 523, 392], .11, .04, 5, .5)),
    ("cryopod", "Cryo Pod", "Sci-Fi", "4DD0E1", heartbeat),
    ("hyperdrive", "Hyperdrive", "Sci-Fi", "3949AB", siren(90, 1400, 2.2, .2, "square")),
    ("satellite", "Satellite", "Sci-Fi", "9FA8DA", beeps([1500, 1500, 2000], .08, .12, 3, .9, "sine")),

    ("typist", "Night Typist", "Odd Ones", "A1887F", typing),
    ("drip", "Leaky Tap", "Odd Ones", "4DB6AC", beeps([1300, 900], .04, .5, 2, .4, "sine")),
    ("carnival", "Wonky Carnival", "Odd Ones", "BA68C8", melody([72, 71, 72, 71, 70, 69, 68, 67], .15, "square", bass=[48, 47], ring=.7)),
    ("microwave", "Microwave", "Odd Ones", "9E9E9E", beeps(1980, .6, .5, 3, 1.4, "sine")),
]


# ---- dance tracks ----------------------------------------------------------
def dance(bpm, chords, riff, wave):
    def make(rng):
        beat = 60 / bpm
        bars = int(np.ceil(28 / (4 * beat)))
        tr = Track(int(28 / (4 * beat)) * 4 * beat)  # whole bars, so it repeats cleanly
        for b in range(bars * 4):
            s = b * beat
            tr.put(s, sweep(150, 45, .18) * np.exp(-t(.18) * 11), 1.7)
            if b % 2:
                tr.put(s, noise(.15, rng, 20), .8)
            tr.put(s + beat / 2, noise(.05, rng, 55), .5)
            ch = chords[b // 4 % len(chords)]
            for q in (0, .5):
                tr.put(s + q * beat + beat * .25, tone(freq(ch[0] - 12), beat * .3, "saw"), .7)
            for m in ch:
                tr.put(s + beat / 2, tone(freq(m), beat * .4, wave), .28)
            for q in range(2):
                m = riff[(b * 2 + q) % len(riff)]
                if m is not None:
                    tr.put(s + q * beat / 2, tone(freq(m), beat * .45, "square"), .3)
        return tr.y
    return make


DANCES = [
    ("floorfiller", "Floor Filler", dance(124, [(57, 60, 64), (53, 57, 60), (48, 52, 55), (55, 59, 62)],
                                          [76, None, 76, 74, None, 72, 74, None, 72, None, 69, 72, None, 74, 71, None], "saw")),
    ("kitchendisco", "Kitchen Disco", dance(116, [(60, 64, 67), (57, 60, 64), (62, 65, 69), (55, 59, 62)],
                                            [79, 76, None, 79, 81, None, 79, 76, 74, None, 77, 74, 71, None, 74, None], "pluck")),
    ("robotshuffle", "Robot Shuffle", dance(132, [(52, 55, 59), (52, 55, 59), (48, 52, 55), (50, 54, 57)],
                                            [64, 64, None, 67, None, 64, 71, None, 69, None, 67, None, 66, 62, None, 62], "square")),
    ("sunnyside", "Sunny Side", dance(108, [(65, 69, 72), (60, 64, 67), (62, 65, 69), (58, 62, 65)],
                                      [77, None, 81, None, 84, 81, None, 77, 76, None, 79, None, 82, 79, None, 74], "marimba")),
]


def save(name, y):
    y = y - y.mean()
    # Squash a little so every sound is about equally loud, then leave headroom.
    y = np.tanh(1.6 * y / (np.percentile(np.abs(y), 99) + 1e-9))
    y = y / np.abs(y).max() * .92
    pcm = (y * 32767).astype("<i2").tobytes()
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "s16le", "-ar", str(SR), "-ac", "1", "-i", "-",
                    "-c:a", "adpcm_ima_qt", str(OUT / f"{name}.caf")], input=pcm, check=True)
    return len(y) / SR


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for old in OUT.glob("*.caf"):
        old.unlink()
    for i, (sid, *_rest, make) in enumerate(SOUNDS + [(d[0], d[2]) for d in DANCES]):
        sec = save(sid, make(np.random.default_rng(zlib.crc32(sid.encode()))))
        assert 5 < sec < 29.9, (sid, sec)
    ids = [s[0] for s in SOUNDS] + [d[0] for d in DANCES]
    assert len(ids) == len(set(ids)) and len({s[1] for s in SOUNDS}) == len(SOUNDS)
    lines = ["// Made by tools/make_sounds.py. Change it there.", "",
             "struct AlarmSound: Identifiable, Equatable {", "    let id: String, name: String, group: String, color: UInt32",
             "    var file: String { id + \".caf\" }", "",
             "    static func named(_ id: String) -> AlarmSound { all.first { $0.id == id } ?? all[0] }",
             "    static let groups = [" + ", ".join(f'"{g}"' for g in dict.fromkeys(s[2] for s in SOUNDS)) + "]", "",
             "    static let all: [AlarmSound] = ["]
    lines += [f'        AlarmSound(id: "{a}", name: "{b}", group: "{c}", color: 0x{d}),' for a, b, c, d, _ in SOUNDS]
    lines += ["    ]", "}", "", "struct DanceTrack: Identifiable, Equatable {", "    let id: String, name: String",
              "    var file: String { id + \".caf\" }", "    static let all: [DanceTrack] = ["]
    lines += [f'        DanceTrack(id: "{a}", name: "{b}"),' for a, b, _ in DANCES]
    lines += ["    ]", "}", ""]
    (ROOT / "Core/Sources/RoosterCore/Sounds.swift").write_text("\n".join(lines), encoding="utf-8", newline="\n")
    size = sum(f.stat().st_size for f in OUT.glob("*.caf"))
    print(len(SOUNDS), "sounds,", len(DANCES), "dance tracks,", round(size / 1e6, 1), "MB")


if __name__ == "__main__":
    sys.exit(main())
