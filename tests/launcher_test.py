"""Exercise real imports, exports and pack selection in a disposable profile."""
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


def test_launches(engine, temp):
    home = temp / "Local install"
    source = temp / "Game source"
    home.mkdir()
    source.mkdir()
    for folder in ("actors", "art", "audio", "fonts", "harbor", "launcher", "modeling", "pieces"):
        shutil.copytree(ROOT / folder, source / folder)
    for item in ROOT.iterdir():
        if item.is_file():
            shutil.copyfile(item, source / item.name)
    shutil.copyfile(ROOT / "launcher/launch.gd", home / "launch.gd")
    (home / "source.txt").write_text(str(source), encoding="utf-8")
    original = (source / "project.godot").read_text(encoding="utf-8")
    old = next(line for line in original.splitlines() if line.startswith("config/version="))
    env = os.environ.copy()
    for name in ("APPDATA", "LOCALAPPDATA", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_DATA_HOME"):
        env[name] = str(temp / name)
        (temp / name).mkdir()

    def set_version(version):
        config = original.replace(old, f'config/version="{version}"')
        (source / "project.godot").write_text(config, encoding="utf-8")
        (source / "CHANGELOG.md").write_text(f"# Test\n\n## [{version}] - test\n", encoding="utf-8")

    def run(label, code, expected):
        cmd = [engine, "--headless", "--path", str(home), "--script", "launch.gd", "--", "--check-only"]
        result = subprocess.run(cmd, env=env, cwd=home, timeout=180, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, encoding="utf-8", errors="replace")
        if result.returncode != code or expected not in result.stdout:
            log = home / "build.log"
            if log.exists():
                lines = log.read_text(encoding="utf-8", errors="replace").splitlines()
                print("\n".join(s for s in lines if "ERROR" in s or "(exit " in s))
                print("\n".join(lines[-6:]))
            raise AssertionError(f"{label}: exit {result.returncode}\n{result.stdout}")
        print(f"PASS {label}", flush=True)

    set_version("0.9.9")
    (source / "CHANGELOG.md").write_text("wrong version", encoding="utf-8")
    run("no previous build and mismatched history", 1, "No working build")
    set_version("0.9.9")
    run("first build", 0, "0.9.9 fallback=false")
    first = next((home / "packs").glob("0.9.9-*.pck"))
    stamp = (home / "build.log").stat().st_mtime_ns
    run("unchanged project", 0, "0.9.9 fallback=false")
    assert (home / "build.log").stat().st_mtime_ns == stamp
    assert not (source / ".godot").exists()

    set_version("0.9.10")
    run("numeric upgrade", 0, "0.9.10 fallback=false")
    assert first.is_file()
    (home / "pending-interrupted").mkdir()
    (home / "pending-interrupted/candidate.pck").write_bytes(b"interrupted")
    set_version("0.9.8")
    run("interruption and older source", 0, "0.9.10 fallback=false")
    set_version("0.9.11")
    (source / "main.gd").write_text("broken game script", encoding="utf-8")
    run("broken upgrade", 2, "0.9.10 fallback=true")
    assert not list((home / "packs").glob("0.9.11-*"))
    source.rename(temp / "moved")
    run("missing project", 2, "0.9.10 fallback=true")
    next((home / "packs").glob("0.9.10-*.pck")).write_bytes(b"corrupt")
    run("damaged pack", 2, "0.9.9 fallback=true")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Usage: python tests/launcher_test.py PATH_TO_GODOT")
    with tempfile.TemporaryDirectory(prefix="Breakwater launcher ") as work:
        test_launches(shutil.which(sys.argv[1]) or str(Path(sys.argv[1]).resolve()), Path(work))
