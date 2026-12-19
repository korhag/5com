# Breakwater · The Last Ferry

A single-player Windows tactics game. Start **Breakwater.exe**, select **Deploy Squad**, and bring the case from Customs to the ferry. The game runs offline and does not require the Godot editor. The four soldiers have two action points each per turn. There is no countdown.

The opening screen shows your installed version. On a normal launch the game checks [GitHub Releases](https://github.com/korhag/5com/releases) once in the background. If a newer stable version is available, **Open GitHub** opens that release in your browser. Choose **Not Now** or press **Esc** to dismiss the offer for this session. You can play offline. Nothing is downloaded or installed automatically.

**F11** and **Settings → Fullscreen** change the same saved preference. The game remembers your display mode, window size, graphics preset, FPS display, animation speed, audio mix, mute and radio chatter across launches. These preferences live in `user://settings.cfg`, independently of your mission checkpoint.

## The harbor at dusk

Join Mina, Arda, Nora and Cem under a dock shelter. Follow them through a rain-soaked market, the customs office and the freight yard. Look for worn awnings, shattered walls and abandoned luggage in the lantern light. In **Settings**, drag the Music, Ambience, Effects and Interface sliders to balance the mix. **All Audio** mutes everything without changing your levels. The original score plays alongside rain, distant machinery, surface-specific footsteps and directional action sounds.

## Awareness and radio

A faint white circle shows the selected soldier's eight-tile range. Hover a move or Sprint destination to see the dashed range from that position. Hover or select Attack for a brighter circle, or Grenade for the amber five-tile circle. Walls and sight still determine which targets are available.

A corner arrow above a target means one soldier can lean through an adjacent opening. The opening works in both directions. A defender visible only by leaning retains full cover.

Squad portraits appear below the objective for brief reports on contacts, casualties and mission progress. **Settings → Radio Chatter** cycles through Full (text and radio static), Text Only and Off. Interface volume controls the radio sound. Dialogue is written in English without recorded speech. Earlier checkpoints initialize radio history from known mission progress.

## Playing the mission

- Click a squad member or use **1–4** to inspect any living soldier. **Tab** and **Shift+Tab** cycle forward and back through soldiers who can still act, including anyone with a free interaction.
- Hover a tile to preview the route. The cyan boundary marks one point of movement. Amber marks two. Dots show available destinations. Half and full shields show cover direction. Click to commit.
- During movement or Sprint, hover a destination to see the remaining action points (AP) and projected hit percentages above visible enemies. A yellow ring and broken shield identify a flank where the angle bypasses known adjacent cover. A diamond marks an exposed enemy. Half and full shields show the protection that applies from this angle. Named arrows point toward visible contacts outside the view. **Blocked** and **Out of range** mark unavailable attacks. **Unknown** means the squad lacks enough terrain information for a reliable forecast. A final-AP move still shows the odds for comparison. The soldier will need another turn to attack.
- Unexplored ground is dark. Dim areas show the last observed state of cover. Enemy positions only appear within the squad's shared sight. Moving into a previously explored area can lead to unexpected contact.
- Hover a visible opponent or an obstacle to preview an attack. **F** selects attack mode. A right click cancels. An attack uses one point. Damaged walls, windows, fences, stalls, vehicles and crates can be cleared.
- Both teams can see and act through an adjacent opening at the end of solid cover. The **Corner** label marks this option. Continuous solid cover still blocks sight. In movement mode foreground walls fade over reachable destinations. Use **F** to select a wall directly.
- **G** selects the single-use grenade ability for 1 AP. Each squad member and one or two random enemies start with one. The highlighted cells show the effect on both teams (2 HP) and destructible cover (1 HP). A friendly-fire warning requires a second click on the same tile. Move the cursor away to disarm confirmation or right-click to cancel.
- **R** activates the selected soldier's special ability once per round. Mina can sprint nine steps for one point. Arda spends his remaining points to reserve a reaction. Nora restores up to four health within two tiles. Cem removes an obstacle within four tiles.
- Click the gold objective panel or press **C** to locate the next objective. Move onto or beside the case, then press **Space**. A fallen carrier drops it for another soldier. Stand on a highlighted ferry tile with the case and interact again to win. Both case recovery and boarding are free, even at zero AP.
- The dock crane becomes available when discovered. Spend 1 AP beside its controls to change which bay the container occupies. An occupied destination blocks the move.
- The turn ends automatically after the final animation when nobody has AP or a free action. **Enter** lets you pass early. **WASD** or a middle-button drag pans. The wheel zooms. **Q / E** rotates. **V** keeps the customs roof open. **H** opens the field guide. **Esc** pauses.
- **F5** saves between orders on your turn. **F9** loads the one local checkpoint. Earlier checkpoints load with empty grenade inventories. Start a new mission to get the new loadouts. Starting fresh leaves the old checkpoint intact until the next save. **F11** toggles fullscreen.

## Performance

The Performance preset targets 60 FPS with up to 720 vertical pixels for 3D. Balanced targets up to 900 with sun shadows, and High targets up to 1080 with 2× MSAA. The menu and markers use the window's resolution. Maximize the window or use fullscreen to benefit from the higher presets. Normal play is capped at 60 FPS.

Select **Settings → Run Benchmark** from the main menu for a ten-minute uncapped flyover with all ten animated units, changing cover, camera motion, simulated AI turns, and debris. The benchmark deliberately shows the whole map to stress the renderer. It does not affect your save. Results include frame times and the graphics device in `%APPDATA%\Godot\app_userdata\Breakwater\benchmark.json`. The checkpoint and settings are in the same folder. A correct test of the mini PC requires running the exported game on that hardware.

## Playtest ideas

See [the ranked backlog](BACKLOG.md) for 15 proposed improvements.

## Project

Use Godot 4.5.1 Standard x64 with its Compatibility renderer. Import `project.godot` and press F5. All game assets are included in the source package. No add-ons are required.

### Version history

See [CHANGELOG.md](CHANGELOG.md) for the history. After each distinct change, run `python bump_version.py "Describe the change in one sentence."` from the source folder. This increments the patch number in `project.godot` and adds a dated entry. Keep both files together in Git. Rebuilding the same code keeps the same version.

To offer an update, publish a stable release on `korhag/5com` with the matching `vMAJOR.MINOR.PATCH` tag and attach the Windows ZIP. Mark it as the latest release. A commit or Git tag alone does not trigger a prompt.

### Building the game

The deterministic rules and checkpoint data live in `sim.gd`. The controller replays actions as animations. A 32×32 visibility texture drives the fog. Static harbor surfaces are batched, and a small shared texture supplies lantern lighting. The squad cards read from a single painted portrait sheet.

The cast uses original skinned GLB models with 20 bones and two levels of detail. The game switches to the lighter meshes at wide zoom. To regenerate both sets, run `python modeling/cast.py`. To recreate the two stereo loops, run `python audio/compose.py`. Both tools use the Python standard library. The additional effects are already bundled. To regenerate them, install NumPy, SoundFile and py7zr, place the five archives named in `audio/CREDITS.txt` in a separate working directory and run `audio/prepare.py` by its absolute path from there. Reimport the project after running them. See `art/Prompts.md` in the source package for the artwork and `LICENSES.md` for credits.

To build a new Windows package, run `./build.ps1 -Godot 'path-to-godot-console.exe'` in PowerShell. If needed, supply `-Templates 'path-to-Godot_v4.5.1-stable_export_templates.tpz'` from the [matching release](https://godotengine.org/download/archive/4.5.1-stable/). The script checks that the latest changelog entry matches the project version, imports assets, runs the tests and writes versioned Windows and source archives to `dist`. Both include the changelog.

For a short diagnostic, pass `-- --benchmark=30` to the game executable. For repeatable in-engine visual checks pass `-- --capture=screens` with an existing screens folder in the working directory. The scripts in tests run with `godot --headless --script tests/<name>.gd` after import. The controller test can also capture the mission in a rendered run using `--script tests/controller_test.gd -- --pictures`.
