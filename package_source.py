"""Write a portable source ZIP, including executable Linux scripts on Windows."""
import sys
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo


ROOT = Path(__file__).resolve().parent
FOLDERS = ("actors", "art", "audio", "fonts", "harbor", "launcher", "modeling", "pieces", "scripts", "tests")
ROOT_FILES = {".gitignore", ".gitattributes", "export_presets.cfg", "bump_version.py", "package_source.py"}
ROOT_EXTENSIONS = {".gd", ".uid", ".gdshader", ".godot", ".tscn", ".svg", ".import", ".md", ".ps1"}


def source_files():
    for path in ROOT.iterdir():
        if path.is_file() and (path.name in ROOT_FILES or path.suffix in ROOT_EXTENSIONS):
            yield path
    for folder in FOLDERS:
        for path in (ROOT / folder).rglob("*"):
            if "__pycache__" in path.parts or path.suffix in {".pyc", ".log", ".tmp"}:
                continue
            if path.is_file() and path.name not in {"Thumbs.db", ".DS_Store", "Desktop.ini"}:
                yield path


def package(output):
    with ZipFile(output, "w", compression=ZIP_DEFLATED) as archive:
        for path in sorted(source_files()):
            name = path.relative_to(ROOT).as_posix()
            info = ZipInfo.from_file(path, name)
            info.create_system = 3  # Unix file modes, even when packaging on Windows.
            info.external_attr = (0o100755 if path.suffix == ".sh" else 0o100644) << 16
            archive.writestr(info, path.read_bytes(), compress_type=ZIP_DEFLATED)


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Usage: python package_source.py OUTPUT.zip")
    package(sys.argv[1])
