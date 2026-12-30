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
    "runner": "235470_3843719",
    "uzi": "677160_7157894", "scifi": "836546_14143165", "charge": "645778_3371712",
    "zap": "853286_9129912", "ice": "427090_5984825", "chime": "773403_5828667",
}

# Each cue is its length, then takes made of (source, from, to, hit, at, gain, pitch[, fade]).
# from, to and hit are seconds into the recording. The hit lands `at` seconds into the cue,
# matching the hands in player/moves.gd. fade is how long the end takes to die away. Below 1, pitch makes a part sound bigger and slower.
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
    # Unlatched, then the first rocket seated at .78.
    "reload_rocket": (1.04, [
        [("rpg", .25, .50, .32, .12, .45, .85),
         ("rpg", 6.28, 6.80, 6.60, .78, .85, .84), ("mortar", .13, .32, .18, .78, .55, .80)],
        [("rpg", .25, .50, .32, .12, .45, .82),
         ("rpg", 6.28, 6.80, 6.60, .78, .85, .80), ("mortar", .13, .32, .18, .78, .55, .76)],
    ]),
    # A second rocket, from the moment the hand goes back for it.
    "load_rocket": (.88, [
        [("rpg", 6.28, 6.80, 6.60, .62, .85, .80), ("mortar", .13, .32, .18, .62, .55, .76)],
        [("rpg", 3.62, 4.02, 3.84, .62, .85, .80), ("mortar", .13, .32, .18, .62, .55, .80)],
    ]),
    # Latched as the launcher comes down.
    "close_rocket": (.30, [
        [("rpg", 7.46, 7.74, 7.52, .07, .50, .85)],
        [("rpg", 7.46, 7.74, 7.52, .07, .50, .82)],
    ]),
    # Side magazine out at .28 and home at .71, then the bolt back at 1.10 and released at 1.20.
    "reload_smg": (1.45, [
        [("uzi", .20, .46, .395, .28, .45, 1.04), ("uzi", 1.80, 2.22, 2.055, .71, .85, 1.04),
         ("uzi", 3.04, 3.26, 3.14, 1.10, .50, 1.05), ("uzi", 3.40, 3.72, 3.52, 1.20, .90, 1.04)],
        [("uzi", .20, .46, .395, .28, .45, 1.0), ("uzi", 1.80, 2.22, 2.055, .71, .85, 1.0),
         ("uzi", 3.04, 3.26, 3.14, 1.10, .50, 1.01), ("uzi", 3.40, 3.72, 3.52, 1.20, .90, 1.0)],
    ]),
    # Spent rack lifted at .23, a fresh one set down at .70 and slapped home at 1.02, where the needles ring.
    "reload_crystal": (1.45, [
        [("scifi", 1.17, 1.50, 1.21, .22, .35, .95), ("ice", 5.86, 6.02, 5.89, .26, .30, .90),
         ("scifi", 6.48, 6.80, 6.60, .70, .60, 1.0), ("ice", 4.81, 5.15, 4.84, .71, .40, .85, .2),
         ("scifi", 2.94, 3.20, 3.05, 1.02, .90, .90), ("chime", 1.10, 1.52, 1.12, 1.04, .24, 1.0, .3)],
        [("scifi", 1.17, 1.50, 1.21, .22, .35, .91), ("ice", 6.06, 6.24, 6.09, .26, .30, .92),
         ("scifi", 6.48, 6.80, 6.60, .70, .60, .96), ("ice", 1.72, 2.05, 1.75, .71, .40, .85, .2),
         ("scifi", 10.22, 10.52, 10.35, 1.02, .90, .88), ("chime", 7.00, 7.42, 7.02, 1.04, .24, 1.0, .3)],
    ]),
    # Cell unlocked at .19, drawn out at .27, seated at .70 and locked at .98, when the arc comes back.
    "reload_repeater": (1.45, [
        [("charge", .22, .32, .24, .19, .45, .90), ("scifi", 1.17, 1.50, 1.21, .27, .30, .75),
         ("scifi", 6.48, 6.80, 6.60, .70, .80, .75), ("mortar", .13, .32, .18, .70, .45, .85),
         ("charge", .43, .76, .553, .98, .85, .85), ("zap", .30, .72, .32, 1.00, .5, 1.0, .3)],
        [("charge", .22, .32, .24, .19, .45, .86), ("scifi", 1.17, 1.50, 1.21, .27, .30, .72),
         ("scifi", 2.94, 3.25, 3.05, .70, .80, .74), ("mortar", .13, .32, .18, .70, .45, .81),
         ("charge", .43, .76, .553, .98, .85, .82), ("zap", .60, 1.02, .62, 1.00, .5, .97, .3)],
    ]),
}
# Someone running in boots, dulled so each step is a low thud and not a click.
CUES["step"] = (.30, [
    [("runner", at - .02, at + .28, at, .02, .8, .90, .12)] for at in (.06, .50, 2.51, 3.92, 5.54, 4.26)
])
# Both feet, one just after the other.
CUES["land"] = (.38, [
    [("runner", first - .02, first + .29, first, .02, .8, .80, .12), ("runner", second - .02, second + .28, second, .065, .6, .84, .12)]
    for first, second in [(5.54, .06), (3.92, 2.51)]
])
# These lose their treble and their rumble, and have the first crack of the heel pressed down into the thud behind it.
DULL = ("step", "land")
# Matches the loudness of the sniper reloads.
LOUDEST = .067


def recording(name, dull=False):
    ident = SOURCES[name]
    wav = CACHE / f"{ident}.wav"
    if not wav.exists():
        CACHE.mkdir(parents=True, exist_ok=True)
        mp3 = wav.with_suffix(".mp3")
        number = int(ident.split("_")[0])
        urllib.request.urlretrieve(PREVIEW.format(number // 1000, ident), mp3)
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", mp3, "-ac", "1", "-ar", str(RATE), wav], check=True)
    _, x = wavfile.read(wav)
    x = sosfilt(butter(2, 150 if dull else 110, btype="highpass", fs=RATE, output="sos"), x / 32768)
    return sosfilt(butter(2, 2000, fs=RATE, output="sos"), x) if dull else x


def mix(name, seconds, takes):
    for number, parts in enumerate(takes, 1):
        out = np.zeros(round(seconds * RATE))
        for source, start, stop, hit, at, gain, pitch, *fade in parts:
            x = recording(source, name in DULL)[round(start * RATE):round(stop * RATE)]
            x = np.interp(np.arange(0, len(x) - 1, pitch), np.arange(len(x)), x)
            ease = [round(.004 * RATE), round((fade[0] if fade else .05) * RATE)]
            x[:ease[0]] *= np.linspace(0, 1, ease[0])
            x[-ease[1]:] *= np.linspace(1, 0, ease[1]) ** 2
            x *= gain / np.max(np.abs(x))
            begin = round((at - (hit - start) / pitch) * RATE)
            if begin < 0: x, begin = x[-begin:], 0
            x = x[:len(out) - begin]
            out[begin:begin + len(x)] += x
        out = np.tanh(out * (3.5 if name in DULL else 1.3))
        out *= min(LOUDEST / np.std(out), .85 / np.max(np.abs(out)))
        out[:64] *= np.linspace(0, 1, 64)
        out[-882:] *= np.linspace(1, 0, 882)
        wavfile.write(OUT / f"{name}_{number}.wav", RATE, np.round(out * 32767).astype("<i2"))
    print("wrote", name, len(takes))


if __name__ == "__main__":
    for name, (seconds, takes) in CUES.items():
        if len(sys.argv) < 2 or name in sys.argv[1:]:
            mix(name, seconds, takes)
