"""Boot a staged native build and surface Godot startup failures on CI."""
import subprocess
import sys
from pathlib import Path

from build import has_errors, launcher_path

platform = sys.argv[1]
binary = launcher_path(Path("content") / platform, platform).resolve()
proc = subprocess.run([str(binary), "--headless", "--quit-after", "120",
                       "--log-file", str(Path("launch.log").resolve())],
                      timeout=60)
log = Path("launch.log").read_text(encoding="utf-8")
print(log)
if proc.returncode or has_errors(log):
    raise SystemExit("Packaged game failed its boot check")
