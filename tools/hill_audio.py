"""Makes the King of the Hill sounds in player/audio, and the announcer's call for every mode.

Run from the repository root with numpy and scipy installed, then let Godot re-import:
    python tools/hill_audio.py
    python tools/hill_audio.py --calls       remakes the mode calls in player/audio/announcer instead

The cues are synthesized here: warm detuned tones with slow edges over filtered noise, with nothing that rings.
The calls are spoken by the am_onyx voice of Kokoro (Apache 2.0). They need `pip install kokoro-onnx`, and
kokoro-v1.0.onnx and voices-v1.0.bin from https://github.com/thewh1teagle/kokoro-onnx/releases in .godot/kokoro.
"""
from pathlib import Path
import sys
import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, resample_poly, sosfilt

RATE = 44100
OUT = Path("player/audio")
# The file each mode's call is saved to, and what the voice reads. Single words come out clearer without a shout.
CALLS = {
    "slayer": "Slayer.", "oddball": "Oddball.", "death_match": "Death Match!", "team_death_match": "Team Death Match!",
    "capture_the_flag": "Capture the Flag!", "king_of_the_hill": "King of the Hill!"}
rng = np.random.default_rng(31)


def span(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def low(x, cut, order=2):
    return sosfilt(butter(order, cut, "low", fs=RATE, output="sos"), x)


def band(x, a, b):
    return sosfilt(butter(2, (a, b), "band", fs=RATE, output="sos"), x)


def shape(t, attack, hold, fade):
    """Rises over `attack`, stays for `hold` and dies away with the time constant `fade`."""
    up = np.clip(t / attack, 0, 1)
    return np.sin(up * np.pi / 2) ** 2 * np.exp(-np.clip(t - attack - hold, 0, None) / fade)


def tone(t, start, end=None, glide=.12, cut=1500):
    """Three slightly detuned voices, dulled so that no overtone stands out."""
    pitch = start if end is None else start + (end - start) * np.clip(t / glide, 0, 1) ** .7
    pitch = np.broadcast_to(pitch, t.shape)
    out = np.zeros_like(t)
    for cents, level in ((-7, .8), (0, 1), (8, .8)):
        phase = 2 * np.pi * np.cumsum(pitch * 2 ** (cents / 1200)) / RATE
        out += level * sum(np.sin(phase * n) / n ** 1.7 for n in range(1, 7))
    return low(out, cut) / 3


def air(t, a, b):
    """Noise whose band slides from a to b hertz."""
    noise = rng.standard_normal(len(t))
    steps = np.geomspace(a, b, 9)
    bands = [band(noise, f * .7, f * 1.4) for f in steps]
    where = np.clip(t / t[-1], 0, 1) * 8
    return sum(x * np.clip(1 - np.abs(where - i), 0, 1) for i, x in enumerate(bands))


def at(total, start, sound):
    n = int(start * RATE)
    total[n:n + len(sound)] += sound[:len(total) - n]


def room(x, wet=.16, length=.35):
    t = span(length)
    tail = low(rng.standard_normal(len(t)), 2600) * np.exp(-t / (length * .28))
    tail /= np.sqrt((tail ** 2).sum())
    return x + wet * np.convolve(x, tail)[:len(x)]


def save(name, x, peak=.8):
    x = sosfilt(butter(2, 45, "high", fs=RATE, output="sos"), x)
    end = min(int(.05 * RATE), len(x) // 3)
    x[-end:] *= np.linspace(1, 0, end) ** 2
    x = x / np.abs(x).max() * peak
    wavfile.write(OUT / f"{name}.wav", RATE, (x * 32767).astype(np.int16))
    print(f"{name}: {len(x) / RATE:.2f} s")


def cues():
    # Marked: two low notes, the second higher, with a breath of air under them.
    t = span(1.15)
    x = .30 * air(t, 500, 1500) * shape(t, .30, .1, .22)
    for start, pitch in ((0, 220), (.24, 329.6)):
        s = span(.8)
        at(x, start, .8 * tone(s, pitch, cut=1300) * shape(s, .035, .10, .16))
    save("hill_next", room(x))

    # Open: air rushes in, then a low swell lands under an open fifth.
    t = span(1.7)
    x = .55 * air(t, 260, 2600) * shape(t, .30, 0, .20)
    s = span(1.4)
    at(x, .26, 1.0 * np.sin(2 * np.pi * np.cumsum(46 + 60 * np.exp(-s / .06)) / RATE) * shape(s, .012, .03, .20))
    for pitch, level in ((146.8, .75), (220, .60), (293.7, .42)):
        at(x, .27, level * tone(s, pitch, cut=1700) * shape(s, .06, .20, .28))
    save("hill_live", room(x, .22, .6))

    # Yours: a quick step up to a full chord.
    t = span(1.1)
    x = .16 * air(t, 700, 2000) * shape(t, .12, 0, .15)
    for start, pitches, fade in ((0, (196,), .08), (.12, (293.7, 370, 440), .22)):
        s = span(.95)
        for pitch in pitches:
            at(x, start, .7 * tone(s, pitch, cut=1600) * shape(s, .02, .08, fade))
    save("hill_taken", room(x))

    # Theirs: the same step, down and dull.
    t = span(1.1)
    x = .14 * air(t, 900, 300) * shape(t, .05, .05, .16)
    for start, pitches, fade in ((0, (293.7,), .08), (.13, (174.6, 207.7), .24)):
        s = span(.95)
        for pitch in pitches:
            at(x, start, .8 * tone(s, pitch, pitch * .97, .3, 950) * shape(s, .02, .08, fade))
    save("hill_lost", room(x))

    # Contested: two notes that will not settle, trading places twice.
    t = span(.85)
    x = np.zeros_like(t)
    for i, pitch in enumerate((233.1, 207.7, 233.1, 207.7)):
        s = span(.3)
        at(x, i * .125, (1 - .12 * i) * tone(s, pitch, cut=1200) * shape(s, .012, .055, .035))
    save("hill_contested", room(x, .12))

    # The last three seconds.
    t = span(.22)
    save("hill_tick", tone(t, 392, 370, .05, 1100) * shape(t, .006, .015, .035))


def calls():
    from kokoro_onnx import Kokoro
    source = Path(".godot/kokoro")
    speaker = Kokoro(str(source / "kokoro-v1.0.onnx"), str(source / "voices-v1.0.bin"))
    for name, words in CALLS.items():
        call(name, *speaker.create(words, voice="am_onyx", speed=.92, lang="en-us"))


def call(name, voice, rate):
    voice = np.asarray(voice, float)
    loud = np.flatnonzero(np.abs(voice) > .015)
    voice = np.pad(voice[max(loud[0] - 300, 0):loud[-1] + 1200], (240, int(rate * .5)))
    # Deeper and larger, to sit beside the multikill calls.
    voice = resample_poly(voice, int(RATE * 1.12), rate)
    voice = sosfilt(butter(2, 70, "high", fs=RATE, output="sos"), voice)
    voice = voice + .55 * band(voice, 90, 240) + .35 * band(voice, 2200, 5200)
    voice = np.tanh(voice / np.abs(voice).max() * 2.0)
    t = np.arange(len(voice)) / RATE
    sides = []
    for side in (0, 1):
        thick = voice.copy()
        for delay, depth, speed in ((.013, .0011, .7), (.021, .0016, .43)):
            when = t - delay - depth * np.sin(2 * np.pi * speed * t + side * 2.1)
            thick += .28 * np.interp(when, t, voice, left=0)
        tail = span(.45)
        hall = low(rng.standard_normal(len(tail)), 3200) * np.exp(-tail / .11)
        thick += .20 * np.convolve(thick, hall / np.sqrt((hall ** 2).sum()))[:len(thick)]
        sides.append(thick)
    out = np.stack(sides, 1)
    end = int(.12 * RATE)
    out[-end:] *= np.linspace(1, 0, end)[:, None] ** 2
    body = np.abs(out).max(1) > .05 * np.abs(out).max()
    out *= .179 / np.sqrt((out[body] ** 2).mean())
    out = np.where(np.abs(out) > .6, np.sign(out) * (.6 + .2 * np.tanh((np.abs(out) - .6) / .2)), out)
    wavfile.write(OUT / f"announcer/{name}.wav", RATE, (out * 32767).astype(np.int16))
    print(f"{name}: {len(out) / RATE:.2f} s")


if "--calls" in sys.argv:
    calls()
else:
    cues()
