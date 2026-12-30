"""Synthesises the weapon sounds in player/audio.

Run from the repository root with numpy and scipy installed, then let Godot re-import:
    python tools/gun_audio.py [cue ...]

Every report is built from the same physical layers: a pressure wave, a multi-band gas
burst whose highs die before its lows, a pitch-dropping body, mechanical clatter and an
outdoor tail. The per-weapon numbers below are what give each gun its own voice.
"""
from pathlib import Path
import sys
import zlib
import numpy as np
from scipy.signal import butter, sosfilt, lfilter
from scipy.io import wavfile

RATE = 44100
OUT = Path("player/audio")
BANDS = [(45, 130), (130, 350), (350, 900), (900, 2300), (2300, 5600), (5600, 13000)]


def band(x, lo, hi):
    return sosfilt(butter(2, [lo, hi], btype="bandpass", fs=RATE, output="sos"), x)


def low(x, hz):
    return sosfilt(butter(2, hz, btype="lowpass", fs=RATE, output="sos"), x)


def high(x, hz):
    return sosfilt(butter(2, hz, btype="highpass", fs=RATE, output="sos"), x)


class Take:
    """One recording: helpers add layers into a shared buffer."""

    def __init__(self, cue, variation, seconds):
        self.rng = np.random.default_rng(zlib.crc32(cue.encode()) + variation * 7919)
        self.t = np.arange(round(seconds * RATE)) / RATE
        self.x = np.zeros_like(self.t)
        # Small per-take detune keeps repeated shots from sounding like a machine loop.
        self.tune = 1 + self.rng.uniform(-.035, .035)

    def env(self, at, attack, decay):
        u = np.maximum(self.t - at, 0)
        return (1 - np.exp(-u / attack)) * np.exp(-u / decay)

    def noise(self, lo, hi):
        n = band(self.rng.normal(size=self.t.size), lo, hi)
        return n / np.std(n)

    def rush(self, lo, hi, at, attack, decay, gain):
        self.x += gain * self.noise(lo, hi) * self.env(at, attack, decay)

    def pressure(self, at, size, gain):
        """Friedlander wave: an instant overpressure then a longer suction phase."""
        u = np.maximum(self.t - at, 0) / size
        self.x += gain * (1 - u) * np.exp(-u) * (1 - np.exp(-u / .05))

    def gas(self, gains, decays, at=.0006):
        for (lo, hi), gain, decay in zip(BANDS, gains, decays):
            if gain:
                self.rush(lo, hi, at, .0004, decay, gain)

    def body(self, top, bottom, fall, decay, gain, at=.0006, drive=1.6):
        """The thump in the chest: a driven sine falling in pitch."""
        u = np.maximum(self.t - at, 0)
        phase = 2 * np.pi * self.tune * (bottom * u + (top - bottom) * fall * (1 - np.exp(-u / fall)))
        self.x += gain * np.tanh(drive * np.sin(phase)) * self.env(at, .0012, decay)

    def metal(self, at, pitch, gain, decay=.012, ratios=None):
        """Steel on steel: a snap of contact noise ringing a dense cluster of short resonances.

        Real gun parts are thick and damped, so the modes die in a few milliseconds and blur
        into a "chk" rather than ringing out as separate tones.
        """
        n = int(.002 * RATE)
        start = int(at * RATE)
        if start >= self.t.size: return
        hit = np.zeros(self.t.size)
        burst = self.rng.normal(size=n) * np.exp(-np.arange(n) / (n * .18))
        hit[start:start + n] = burst[:self.t.size - start]
        hit[start] += 3.0
        ring = np.zeros(self.t.size)
        modes = pitch * np.concatenate([[1, 1.6, 2.3, 2.9], self.rng.uniform(3.2, 9.0, 12)])
        for i, hz in enumerate(modes):
            if hz > RATE * .45: continue
            # Higher modes damp faster; widths keep each one closer to a knock than a bell.
            life = min(decay * self.rng.uniform(.45, 1.0) / (1 + .12 * i), 30 / hz)
            r = np.exp(-1 / (life * RATE))
            w = 2 * np.pi * hz / RATE
            ring += lfilter([1 - r], [1, -2 * r * np.cos(w), r * r], hit) * self.rng.uniform(.5, 1)
        ring /= max(1e-9, np.max(np.abs(ring)))
        self.x += gain * (ring * .85 + .55 * high(hit, 2500) / max(1e-9, np.max(np.abs(hit))))

    def knock(self, at, hz, decay, gain):
        """A dull, damped thud: the gun's body or a polymer magazine taking a hit."""
        u = np.maximum(self.t - at, 0)
        n = low(self.rng.normal(size=self.t.size), hz * 2)
        self.x += gain * np.tanh(1.2 * n / np.std(n)) * self.env(at, .0006, decay)
        self.x += gain * .7 * np.sin(2 * np.pi * hz * .6 * u) * self.env(at, .0008, decay * .7)

    def thump(self, at, hz, decay, gain):
        """Low pressure without pitch: lowpassed noise, so weight never turns into a hollow tone."""
        n = low(low(self.rng.normal(size=self.t.size), hz), hz)
        self.x += gain * np.tanh(1.6 * n / np.std(n)) * self.env(at, .0015, decay)

    def slide(self, at, length, lo, hi, gain):
        """A dragged part: band noise that swells and stops dead."""
        u = np.clip((self.t - at) / length, 0, 1)
        self.x += gain * self.noise(lo, hi) * np.sin(np.pi * u ** .7) ** 1.5

    def echoes(self, times, gain, falloff=.68, cutoff=2600):
        dry = low(self.x, cutoff)
        for i, at in enumerate(times):
            n = int((at + self.rng.uniform(-.002, .002)) * RATE)
            if n < self.t.size:
                self.x[n:] += gain * falloff ** i * dry[:-n]

    def tail(self, gain, decay, cutoff=1500, at=.018, swirl=9):
        """Diffuse outdoor decay, darker and lumpier the longer it runs."""
        for hz, share, length in [(cutoff, .55, .45), (cutoff * .45, .9, .8), (cutoff * .16 + 45, 1.0, 1.0)]:
            n = low(self.rng.normal(size=self.t.size), hz)
            lump = low(self.rng.normal(size=self.t.size), swirl)
            lump = 1 + .45 * lump / np.std(lump)
            self.x += gain * share * n / np.std(n) * np.clip(lump, .15, 2.2) * self.env(at, .02, decay * length)

    def squash(self, drive):
        self.x = np.tanh(self.x * drive)


