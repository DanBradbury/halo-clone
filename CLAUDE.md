# Vector Fall

Build, test and save this project with **Godot 4.8 stable** (standard, not .NET). Branches get opened in the 4.8 editor, so a project saved by an older version brings up the upgrade warning.

On Linux, get it from the official builds:

```sh
curl -fLO https://github.com/godotengine/godot-builds/releases/download/4.8-stable/Godot_v4.8-stable_linux.x86_64.zip
```

- `config/features` in `project.godot` must keep saying `"4.8"`. A branch that still says 4.5 needs `main` merged into it.
- Run `godot --headless --path . --import` once before the tests. The tests are listed under "Run the tests" in `README.md`.
- To move to a newer Godot, change the version here, in `project.godot`, `README.md`, `packaging/README.md`, `tools/readme_art.py` and `.github/workflows/playtest.yml`, then import and commit the changed `.import` files.
