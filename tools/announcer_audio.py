"""Turns raw voice recordings into the announcer's calls in player/audio/announcer.

Run from the repository root with numpy, scipy and ffmpeg (built with rubberband) installed:
    python tools/announcer_audio.py cut RECORDING FOLDER       splits a recording into numbered takes and rates them
    python tools/announcer_audio.py make TAKE OUT.wav [STYLE]  turns one take into a finished call

Styles go from least to most processed: clean, warlord, machine. Then let Godot re-import.
"""
from pathlib import Path
import subprocess
import sys
import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, fftconvolve, sosfilt

RATE = 44100
# How far the voice drops in semitones, and how much of each layer joins it: an octave below, grit, a metallic double.
STYLES = {
    "clean": {"drop": -1.5, "under": .18, "grit": .12, "metal": 0.0, "hall": .16},
    "warlord": {"drop": -3.0, "under": .35, "grit": .30, "metal": .10, "hall": .24},
    "machine": {"drop": -4.0, "under": .45, "grit": .45, "metal": .38, "hall": .26}}
# Loudness of the whole call in LUFS, in line with the calls it replaces, and the highest a sample may reach.
LOUDNESS = -13.5
CEILING = .84


def ffmpeg(source, filters, data=None):
    """Runs a file, or mono samples, through ffmpeg and returns mono samples."""
    given = ["-f", "f32le", "-ar", str(RATE), "-ac", "1", "-i", "-"] if data is not None else ["-i", str(source)]
    done = subprocess.run(["ffmpeg", "-v", "error", *given, "-af", filters, "-f", "f32le", "-ar", str(RATE), "-ac", "1", "-"],
                          input=None if data is None else data.astype("<f4").tobytes(), capture_output=True, check=True)
    return np.frombuffer(done.stdout, "<f4").astype(float)


def sieve(x, kind, cut, order=2):
    return sosfilt(butter(order, cut, kind, fs=RATE, output="sos"), x)


def level(x, seconds=.02):
    """The loudness of each moment, as an envelope the length of x."""
    size = int(seconds * RATE)
    return np.sqrt(np.maximum(fftconvolve(x ** 2, np.ones(size) / size, "same"), 1e-12))


def follow(x, attack, release):
    """An envelope in 1 ms steps that rises and falls at its own speeds."""
    step = RATE // 1000
    peaks = np.abs(np.pad(x, (0, -len(x) % step))).reshape(-1, step).max(1)
    up, down = np.exp(-1 / attack), np.exp(-1 / release)
    out, now = np.empty(len(peaks)), 0.0
    for i, peak in enumerate(peaks):
        pull = up if peak > now else down
        now = pull * now + (1 - pull) * peak
        out[i] = now
    return np.interp(np.arange(len(x)), np.arange(len(peaks)) * step, out)


def squeeze(x, threshold, ratio, attack=4, release=90):
    over = np.maximum(follow(x, attack, release) / threshold, 1)
    return x * over ** (1 / ratio - 1)


def speech(x, gap=.35):
    """Start and end of every stretch of voice, ignoring pauses inside a line."""
    env = level(sieve(x, "highpass", 90), .03)
    floor, top = np.percentile(env, 15), np.percentile(env, 99.5)
    loud = np.flatnonzero(env > max(floor * 4, top * .035))
    if not len(loud): return []
    breaks = np.flatnonzero(np.diff(loud) > gap * RATE)
    spans = zip(loud[np.r_[0, breaks + 1]], loud[np.r_[breaks, len(loud) - 1]])
    return [(a, b) for a, b in spans if b - a > .18 * RATE and env[a:b].max() > top * .12]