def finish(take, name, peak=.92, floor=32, fade=.04, drive=1.1, presence=0.0):
    x = high(take.x, floor)
    # Lift the crack back over the saturated low end, hardest during the first instant.
    x += presence * high(x, 1700) * (1 + 1.2 * np.exp(-take.t / .03))
    x = np.tanh(x * drive)
    n = int(fade * RATE)
    x[-n:] *= np.linspace(1, 0, n) ** 2
    x[:16] *= np.linspace(0, 1, 16)
    x *= peak / np.max(np.abs(x))
    wavfile.write(OUT / f"{name}.wav", RATE, np.round(x * 32767).astype("<i2"))


def loop(x, name, overlap=.12, peak=.8):
    """Cross-fades the end into the start so the file repeats without a seam."""
    n = int(overlap * RATE)
    ramp = np.linspace(0, 1, n)
    x = x.copy()
    x[:n] = x[:n] * np.sqrt(ramp) + x[-n:] * np.sqrt(1 - ramp)
    x = x[:-n]
    x *= peak / np.max(np.abs(x))
    wavfile.write(OUT / f"{name}.wav", RATE, np.round(x * 32767).astype("<i2"))


# --- Firearms ---------------------------------------------------------------

def br(i):
    """Tight, hard military crack. Short enough that a burst reads as three beats."""
    k = Take("br", i, .62)
    k.pressure(.0004, .0019, 1.5)
    k.gas([.5, .75, .62, .5, .42, .3], [.05, .038, .026, .015, .009, .005])
    k.body(235, 92, .018, .052, 1.0)
    k.squash(1.25)
    k.metal(.030, 940, .16, .010)
    k.echoes([.024, .047, .083], .2)
    k.tail(.085, .17, 1700)
    finish(k, f"br_{i + 1}", presence=1.5, drive=0.75)


