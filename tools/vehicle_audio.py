"""Synthesises the vehicle sounds in vehicles/audio.

Run from the repository root with numpy and scipy installed, then let Godot re-import:
    python tools/vehicle_audio.py
"""
from pathlib import Path
import numpy as np
from scipy.signal import butter, sosfilt, sosfiltfilt
from scipy.io import wavfile

RATE = 44100
OUT = Path("vehicles/audio")


def band(x, lo, hi, loop=False):
    sos = butter(2, [lo, hi], btype="bandpass", fs=RATE, output="sos")
    if not loop:
        return sosfilt(sos, x)
    # Filtered three times round, so that a loop has no seam.
    return sosfilt(sos, np.tile(x, 3))[x.size:2 * x.size]


def noise(rng, n, lo, hi, loop=False):
    x = band(rng.normal(size=n), lo, hi, loop)
    return x / np.std(x)


def save(name, x, peak=.89):
    OUT.mkdir(parents=True, exist_ok=True)
    x = x - np.mean(x)
    x = np.tanh(x / np.max(np.abs(x)) * 1.25)
    x = x / np.max(np.abs(x)) * peak
    wavfile.write(OUT / f"{name}.wav", RATE, (x * 32767).astype(np.int16))


def mastiff():
    """A big diesel: uneven firing pulses, a rattling body and the breath of a turbo. Two seconds, seamless."""
    rng = np.random.default_rng(5)
    n = 2 * RATE
    t = np.arange(n) / RATE
    x = np.zeros(n)
    fires = 76  # whole number of pulses, so that it loops
    strength = np.tile(1 + rng.uniform(-.22, .22, 4), fires // 4)
    pulse_t = np.arange(int(.09 * RATE)) / RATE
    for i in range(fires):
        at = int(i * n / fires)
        tone = np.sin(2 * np.pi * 58 * pulse_t) * np.exp(-pulse_t / .020)
        tone += .55 * np.sin(2 * np.pi * 121 * pulse_t + .6) * np.exp(-pulse_t / .012)
        tone += .30 * rng.normal(size=pulse_t.size) * np.exp(-pulse_t / .005)
        np.add.at(x, (at + np.arange(pulse_t.size)) % n, tone * strength[i])
    x = band(x, 35, 2600, True)
    x /= np.std(x)
    beat = .5 + .5 * np.sin(2 * np.pi * (fires / 2) * t)
    x += .22 * noise(rng, n, 300, 1800, True) * beat
    x += .05 * np.sin(2 * np.pi * 1210 * t + 2.0 * np.sin(2 * np.pi * 3 * t))
    save("mastiff", x, .8)


def turret():
    """A heavy round: a hard crack, a chest of low end and the clank of the action."""
    for take in range(4):
        rng = np.random.default_rng(40 + take)
        n = int(.55 * RATE)
        t = np.arange(n) / RATE
        tune = 1 + rng.uniform(-.04, .04)
        x = 1.5 * (1 - t / .0016) * np.exp(-t / .0016)
        for lo, hi, gain, decay in [(50, 140, .95, .060), (140, 420, .80, .045), (420, 1300, .62, .026), (1300, 4200, .48, .014), (4200, 12000, .30, .007)]:
            x += gain * noise(rng, n, lo, hi) * np.exp(-t / decay) * (1 - np.exp(-t / .0004))
        x += .9 * np.sin(2 * np.pi * (62 * t * tune + 2.6 * (1 - np.exp(-t / .016)))) * np.exp(-t / .055)
        for at, hz, gain in [(.031, 2350, .16), (.047, 1680, .13), (.058, 3300, .07)]:
            u = np.maximum(t - at, 0)
            x += gain * np.sin(2 * np.pi * hz * tune * u) * np.exp(-u / .010) * (t > at)
        x += .10 * noise(rng, n, 180, 1500) * np.exp(-t / .16) * (1 - np.exp(-t / .03))
        x *= np.minimum(1, (t[-1] - t) / .05)
        save(f"turret_{take + 1}", x)


def wisp():
    """Two humming coils a little out of tune, with air rushing through. Two seconds, seamless."""
    rng = np.random.default_rng(9)
    n = 2 * RATE
    t = np.arange(n) / RATE
    x = np.zeros(n)
    # Whole numbers of turns in two seconds, so that it loops.
    for hz, gain in [(84, .8), (85.5, .7), (168, .45), (252.5, .30), (421, .16), (633, .10), (947.5, .05)]:
        wobble = .9 * np.sin(2 * np.pi * 2.5 * t + hz)
        x += gain * np.sin(2 * np.pi * hz * t + wobble)
    x *= 1 + .16 * np.sin(2 * np.pi * 11 * t)
    x += .35 * noise(rng, n, 350, 2400, True) * (1 + .3 * np.sin(2 * np.pi * 1.5 * t))
    save("wisp", x, .75)


def plasma():
    """A bolt leaving: a falling chirp over a soft thump, and a fizz."""
    for take in range(3):
        rng = np.random.default_rng(120 + take)
        n = int(.38 * RATE)
        t = np.arange(n) / RATE
        tune = 1 + rng.uniform(-.05, .05)
        fall = 2 * np.pi * tune * (260 * t + 1250 * .045 * (1 - np.exp(-t / .045)))
        x = .8 * np.sin(fall + 1.6 * np.sin(fall * 1.5) * np.exp(-t / .05)) * np.exp(-t / .075)
        x += .7 * np.sin(2 * np.pi * (70 * t + 2.0 * (1 - np.exp(-t / .012)))) * np.exp(-t / .045)
        x += .28 * noise(rng, n, 1800, 8000) * np.exp(-t / .030)
        x += .07 * noise(rng, n, 600, 3000) * np.exp(-t / .12)
        x *= np.minimum(1, t / .0012) * np.minimum(1, (t[-1] - t) / .05)
        save(f"plasma_{take + 1}", x)


def crash():
    """Plates and springs taking a knock."""
    for take in range(3):
        rng = np.random.default_rng(70 + take)
        n = int(.8 * RATE)
        t = np.arange(n) / RATE
        x = 1.3 * np.sin(2 * np.pi * (48 * t + 1.6 * (1 - np.exp(-t / .03)))) * np.exp(-t / .09)
        x += .8 * noise(rng, n, 90, 700) * np.exp(-t / .05)
        for _ in range(9):
            at = rng.uniform(0, .10)
            u = np.maximum(t - at, 0)
            x += rng.uniform(.06, .2) * np.sin(2 * np.pi * rng.uniform(260, 2400) * u) * np.exp(-u / rng.uniform(.02, .10)) * (t > at)
        x += .22 * noise(rng, n, 1500, 7000) * np.exp(-t / .035)
        x *= np.minimum(1, (t[-1] - t) / .1)
        save(f"crash_{take + 1}", x)


if __name__ == "__main__":
    mastiff()
    turret()
    wisp()
    plasma()
    crash()
