"""Export desktop depots and generate local SteamPipe VDF files."""
import argparse
import os
import plistlib
from pathlib import Path
import shutil
import stat
import subprocess
import uuid
from contextlib import contextmanager
import zipfile

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "build"
CONTENT = BUILD / "content"
PRESETS = {"windows": "Windows", "linux": "Linux", "macos": "macOS"}
LAUNCH = {
    "windows": "VectorFall.exe",
    "linux": "VectorFall.x86_64",
    "macos": "VectorFall.app",
}


def run_engine(engine, *arguments):
    cmd = [engine, "--headless", "--path", str(ROOT), *map(str, arguments)]
    proc = subprocess.run(cmd, stderr=subprocess.STDOUT, stdout=subprocess.PIPE,
                          text=True, errors="replace")
    print(proc.stdout, flush=True)
    if proc.returncode or has_errors(proc.stdout):
        raise SystemExit(f"Godot failed during {arguments[0]}")


def has_errors(output):
    return any("ERROR:" in line and "Failed to read the root certificate store" not in line
               for line in output.splitlines())


def launcher_path(directory, platform):
    target = directory / LAUNCH[platform]
    if platform == "macos":
        with (target / "Contents" / "Info.plist").open("rb") as stream:
            filename = plistlib.load(stream)["CFBundleExecutable"]
        target = target / "Contents" / "MacOS" / filename
    return target


def executable(path):
    path.chmod(path.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)


def validate(directory, platform):
    launcher = launcher_path(directory, platform)
    if not launcher.is_file() or not launcher.stat().st_size:
        raise SystemExit(f"Missing launcher {launcher}")
    packs = list(directory.rglob("*.pck"))
    if not packs or any(not pack.stat().st_size for pack in packs):
        raise SystemExit(f"Missing game data under {directory}")


@contextmanager
def staging_directory():
    directory = BUILD / ("stage-" + uuid.uuid4().hex)
    directory.mkdir()
    try:
        yield directory
    finally:
        if directory.resolve().parent == BUILD.resolve():
            shutil.rmtree(directory)


def export(args):
    BUILD.mkdir(exist_ok=True)
    (BUILD / ".gdignore").touch()
    engine = shutil.which(args.godot)
    if not engine:
        raise SystemExit("Pass --godot with the installed Godot 4 editor executable.")
    run_engine(engine, "--import")
    CONTENT.mkdir(exist_ok=True)
    for platform in args.platform or PRESETS:
        with staging_directory() as staging:
            depot = staging / platform
            depot.mkdir()
            target = staging / "VectorFall.zip" if platform == "macos" else depot / LAUNCH[platform]
            run_engine(engine, "--export-release", PRESETS[platform], target)
            if platform == "macos":
                with zipfile.ZipFile(target) as archive:
                    archive.extractall(depot)
                bundles = list(depot.glob("*.app"))
                if len(bundles) != 1:
                    raise SystemExit(f"Expected one application bundle in {target}")
                if bundles[0].name != LAUNCH[platform]:
                    bundles[0].rename(depot / LAUNCH[platform])
                if os.name != "nt":
                    executable(launcher_path(depot, platform))
            elif platform == "linux" and os.name != "nt":
                executable(target)
            validate(depot, platform)
            (depot / "Engine-license.txt").write_text(
                "Built with Godot Engine. Godot and third-party license notices:\n"
                "https://godotengine.org/license/\n", encoding="utf-8")
            destination = CONTENT / platform
            # Move an earlier successful export aside until the replacement is ready.
            old = staging / "previous"
            if destination.exists():
                destination.rename(old)
            try:
                depot.rename(destination)
            except OSError:
                if old.exists():
                    old.rename(destination)
                raise
            print(f"Exported {destination}")


def positive_id(value):
    if not value.isascii() or not value.isdigit() or int(value) <= 0:
        raise argparse.ArgumentTypeError("Steam IDs must be positive integers")
    return str(int(value))


def manifests(args):
    ids = {platform: getattr(args, platform) for platform in PRESETS}
    if len(set(ids.values())) != len(ids):
        raise SystemExit("Use a distinct Steam depot ID for each OS")
    for platform in PRESETS:
        validate(CONTENT / platform, platform)
        if os.name != "nt" and platform != "windows":
            executable(launcher_path(CONTENT / platform, platform))
    directory = BUILD / "steam"
    directory.mkdir(exist_ok=True, parents=True)
    lines = []
    for platform, depot_id in ids.items():
        filename = f"depot_{depot_id}.vdf"
        (directory / filename).write_text(
            f'"DepotBuild"\n{{\n  "DepotID" "{depot_id}"\n'
            f'  "ContentRoot" "../content/{platform}"\n'
            '  "FileMapping"\n  {\n    "LocalPath" "*"\n    "DepotPath" "."\n'
            '    "Recursive" "1"\n  }\n}\n', encoding="utf-8")
        lines.append(f'    "{depot_id}" "{filename}"')
    prefix = (f'"AppBuild"\n{{\n  "AppID" "{args.app}"\n'
              '  "Desc" "Vector Fall playtest"\n  "ContentRoot" "../content"\n'
              '  "BuildOutput" "../steam-cache"\n')
    for preview in (False, True):
        path = directory / ("preview.vdf" if preview else "app.vdf")
        path.write_text(prefix + f'  "Preview" "{int(preview)}"\n  "Depots"\n  {{\n'
                        + "\n".join(lines) + "\n  }\n}\n", encoding="utf-8")
        print(path)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    exporter = commands.add_parser("export")
    exporter.add_argument("--godot", default=os.getenv("GODOT", "godot"))
    exporter.add_argument("--platform", action="append", choices=PRESETS)
    exporter.set_defaults(action=export)
    generator = commands.add_parser("manifests")
    for option in ["app", *PRESETS]:
        generator.add_argument(f"--{option}", required=True, type=positive_id)
    generator.set_defaults(action=manifests)
    options = parser.parse_args()
    options.action(options)