def pistol(i):
    """Heavy magnum sidearm: a big single slap with a ringing slide."""
    k = Take("pistol", i, .85)
    k.pressure(.0004, .0026, 1.6)
    k.gas([.6, .9, .85, .6, .55, .42], [.07, .05, .03, .020, .012, .007])
    k.body(310, 74, .022, .085, 1.15)
    k.squash(1.3)
    k.metal(.046, 1480, .17, .020)
    k.metal(.094, 1120, .15, .016)
    k.echoes([.031, .058, .105, .17], .22)
    k.tail(.10, .25, 1500)
    finish(k, f"pistol_{i + 1}", presence=1.6, drive=0.7)


def smg(i):
    """Dry and clattery: more bolt than boom, so automatic fire stays readable."""
    k = Take("smg", i, .30)
    k.pressure(.0004, .0013, 1.25)
    k.gas([.22, .55, .7, .55, .40, .24], [.024, .022, .017, .010, .006, .004])
    k.body(330, 150, .010, .026, .85)
    k.squash(1.2)
    k.metal(.019, 2050, .20, .009)
    k.metal(.043, 1560, .17, .010)
    k.echoes([.018, .036], .16)
    k.tail(.05, .075, 2100)
    finish(k, f"smg_{i + 1}", presence=1.0, drive=0.85, fade=.03)


def shotgun(i):
    """A wall of low end, a ragged pellet burst, then the pump racking."""
    k = Take("shotgun", i, 1.35)
    k.pressure(.0004, .0052, 1.9)
    k.pressure(.006, .010, .9)
    k.gas([1.25, 1.2, .95, .75, .5, .3], [.16, .10, .062, .040, .022, .010])
    k.body(168, 47, .035, .17, 1.5, drive=2.2)
    for at in k.rng.uniform(.002, .022, 9):
        k.rush(1100, 6200, at, .0002, .004, .32)
    k.squash(1.3)
    k.echoes([.041, .078, .13, .21], .26)
    k.tail(.15, .34, 1150)
    # Pump back, shell out, pump home.
    k.slide(.335, .085, 700, 3600, .055)
    k.metal(.415, 620, .20, .022)
    k.slide(.505, .07, 900, 4200, .055)
    k.metal(.572, 480, .25, .026)
    k.metal(.590, 1350, .08, .014)
    finish(k, f"shotgun_{i + 1}", presence=1.7, drive=0.7)


def sniper(i):
    """Supersonic whip-crack over a cannon, with echoes rolling off the far walls."""
    k = Take("sniper", i, 2.1)
    k.pressure(.0003, .0011, 2.0)
    k.pressure(.0042, .0075, 1.5)
    k.gas([1.2, 1.0, .9, .95, .9, .7], [.21, .12, .055, .030, .019, .012])
    k.body(190, 48, .03, .09, .55, drive=1.4)
    k.thump(.0005, 160, .16, 1.3)
    k.rush(1200, 7000, .0004, .0003, .022, .55)
    k.squash(1.35)
    k.echoes([.21, .47], .12, .7, 1500)
    k.tail(.26, .70, 1350, at=.012, swirl=5)
    # Bolt up and back, then forward and locked.
    k.metal(.44, 1250, .075, .013)
    k.slide(.46, .075, 1100, 5200, .032)
    k.metal(.535, 830, .10, .018)
    k.slide(.615, .07, 1200, 5600, .032)
    k.metal(.69, 980, .12, .020)
    finish(k, f"sniper_{i + 1}", presence=2.2, drive=0.65)


def rocket(i):
    """Hollow tube thump, then the motor lights and tears away down range."""
    k = Take("rocket", i, 1.5)
    k.pressure(.0005, .008, 1.4)
    k.body(150, 58, .03, .15, 1.5, drive=2.0)
    k.gas([1.1, .85, .55, .35, .2, .1], [.16, .10, .05, .03, .015, .008])
    for hz, gain in [(96, .5), (191, .26), (288, .14)]:
        k.x += gain * np.sin(2 * np.pi * hz * k.tune * k.t) * k.env(.001, .004, .13)
    k.squash(1.2)
    burn = k.env(.035, .03, .42)
    k.x += burn * (.42 * k.noise(90, 420) + .34 * k.noise(420, 1900) + .20 * k.noise(1900, 7000) * np.exp(-k.t / .22))
    flutter = 1 + .35 * np.sin(2 * np.pi * 37 * k.t + 2 * np.sin(2 * np.pi * 5 * k.t))
    k.x *= np.where(k.t > .06, flutter, 1)
    k.echoes([.06, .12, .2], .2)
    k.tail(.10, .4, 1000)
    finish(k, f"rocket_{i + 1}", presence=0.9, drive=0.75)


