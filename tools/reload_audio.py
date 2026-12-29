"""Cuts the recorded reload and footstep sounds in player/audio from CC0 Freesound recordings.

Run from the repository root with numpy, scipy and ffmpeg installed, then let Godot re-import:
    python tools/reload_audio.py [cue ...]

The recordings are downloaded once into .godot/reload_sources. README.md credits each one.
The sniper reloads were mixed by hand and are not made here.
"""
from pathlib import Path
import subprocess
import sys
import urllib.request
import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt

RATE = 44100
OUT = Path("player/audio")
CACHE = Path(".godot/reload_sources")
PREVIEW = "https://cdn.freesound.org/previews/{}/{}-hq.mp3"
SOURCES = {
    "ak": "674742_7157894", "m16": "725397_7157894", "ar": "348157_6362703",
    "hipower": "674569_7157894", "beretta": "580869_12681134",
    "spas": "882671_7157894", "handling": "673317_14265036",
    "rpg": "725401_7157894", "mortar": "854481_71257",
    "boots": "178990_2417094", "knight": "770083_13973196",
}

# Each cue is its length, then takes made of (source, from, to, hit, at, gain, pitch).
# from, to and hit are seconds into the recording. The hit lands `at` seconds into the cue,
# matching the hands in player/moves.gd. Below 1, pitch makes a part sound bigger and slower.
CUES = {
    # Magazine out at .27 and home at .71, then the bolt back at 1.10 and released at 1.20.
    "reload_br": (1.45, [
        [("ak", .185, .40, .295, .27, .50, .96), ("ak", .85, 1.24, 1.12, .71, .90, .94),
         ("ar", 3.68, 3.90, 3.80, 1.10, .50, .95), ("ar", 3.94, 4.30, 3.98, 1.20, .95, .92)],
        [("m16", .40, .72, .58, .27, .45, .97), ("ak", .85, 1.24, 1.12, .71, .90, .90),
         ("ar", 3.68, 3.90, 3.80, 1.10, .45, .98), ("ar", 3.94, 4.30, 3.98, 1.20, .95, .88)],
    ]),
    # Magazine out at .25 and home at .67, then the slide back at .98 and dropped at 1.07.
    "reload_pistol": (1.45, [
        [("hipower", 0, .32, .16, .25, .40, .95), ("hipower", 1.30, 1.75, 1.60, .67, .80, .93),
         ("beretta", 2.27, 2.42, 2.285, .98, .45, .95), ("beretta", 2.58, 2.86, 2.64, 1.07, .95, .92)],
        [("hipower", 0, .32, .16, .25, .40, .91), ("beretta", 1.32, 1.72, 1.497, .67, .80, .92),
         ("beretta", 2.27, 2.42, 2.285, .98, .45, .91), ("hipower", 3.50, 3.80, 3.575, 1.07, .95, .91)],
    ]),
    # The gun rolls over to show its loading port.
    "reload_shotgun": (.45, [
        [("handling", 1.12, 1.32, 1.18, .05, .6, .90), ("handling", 1.47, 1.68, 1.59, .20, .8, .90)],
        [("handling", 1.12, 1.32, 1.18, .05, .6, .85), ("handling", 7.05, 7.20, 7.09, .20, .8, .88)],
    ]),
    # Played as each shell is credited, so the push is short and the click comes at once.
    "load_shell": (.40, [
        [("spas", .125, .36, .17, .045, .9, .92)],
        [("spas", .945, 1.20, .985, .045, .9, .92)],
        [("spas", 1.655, 1.90, 1.70, .045, .9, .92)],
    ]),
    # Unlatched, a rocket seated in each tube at .78 and 1.67, then latched.
    "reload_rocket": (2.10, [
        [("rpg", .25, .50, .32, .12, .45, .85),
         ("rpg", 6.28, 6.80, 6.60, .78, .85, .84), ("mortar", .13, .32, .18, .78, .55, .80),
         ("rpg", 6.28, 6.80, 6.60, 1.67, .85, .80), ("mortar", .13, .32, .18, 1.67, .55, .76),
         ("rpg", 7.46, 7.74, 7.52, 1.92, .50, .85)],
        [("rpg", .25, .50, .32, .12, .45, .82),
         ("rpg", 6.28, 6.80, 6.60, .78, .85, .80), ("mortar", .13, .32, .18, .78, .55, .76),
         ("rpg", 3.62, 4.02, 3.84, 1.67, .85, .80), ("mortar", .13, .32, .18, 1.67, .55, .80),
         ("rpg", 7.46, 7.74, 7.52, 1.92, .50, .82)],
    ]),
}
# Heavy boots, with an armoured pair on tiles for the hard floor and a little rattle.
CUES["step"] = (.30, [
    [("boots", at - .01, at + .27, at, .012, .9, pitch), ("knight", armour - .01, armour + .27, armour, .012, .45, .92)]
    for at, armour, pitch in [(.95, 2.73, .94), (1.62, 4.04, .97), (5.63, 5.35, .92), (9.23, 8.0, .95), (17.47, 9.3, .98), (20.36, 10.69, .93)]
])
# Both boots at once, near enough.
CUES["land"] = (.45, [
    [("boots", 21.54, 21.95, 21.55, .012, .9, .80), ("boots", 19.73, 20.10, 19.74, .045, .6, .84),
     ("knight", 27.75, 27.95, 27.76, .015, .40, .85)],
    [("boots", 11.24, 11.65, 11.25, .012, .9, .78), ("boots", .94, 1.35, .95, .038, .6, .82),
     ("knight", 10.68, 11.05, 10.69, .015, .45, .82)],
])
# Matches the loudness of the sniper reloads.
LOUDEST = .067


