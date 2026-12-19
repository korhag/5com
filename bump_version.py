"""Increment the game's patch number and record one change, from any OS."""
import argparse
import re
from datetime import date
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("note", help="One sentence describing the change")
    note = parser.parse_args().note.strip()
    if not note or len(note.splitlines()) != 1:
        parser.error("Please supply one non-empty line.")

    root = Path(__file__).resolve().parent
    project = root / "project.godot"
    changelog = root / "CHANGELOG.md"
    config = project.read_text(encoding="utf-8")
    history = changelog.read_text(encoding="utf-8")
    version = re.search(r'^config/version="(\d+\.\d+)\.(\d+)"$', config, re.M)
    latest = re.search(r"^## \[([^\]]+)\]", history, re.M)
    if not version or not latest or latest[1] != f"{version[1]}.{version[2]}":
        parser.error("The game version and newest changelog entry must match.")

    new = f"{version[1]}.{int(version[2]) + 1}"
    entry = f"## [{new}] - {date.today()}\n\n- {note}\n\n"
    pos = latest.start()
    changelog.write_text(history[:pos] + entry + history[pos:], encoding="utf-8", newline="\n")
    config = config[:version.start(1)] + new + config[version.end(2):]
    project.write_text(config, encoding="utf-8", newline="\n")
    print(f"Breakwater {new}")


if __name__ == "__main__":
    main()