# --- Crystal seeker ---------------------------------------------------------

def glass(k, at, base, gain, decay, modes=((1, 1), (1.47, .7), (2.09, .5), (2.83, .34), (4.2, .2))):
    u = np.maximum(k.t - at, 0)
    for ratio, level in modes:
        hz = base * ratio * k.rng.uniform(.99, 1.01)
        beat = 1 + .25 * np.sin(2 * np.pi * k.rng.uniform(9, 23) * u)
        k.x += gain * level * beat * np.sin(2 * np.pi * hz * u) * k.env(at, .0006, decay / ratio ** .45)


def crystal_launch(i):
    """A light, quick thwip: mostly air, with only a tap of weight under it."""
    k = Take("crystal_launch", i, .30)
    k.thump(.0005, 420, .018, .45)
    k.knock(.0005, 600, .016, .18)
    for j, (lo, hi) in enumerate([(6500, 11000), (5000, 8500), (3800, 6500), (2900, 5000)]):
        k.rush(lo, hi, .0015 + j * .007, .0015, .013, .40 - j * .06)
    k.rush(1200, 4000, .0005, .0008, .03, .25)
    k.rush(8000, 14000, .003, .004, .05, .07)
    k.squash(1.2)
    k.tail(.02, .07, 3200)
    finish(k, f"crystal_launch_{i + 1}", floor=150, presence=.4, drive=.9)


def crystal_stick(i):
    """Shard driven into stone: a short crunch with weight."""
    k = Take("crystal_stick", i, .28)
    k.thump(.0005, 420, .03, .9)
    for at in np.sort(k.rng.uniform(.0005, .014, 6)):
        k.rush(1800, 7500, at, .0002, .003, .28)
    k.rush(500, 2200, .0005, .0006, .02, .45)
    k.squash(1.3)
    finish(k, f"crystal_stick_{i + 1}", floor=90, fade=.03)


def crystal_break(i):
    """The shard gives out: a soft poof of pink dust, not a shatter."""
    k = Take("crystal_break", i, .55)
    k.thump(.0005, 220, .07, 1.0)
    # Slow-attack air is what makes it a poof rather than a bang.
    k.rush(250, 1800, .001, .006, .085, .75)
    k.rush(1800, 6000, .002, .010, .10, .32)
    k.rush(6000, 12000, .004, .02, .12, .10)
    for at in k.rng.uniform(.03, .2, 4):
        k.rush(6000, 11000, at, .0002, .004, .05)
    k.squash(1.4)
    k.tail(.04, .14, 1800)
    finish(k, f"crystal_break_{i + 1}", floor=45)


# --- Energy repeater --------------------------------------------------------

def crackle(k, start, stop, count, gain):
    for at in k.rng.uniform(start, stop, count):
        size = k.rng.uniform(.25, 1)
        k.rush(900, 9500, at, .0001, k.rng.uniform(.0012, .006), gain * size)


def repeater(i):
    """The arc striking: a crack and a burst of crackle, with nothing low or pitched under it."""
    k = Take("repeater", i, .45)
    k.rush(2000, 12000, .0005, .0002, .010, 1.0)
    k.rush(900, 5000, .0005, .0005, .03, .45)
    crackle(k, .002, .20, 30, .5)
    buzz = np.sign(np.sin(2 * np.pi * 100 * k.t + 1.5 * np.sin(2 * np.pi * 31 * k.t)))
    k.x += .25 * high(low(buzz, 3500), 700) * k.env(.004, .01, .12)
    k.squash(1.3)
    k.tail(.04, .10, 3000)
    finish(k, f"repeater_{i + 1}", floor=400)


def repeater_hum(_):
    k = Take("repeater_hum", 0, 2.12)
    t = k.t
    # Whole cycles over the two-second loop keep the mains-like drone continuous.
    wobble = 1.8 * np.sin(2 * np.pi * 3.5 * t) + .9 * np.sin(2 * np.pi * 13 * t)
    saw = sum(np.sin(n * (2 * np.pi * 100 * t) + wobble * np.sqrt(n)) / n for n in range(1, 24))
    sub = np.sin(2 * np.pi * 50 * t) + .6 * np.sin(2 * np.pi * 100 * t)
    tear = low(np.abs(k.rng.normal(size=t.size)), 26)
    tear = np.clip((tear / np.mean(tear) - .7) * 1.4, .1, 2)
    k.x += .48 * saw + .42 * sub + .30 * k.noise(700, 3600) * tear + .15 * k.noise(3600, 11000) * tear
    crackle(k, 0, 2.1, 120, .95)
    k.x = np.tanh(high(k.x, 45) * .85)
    loop(k.x, "repeater_hum")


