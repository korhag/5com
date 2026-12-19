# Breakwater version history

After each distinct project change, run `python bump_version.py "Describe the change in one sentence."` from the project root. Record each change separately, including fixes and maintenance. Keep all earlier entries in `CHANGELOG.md`.

Use the version in `project.godot` for the game, update checks and packages. Verify that it matches the newest changelog entry. Rebuilding unchanged files keeps the same version. Checkpoint format versions are independent.
