# Soldier model

The soldier is the human battlesuit from [Unvanquished](https://unvanquished.net): concept by PhilZero, modelled by lhdc,
textured by Stannum, animated by gavlig and implemented by Ishq, as listed in its
[media credits](https://wiki.unvanquished.net/wiki/Credits/Media).
The original files are in [UnvanquishedAssets/res-players_src.dpkdir](https://github.com/UnvanquishedAssets/res-players_src.dpkdir).

License: [Creative Commons Attribution-ShareAlike 3.0](https://creativecommons.org/licenses/by-sa/3.0/). It allows commercial use.
Changed versions of the model or its textures have to be shared under the same license, so every file in this folder is.

Changes: `tools/soldier_body.py` fits the suit to this game's joints, closes the hands around a grip, splits it at the waist,
leaves out the original animations, and adds a mask that `look/suit.gdshader` uses to paint the plates in team colours.
