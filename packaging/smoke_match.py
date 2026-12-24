"""Exercise a packaged LAN lobby and ENet match with two game processes."""
import argparse
import json
from pathlib import Path
import re
import socket
import subprocess
import time


def await_log(process, path, marker, timeout=120):
    end = time.monotonic() + timeout
    while time.monotonic() < end:
        log = path.read_text(encoding="utf-8", errors="replace") if path.exists() else ""
        if "SCRIPT ERROR:" in log or "Compilation failed" in log:
            raise RuntimeError(log)
        if marker in log:
            return log
        if process.poll() is not None:
            raise RuntimeError(f"Game exited before {marker!r}.\n{log}")
        time.sleep(0.1)
    raise TimeoutError(f"Timed out waiting for {marker!r} in {path}")


def lobby_counts(level, mode):
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        probe.settimeout(2)
        probe.sendto(b"VECTORFALL/1 test", ("127.0.0.1", 27661))
        data = json.loads(probe.recv(1024))
        assert data["nonce"] == "test" and data["map"] == level
        assert data["port"] == 27660 and data["mode"] == mode
        return int(data["players"]), int(data.get("bots", 0))


def check(binary, logs, bots=False, level="The Arena", mode="Death Match"):
    logs.mkdir(parents=True, exist_ok=True)
    processes = []

    def launch(role, *arguments):
        log = logs / f"{role}-{time.time_ns()}.log"
        process = subprocess.Popen(
            [str(binary), "--headless", "--log-file", str(log), "--", f"--{role}", *arguments],
            cwd=binary.parent,
        )
        processes.append(process)
        return process, log

    try:
        host, host_log = launch("host", f"--map={level}", f"--mode={mode}", *(["--bots"] if bots else []))
        await_log(host, host_log, f"Hosted {mode}")
        assert lobby_counts(level, mode) == ((4, 3) if bots else (1, 0))
        client, client_log = launch("loopback")
        await_log(client, client_log, f"Loaded {level} / {mode}")
        await_log(client, client_log, "Joined peer 1")
        deadline = time.monotonic() + 10
        while time.monotonic() < deadline:
            host_ids = re.findall(r"Joined peer (\d+)", host_log.read_text())
            client_ids = re.findall(r"Joined peer (\d+)", client_log.read_text())
            replicas = re.findall(r"Joined peer (-\d+)", client_log.read_text())
            expected_counts = (4, 2) if bots else (2, 0)
            if (len(host_ids) == 2 and client_ids == host_ids
                    and len(replicas) == expected_counts[1] and lobby_counts(level, mode) == expected_counts):
                print(f"Hosted, discovered and joined packaged lobby. Peer IDs {host_ids}")
                return
            time.sleep(0.1)
        raise RuntimeError("Host and client rosters did not converge")
    finally:
        for process in reversed(processes):
            process.terminate()
            process.wait(timeout=10)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("binary", type=Path)
    parser.add_argument("--bots", action="store_true", help="Join a full match and replace one bot")
    parser.add_argument("--shrines", choices=["Slayer", "Oddball", "Capture the Flag"], help="Test Four Shrines in this mode")
    args = parser.parse_args()
    check(args.binary.resolve(), Path("build/qa").resolve(), args.bots,
          "Four Shrines" if args.shrines else "The Arena", args.shrines or "Death Match")