def repeater_off(_):
    """The arc collapsing."""
    k = Take("repeater_off", 0, .42)
    u = k.t
    k.rush(900, 6500, 0, .001, .05, .45)
    crackle(k, .01, .24, 15, .32)
    k.squash(1.3)
    finish(k, "repeater_off_1", floor=400)


# --- Ordnance ---------------------------------------------------------------

def rocket_fly(_):
    k = Take("rocket_fly", 0, 1.62)
    roar = .55 * k.noise(70, 260) + .55 * k.noise(260, 1000) + .34 * k.noise(1000, 3800) + .12 * k.noise(3800, 9000)
    flutter = low(k.rng.normal(size=k.t.size), 45)
    k.x = np.tanh(roar * (1 + .4 * flutter / np.std(flutter)) * .8)
    loop(k.x, "rocket_fly")


def rocket_blast(i):
    """Shaped charge: an enormous sub drop, fireball roar and falling masonry."""
    k = Take("rocket_blast", i, 2.5)
    k.pressure(.0004, .009, 2.2)
    k.pressure(.013, .019, 1.2)
    k.gas([1.6, 1.4, 1.1, .8, .5, .3], [.36, .22, .12, .060, .030, .014])
    k.body(120, 29, .07, .42, 1.9, drive=2.5)
    k.squash(1.5)
    k.rush(60, 420, .05, .06, .36, .36)
    k.echoes([.09, .17, .31, .52], .28, .72, 1300)
    k.tail(.22, .72, 850)
    for at in k.rng.uniform(.28, 1.4, 22):
        k.rush(250, 2600, at, .0006, k.rng.uniform(.005, .018), .15 * np.exp(-at * .9))
    finish(k, f"rocket_blast_{i + 1}", presence=1.9, drive=0.7, floor=26)


def blast(i):
    """Frag: sharper and higher than the rocket, with shrapnel singing outward."""
    k = Take("blast", i, 1.7)
    k.pressure(.0004, .0055, 2.0)
    k.gas([1.2, 1.2, 1.05, .9, .65, .4], [.22, .14, .080, .045, .022, .012])
    k.body(165, 42, .045, .23, 1.6, drive=2.2)
    k.squash(1.45)
    k.echoes([.06, .115, .2, .34], .26, .7, 1800)
    k.tail(.17, .46, 1150)
    for at in k.rng.uniform(.03, .5, 12):
        k.metal(at, k.rng.uniform(1500, 4200), .10 * np.exp(-at * 3), .03)
    finish(k, f"blast_{i + 1}", presence=2.0, drive=0.65, floor=28)


# --- Small parts ------------------------------------------------------------

def casing(i):
    k = Take("casing", i, .5)
    at, gap = .001, .105
    for n in range(4):
        glass(k, at, 3300 * k.tune, .5 * .52 ** n, .036, ((1, 1), (1.72, .6), (2.4, .4)))
        at += gap
        gap *= .62
    finish(k, f"casing_{i + 1}", floor=600, peak=.6)


def shell(i):
    """Spent shotgun hull: hollow plastic with a brass rim."""
    k = Take("shell", i, .45)
    at, gap = .001, .12
    for n in range(3):
        k.body(760, 520, .01, .018, .5 * .5 ** n, at, 1)
        k.rush(600, 3000, at, .0003, .008, .3 * .5 ** n)
        glass(k, at, 2500, .16 * .5 ** n, .02, ((1, 1), (1.9, .4)))
        at += gap
        gap *= .6
    finish(k, f"shell_{i + 1}", floor=250, peak=.6)


def hit(i):
    """Hit confirmation: a tiny dry tick that cuts through gunfire."""
    k = Take("hit", i, .09)
    k.body(1900, 1250, .006, .013, .8, drive=1.2)
    k.rush(2500, 8500, .0003, .0002, .005, .5)
    finish(k, f"hit_{i + 1}", floor=500, fade=.02, peak=.7)