def recording(name):
    ident = SOURCES[name]
    wav = CACHE / f"{ident}.wav"
    if not wav.exists():
        CACHE.mkdir(parents=True, exist_ok=True)
        mp3 = wav.with_suffix(".mp3")
        number = int(ident.split("_")[0])
        urllib.request.urlretrieve(PREVIEW.format(number // 1000, ident), mp3)
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", mp3, "-ac", "1", "-ar", str(RATE), wav], check=True)
    _, x = wavfile.read(wav)
    return sosfilt(butter(2, 110, btype="highpass", fs=RATE, output="sos"), x / 32768)


def mix(name, seconds, takes):
    for number, parts in enumerate(takes, 1):
        out = np.zeros(round(seconds * RATE))
        for source, start, stop, hit, at, gain, pitch in parts:
            x = recording(source)[round(start * RATE):round(stop * RATE)]
            x = np.interp(np.arange(0, len(x) - 1, pitch), np.arange(len(x)), x)
            ease = [round(.004 * RATE), round(.05 * RATE)]
            x[:ease[0]] *= np.linspace(0, 1, ease[0])
            x[-ease[1]:] *= np.linspace(1, 0, ease[1]) ** 2
            x *= gain / np.max(np.abs(x))
            begin = round((at - (hit - start) / pitch) * RATE)
            if begin < 0: x, begin = x[-begin:], 0
            x = x[:len(out) - begin]
            out[begin:begin + len(x)] += x
        out = np.tanh(out * 1.3)
        out *= min(LOUDEST / np.std(out), .85 / np.max(np.abs(out)))
        out[:64] *= np.linspace(0, 1, 64)
        out[-882:] *= np.linspace(1, 0, 882)
        wavfile.write(OUT / f"{name}_{number}.wav", RATE, np.round(out * 32767).astype("<i2"))
    print("wrote", name, len(takes))


if __name__ == "__main__":
    for name, (seconds, takes) in CUES.items():
        if len(sys.argv) < 2 or name in sys.argv[1:]:
            mix(name, seconds, takes)
