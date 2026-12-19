# Breakwater changelog

Each entry records one project revision. Several revisions can ship together in a single [GitHub release](https://github.com/korhag/5com/releases).

## [0.5.6] - 2026-12-19

- Restoring a muted session now keeps music, rain and harbor playback stopped until you unmute. Muting releases all three streams and preserves their positions.

## [0.5.5] - 2026-12-19

- Fullscreen now persists whether changed in Settings or with F11. The game also restores the window size and maximized state alongside graphics, sound, radio and gameplay preferences.

## [0.5.4] - 2026-12-19

- On launch, the game checks GitHub for a newer stable release. The opening screen offers to open the release or dismiss the prompt, and offline play still works.

## [0.5.3] - 2026-12-19

- The opening screen shows the full installed game version in a high-contrast label.

## [0.5.2] - 2026-12-19

- Added a version helper and changelog. Windows builds check the version and include the history in both versioned archives.

## [0.5.1] - 2026-12-19

- Excluded build outputs, caches, local credentials and editor files from Git while keeping the source and assets needed to rebuild.

## [0.5.0] - 2026-12-14

- The Last Ferry included squad abilities, radio chatter, checkpoints and separate audio controls. This was the version in `project.godot` when this log began.