def kill(_):
    """Kill confirmation: the tick with weight behind it."""
    k = Take("kill", 0, .4)
    k.body(210, 70, .03, .075, 1.0)
    k.rush(1500, 7000, .0004, .0003, .010, .5)
    glass(k, .002, 820, .38, .13, ((1, 1), (1.5, .75), (2.02, .35)))
    finish(k, "kill_1", floor=50, peak=.8)


# --- Energy sword -----------------------------------------------------------

def sword(i):
    """An energy blade moving through air: a smooth hum that swells and bends as it passes."""
    k = Take("sword", i, .75)
    t = k.t
    centre = .26 + k.rng.uniform(-.02, .02)
    # Gentle, wide swell; the blade's idle hum is always underneath.
    swell = .35 + .65 * np.exp(-.5 * ((t - centre) / .12) ** 2)
    swell *= np.minimum(t / .05, 1)
    bend = 1.08 - .14 * np.tanh((t - centre) / .1)
    phase = 2 * np.pi * np.cumsum(104 * k.tune * bend) / RATE
    # A soft, round tone: few harmonics, and two near-unison voices that slowly beat.
    hum = sum(np.sin(n * phase) * .55 ** (n - 1) for n in range(1, 7))
    hum += .8 * sum(np.sin(n * phase * 1.007 + 1.3) * .5 ** (n - 1) for n in range(1, 5))
    hum = np.tanh(.9 * hum)
    k.x += .6 * low(hum, 2200) * swell
    # A faint, high buzz of the energy itself, and only a breath of air.
    k.x += .025 * low(high(np.sign(np.sin(phase * 2)), 1200), 5000) * swell
    k.x += .05 * k.noise(500, 2200) * swell ** 3
    k.x = high(k.x, 60)
    finish(k, f"sword_{i + 1}", floor=55, fade=.18, drive=.8, peak=.8)


# --- Handling ---------------------------------------------------------------
# Reloads are edited field recordings instead: see reload_audio.py and README.md.

def melee(i):
    """A heavy gun swung hard: air only, because the hit has its own sound."""
    k = Take("melee", i, .42)
    k.rush(140, 520, .035, .030, .060, .9)
    k.rush(500, 1700, .050, .022, .038, .55)
    k.rush(1700, 5200, .058, .016, .024, .20)
    k.metal(.012, 900, .16, .010)
    finish(k, f"melee_{i + 1}", floor=90, fade=.10, drive=.8, peak=.8)


def smack(i):
    """A gun butt into armour: chest thump, a dry crack and plates jolting."""
    k = Take("smack", i, .60)
    k.pressure(.001, .0035, 1.1)
    k.body(210, 46, .028, .120, 1.5, drive=2.2)
    k.rush(260, 900, .001, .0006, .030, 1.1)
    k.rush(1100, 4200, .001, .0004, .011, .95)
    k.metal(.003, 720, .9, .020)
    k.metal(.030, 1250, .35, .012)
    k.metal(.074, 980, .18, .012)
    k.rush(90, 260, .012, .006, .080, .5)
    finish(k, f"smack_{i + 1}", floor=36, fade=.14, drive=1.5, peak=.95)


def lift(i):
    """A soft puff at the vents that opens into a short wash of air."""
    k = Take("lift", i, 1.10)
    k.rush(145, 370, .0, .023, .115, .17)
    k.rush(480, 1450, .005, .032, .13, .074)
    k.rush(1900, 5200, .012, .043, .145, .026)

    # Stagger the air bands so the sound blooms gently as the rider rises.
    k.rush(740, 2100, .044, .090, .205, .049)
    k.rush(280, 840, .074, .103, .23, .081)
    k.rush(110, 310, .098, .114, .245, .093)
    k.x *= 1 + .07 * k.noise(3, 11)
    finish(k, f"lift_{i + 1}", floor=92, fade=.28, drive=.85, peak=.82)