def cut(source, folder):
    x = ffmpeg(source, "anull")
    folder = Path(folder)
    folder.mkdir(parents=True, exist_ok=True)
    spans = speech(x)
    quiet = np.ones(len(x), bool)
    for a, b in spans: quiet[max(a - RATE // 10, 0):b + RATE // 4] = False
    hiss = 20 * np.log10(np.sqrt((x[quiet] ** 2).mean()) + 1e-9) if quiet.any() else -180
    for i, (a, b) in enumerate(spans, 1):
        take = x[max(a - int(.06 * RATE), 0):b + int(.15 * RATE)]
        peak = np.abs(take).max()
        loud = 20 * np.log10(np.sqrt((x[a:b] ** 2).mean()))
        flat = int((np.abs(take) > max(peak * .995, .98)).sum())
        wavfile.write(folder / f"{i:03d}.wav", RATE, take.astype(np.float32))
        print(f"{i:03d}  {a / RATE:7.2f} s  lasts {(b - a) / RATE:.2f}  {loud:6.1f} dB  {loud - hiss:4.0f} over the room"
              + (f"  CLIPPED ({flat})" if flat > 8 else ""))


def make(source, target, style="warlord"):
    look = STYLES[style]
    x = ffmpeg(source, "highpass=f=65,afftdn=nr=14:nt=w:tn=1,deesser=i=0.25")
    spans = speech(x, 9)
    a, b = spans[0][0], spans[-1][1]
    x = x[max(a - int(.05 * RATE), 0):b + int(.08 * RATE)]
    fade = int(.008 * RATE)
    x[:fade] *= np.linspace(0, 1, fade)
    x[-4 * fade:] *= np.linspace(1, 0, 4 * fade)
    x /= np.abs(x).max()
    # Even out a hand-held recording before anything reacts to its level.
    x = squeeze(x, .25, 3.5)
    x = np.pad(x / np.abs(x).max(), (0, int(.06 * RATE)))

    def shift(semitones):
        y = ffmpeg(None, f"rubberband=pitch={2 ** (semitones / 12):.5f}:transients=crisp:pitchq=quality", x)
        return np.pad(y, (0, max(len(x) - len(y), 0)))[:len(x)]

    # The chest of a much larger man, with the words kept on top.
    voice = shift(look["drop"])
    voice = voice + .5 * sieve(voice, "bandpass", (85, 220)) - .3 * sieve(voice, "bandpass", (320, 620)) \
        + .5 * sieve(voice, "bandpass", (2200, 5200)) + .25 * sieve(x, "highpass", 5000)
    under = sieve(shift(look["drop"] - 12), "lowpass", 420)
    voice += look["under"] * under * (np.abs(voice).max() / max(np.abs(under).max(), 1e-6))
    voice /= np.abs(voice).max()
    # Grit is the middle of the voice driven hard, kept out of the lows and the hiss.
    grit = np.tanh(7 * sieve(voice, "bandpass", (350, 2600)))
    voice += look["grit"] * sieve(grit, "bandpass", (500, 4200))
    if look["metal"]:
        ring = voice.copy()
        for delay, gain in ((.0031, .7), (.0047, -.55), (.0073, .45)):
            late = int(delay * RATE)
            ring[late:] += gain * voice[:-late]
        voice += look["metal"] * sieve(ring, "highpass", 300)
    voice = np.tanh(1.6 * squeeze(voice / np.abs(voice).max(), .3, 3)) / np.tanh(1.6)

    # Two loose doubles and an arena around it, different in each ear. The middle stays solid.
    rng = np.random.default_rng(7)
    voice = np.pad(voice, (0, int(.55 * RATE)))
    t = np.arange(len(voice)) / RATE
    tail = np.arange(int(.9 * RATE)) / RATE
    sides = []
    for side in (0, 1):
        wet = voice.copy()
        for delay, depth, speed in ((.013, .0011, .7), (.022, .0016, .43)):
            when = t - delay - depth * np.sin(2 * np.pi * speed * t + side * 2.1)
            wet += .20 * np.interp(when, t, voice, left=0)
        hall = sieve(rng.standard_normal(len(tail)), "bandpass", (220, 3600)) * np.exp(-tail / .16)
        hall[:int(.018 * RATE)] = 0
        wet += look["hall"] * fftconvolve(voice, hall / np.sqrt((hall ** 2).sum()))[:len(voice)]
        sides.append(wet)
    out = np.stack(sides, 1)
    end = int(.3 * RATE)
    out[-end:] *= np.linspace(1, 0, end)[:, None] ** 2

    for _ in range(4):
        out *= 10 ** ((LOUDNESS - loudness(out)) / 20)
        knee = CEILING * .7
        out = np.where(np.abs(out) > knee, np.sign(out) * (knee + (CEILING - knee) * np.tanh((np.abs(out) - knee) / (CEILING - knee))), out)
    wavfile.write(target, RATE, (out * 32767).astype(np.int16))
    print(f"{target}: {len(out) / RATE:.2f} s, {loudness(out):.1f} LUFS, peak {np.abs(out).max():.2f}")


def loudness(x):
    done = subprocess.run(["ffmpeg", "-hide_banner", "-f", "f32le", "-ar", str(RATE), "-ac", "2", "-i", "-", "-af", "ebur128", "-f", "null", "-"],
                          input=x.astype("<f4").tobytes(), capture_output=True, check=True).stderr.decode()
    return float(done.rsplit("I:", 1)[1].split()[0])


if __name__ == "__main__":
    {"cut": cut, "make": make}[sys.argv[1]](*sys.argv[2:])