def man_cannon(i):
    """A charge let go under your boots: a deep thump, then a long rush of air that thins out with distance."""
    k = Take("man_cannon", i, 1.9)
    k.body(150, 38, .07, .24, 1.0, drive=1.8)
    k.rush(90, 300, .0, .010, .22, .55)
    k.rush(300, 1100, .015, .050, .34, .34)
    k.rush(1100, 4200, .030, .080, .42, .13)
    # The coils: a tone that climbs with the rider.
    t = k.t
    climb = 2 * np.pi * np.cumsum(k.tune * (180 + 420 * (1 - np.exp(-t / .30)))) / RATE
    k.x += .16 * (np.sin(climb) + .5 * np.sin(2.01 * climb)) * k.env(.0, .04, .30)
    k.x *= 1 + .06 * k.noise(4, 13)
    finish(k, f"man_cannon_{i + 1}", floor=34, fade=.5, drive=1.0, peak=.9)


# --- The player's own shield ------------------------------------------------

def shield_crack(i):
    """The shield bursting around you: an electric snap, falling glass and the power draining away."""
    k = Take("shield_crack", i, 1.1)
    k.pressure(.0004, .003, .9)
    k.rush(1500, 11000, .0005, .0003, .022, .9)
    k.thump(.0005, 240, .09, .8)
    crackle(k, .004, .30, 34, .45)
    k.squash(1.2)
    for at in np.sort(k.rng.uniform(.004, .22, 9)):
        glass(k, at, k.rng.uniform(1900, 3900), .10, .10)
    u = k.t
    fall = 2 * np.pi * np.cumsum(k.tune * (130 + 760 * np.exp(-u / .16))) / RATE
    k.x += .42 * (np.sin(fall) + .35 * np.sin(2.01 * fall)) * k.env(.004, .006, .24)
    k.tail(.05, .22, 2600)
    finish(k, f"shield_crack_{i + 1}", floor=45, presence=.4, drive=.9, fade=.2)


def shield_low(_):
    """No shield: two quick falling notes and a rest, in step with the red pulse at the edge of the view."""
    k = Take("shield_low", 0, .698)
    for at, hz in [(.004, 932), (.130, 740)]:
        u = np.maximum(k.t - at, 0)
        gate = np.clip(u / .006, 0, 1) * np.clip((.095 - u) / .03, 0, 1)
        tone = sum(level * np.sin(2 * np.pi * hz * n * u) for n, level in [(1, 1), (2, .32), (3, .16), (.5, .3)])
        k.x += np.tanh(1.3 * tone) * gate
    finish(k, "shield_low", floor=120, fade=.05, drive=.8, peak=.8)


def shield_charge(_):
    """Four seconds of power climbing back, the time an empty shield takes, then a chime as it locks in."""
    k = Take("shield_charge", 0, 5.0)
    rise = np.clip(k.t / 4, 0, 1)
    pitch = 2 * np.pi * np.cumsum(150 * 2 ** (1.75 * rise)) / RATE
    # Three slightly detuned voices beat against each other, faster as they climb.
    hum = sum(np.sin(pitch * d) + .4 * np.sin(2 * pitch * d) + .18 * np.sin(3 * pitch * d) for d in (.996, 1, 1.005))
    shimmer = k.noise(2500, 7000) * (.5 + .5 * np.sin(2 * np.pi * np.cumsum(5 + 11 * rise) / RATE))
    swell = np.clip(k.t / .12, 0, 1) * (.45 + .55 * rise) * np.clip((4.10 - k.t) / .14, 0, 1)
    k.x += (.26 * hum + .07 * shimmer * rise) * swell
    for at, hz in [(3.98, 1010), (4.06, 1515)]:
        glass(k, at, hz, .5, .28, modes=((1, 1), (2, .3), (3.01, .12)))
    finish(k, "shield_charge", floor=90, fade=.3, drive=.8, peak=.8)


CUES = {br: 4, pistol: 3, smg: 4, shotgun: 3, sniper: 2, rocket: 2,
        crystal_launch: 3, crystal_stick: 3, crystal_break: 3,
        repeater: 2, repeater_hum: 1, repeater_off: 1,
        rocket_fly: 1, rocket_blast: 2, blast: 2, lift: 3, man_cannon: 2,
        casing: 2, shell: 2, hit: 2, kill: 1, sword: 2, melee: 2, smack: 3,
        shield_crack: 2, shield_low: 1, shield_charge: 1}

if __name__ == "__main__":
    wanted = set(sys.argv[1:])
    for cue, takes in CUES.items():
        if wanted and cue.__name__ not in wanted:
            continue
        for variation in range(takes):
            cue(variation)
        print("wrote", cue.__name__, takes)
