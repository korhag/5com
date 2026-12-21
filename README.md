# Breakwater · Field Operations

A single-player tactics game for Windows and Linux. **Deploy Squad** and **Play Again** generate a new district, objective and pace. The camera starts behind Mina, Arda, Nora and Cem, facing the objective. Each soldier has two action points per round.

**Rotation** starts each session outside and mixes city districts with indoor operations. After one or two city deployments, the next operation is indoors. Choose **City** or **Indoor** on the title screen to keep that setting for new missions this session. A saved workshop rule can also set a preferred environment. **Restart Mission** keeps the current layout and resets the battle.

On city streets, look for double brass strips at open doorways. Two-storey buildings have a pair of stairs marked with gold chevrons. Stand on or beside the steps and press **Space** to ascend or descend for **1 AP**. Guards can use both stairways. Upstairs rooms contain cover and a medical kit. Floors block sight, gunfire and grenade blasts between levels. A **2F** portrait badge marks each teammate upstairs. Select a portrait or press **1–4** to follow that soldier to their floor.

| Operation | How to win |
| --- | --- |
| Recover the case | Pick up the case and gather every survivor at the marked ferry, van, lift or loading door. Press **Space** for a free group departure. |
| Clear the area | Neutralize every hostile guard. Rival fire and explosions count. If the last crew stays hidden for two rounds, check the marked search sector. |
| Disable the relays | Move beside each of two transmitters and press **Space** for 1 AP. You can finish without firing a shot. |

Clearance and sabotage finish in place. Explosions and reactions resolve before the result. At least one squad member must survive.

## Map Workshop

Press **F2** on the title screen to design a map or between squad orders to edit the paused battle. The workshop shows the full board. **Resume** or **F2** applies the edits and continues the same turn. **Close** leaves the running battle untouched. A new line of sight prompts a warning before the guards react.

- **Map** lets you paint roads, floors, water, paving and parking. Drag across two corners to draw a rectangle. Draw an accessible room or a solid warehouse block. Use Door, Wall and Window on the edge of a room. Select an object to move, copy, rotate or remove it. **R** rotates and **Delete** removes. Select a building and use Resize to set its far corner. Select a room at least 7 × 7 tiles and click **Floors** to switch between one and two storeys. Keep the gold stair tiles clear.
- **Crews** adds a group or individual guards and civilians. Click a guard to select its crew. Choose another active crew and assign the selected guard to transfer it. Choose the lookout, ally or rival status and an outgoing radio partner. Select Waypoint and click in patrol order. Select a guard in a two-storey room and choose **Move upstairs** or **Move downstairs**. Waypoints inside that building follow the selected guard’s floor. Place a point outside to send the patrol back down. Reset route clears the patrol. The four squad members always stay on the roster.
- **Mission** sets the objective and locations. A marks the case, search area or first relay. B marks the second relay. E marks a 4 × 2 departure zone. Place a ferry on the north shore. A crane includes both cargo bays.
- **Rules** adjusts future maps. Use left and right clicks to cycle values. Enter a seed, compare previews, or choose a new random seed. Save up to three presets. **Apply to new missions** persists the settings. Mission weights apply when the mission is set to Any.
- **Library** creates blank 48 × 48, 96 × 96 or 192 × 192 boards and opens saved layouts and drafts. **Deploy** starts a fresh battle on the design. While comparing previews, **Return to live edits** brings back the paused session.

Scroll to zoom and right-drag or middle-drag to pan. **Home** fits the board. **Ctrl+Z** and **Ctrl+Y** undo and redo. Red outlines flag placement conflicts. A misplaced lamp offers the nearest clear curb. **Check routes and placement** tests the current design.

### Layouts, battles and history

**Live** moves a character in this battle. **Starts** changes their next deployment. **Save layout** or **Ctrl+S** replaces the selected map by ID with its starting positions and intact props. **Draft** stores unfinished work separately. **F5** during play saves the exact current battle, including the map and combat progress. **F9** restores that snapshot independently of later layout changes.

Layouts, drafts and presets live in `user://workshop/` under the Godot user data folder. On Windows, open `%APPDATA%\Godot\app_userdata\Breakwater\workshop`. The local `edits.jsonl` file records committed edits with the map ID, seed, versions, object, changes and nearby terrain. Combat and canceled drags do not enter that history. The generator makes no automatic changes from the log.

## Install and play from source

Keep the project folder somewhere permanent. Open its `scripts` folder and run the file for your platform.

| Platform | First run | After setup |
| --- | --- | --- |
| Windows | Double-click [run-windows.cmd](scripts/run-windows.cmd). | Search for **Breakwater** in Start. |
| Omarchy | Run [run-linux.sh](scripts/run-linux.sh). | Press **Super + Space** and search for **Breakwater**. |
| Other Linux desktops | Run [run-linux.sh](scripts/run-linux.sh). | Open **Breakwater** in your applications menu. |

If Linux opens the script in a text editor, choose **Open Terminal Here** in `scripts` and run `bash ./run-linux.sh` once. Setup creates one menu entry for your account. To repair it or reconnect a moved folder, run the same script again.

Setup copies a compatible Godot 4.5.1 Standard engine or downloads and verifies it once. To supply it offline, set `BREAKWATER_GODOT` to the official executable for your system. On Windows use the x64 graphical executable. Linux supports x86-64 and ARM64 and needs Bash, standard utilities and either curl or wget plus unzip or bsdtar. Python 3 can also handle the download and extraction.

The first build can take a minute. Each later launch checks the version in `project.godot`. A newer local version builds automatically. Unchanged or older source opens the last working game. The launcher never pulls from Git or checks GitHub for game updates. You can play and rebuild offline after setup.

The opening screen shows the version you are playing. If an update fails, a warning appears and the previous working version starts. If no working version exists yet, correct the error and run setup again. Check `build.log` in the installation folder for details.

- Windows stores the engine and packs in `%LOCALAPPDATA%\Breakwater`.
- Linux uses `$XDG_DATA_HOME/breakwater`, normally `~/.local/share/breakwater`.

Game packs (`.pck`) use this private engine. For a standalone Windows package, extract the Windows ZIP and open **Breakwater.exe**. That package runs independently of the source folder.

**F11** and **Settings → Fullscreen** change the same saved preference. The game remembers your display mode, window size, graphics preset, FPS display, animation speed, audio mix, mute and radio chatter across launches. These preferences live in `user://settings.cfg`, independently of your mission checkpoint.

## A stormy night in the harbor

Join Mina, Arda, Nora and Cem under a dock shelter. Follow them through a rain-soaked market, the meeting hall and the freight yard. Rain sweeps across the lamps and a distant flash occasionally precedes the thunder. Weather leaves sight, range, movement and combat rolls unchanged.

In **Settings**, adjust **Ambience** for rain and thunder, **Effects** for gunfire and impacts, **Interface** for buttons and radio static, and **Music** for the score. **All Audio** mutes everything without changing your levels.

## Patrols and danger

Guards have thin red rings. Civilians have broken gray rings. Hover a visible person to see their role, HP and status. The radio and Overwatch icons stay visible while active.

- **Calm** guards watch a 120° arc out to seven tiles. They also see two tiles in any direction. Cover and sightlines matter at both distances.
- **Suspicious** crews keep the same sight limits while investigating noise or missing cargo. Watch the negotiators turn toward their cars. Taking the case quietly buys time until someone checks the table.
- **Alert** crews react immediately to a hit or narrow miss. A guard can witness a partner being hit up to five tiles away with clear sight. A bullet passing within one tile can alert another guard along its path until solid cover stops it. Gunfire heard farther away can prompt investigation.
- **Concealment** lasts until someone identifies a squad member. An unidentified attack sends guards toward the impact. It gives them no confirmed position to radio. Your squad and guards with a confirmed alert see up to 18 tiles.
- **First contact** gives each crew one free run to better cover when it first comes under attack or spots the squad. Surviving guards can move together up to five steps after the order, reactions and explosions finish. Guards without better cover stay put. The run costs no AP and triggers no fire, Overwatch or radio call. The camera returns to your view and normal turn order continues.
- **Radio** calls cost a lookout an activation. Stop a marked caller before their next activation or their radio partner receives the last sighting.
- **Betrayal** needs evidence. A witness who sees a rival in the direction of an unexplained hit can blame that crew. A crew that sees the actual shooter can identify the attacker. A warning precedes retaliation.

### Noise and blast risks

Dashed rings forecast noise and a faint wave marks the sound. Mina, Nora and the lookouts carry quieter weapons with a seven-tile report. Other gunshots carry 11 tiles. The crane is audible for 13 tiles, a grenade for 16 and a car or fuel drum for 20. A noise can attract an investigation without confirming a sighting. Hidden sources give a rough direction.

Throw a grenade up to **eight tiles** to a visible landing spot. Each person in the blast takes a separate **2–4 damage** roll. All hits from a single blast appear together. Light cover breaks and heavy walls take damage. A guard facing you from eight tiles away can hear the explosion while you remain concealed. Check the approach carefully, since broken cover can expose a soldier.

A missed round can strike scenery near the target. It cannot directly strike another person. A shot can ignite a car. Leave the outlined tiles before the end of your next squad turn. A second hit, a grenade or dismantling an explosive object can set it off immediately. Each car or drum explodes once for 3 damage and can ignite others. A grenade and a secondary blast can both hurt the same person. The preview uses known terrain. Fog may hide further hazards.

Bystanders walk, call out, flee and seek cover. They never trigger Overwatch or block paths. Squad-caused injuries cost 10 points and deaths cost 25, including chain reactions. Each person counts once at their worst squad-caused injury. Gang-only harm appears separately. You can still win with a lower rating.

Look for red-cross wall kits. Stand beside a charged kit and press **Space** with an injured soldier to spend 1 AP and regain up to 4 HP. Each cabinet has one charge.

## Awareness and radio

Both sides’ guns and Overwatch reach **12 tiles**. A faint white circle shows the selected soldier’s weapon range. Hover a Move or Sprint destination to see the dashed range from that position. Hover or select Attack for a brighter circle, or Grenade for the amber eight-tile circle. Walls and sight still determine which targets are available.

A corner arrow above a target means one soldier can lean through an adjacent opening. The opening works in both directions. A defender visible only by leaning retains full cover.

Squad portraits appear below the objective for brief reports on contacts, casualties and mission progress. **Settings → Radio Chatter** cycles through Full (text and radio static), Text Only and Off. Interface volume controls the radio sound. Dialogue is written in English without recorded speech. Earlier checkpoints initialize radio history from known mission progress.

## Playing the mission

- Click a squad member or use **1–4** to inspect any living soldier. **Tab** and **Shift+Tab** cycle forward and back through soldiers who can still act, including anyone with a free interaction.
- Each soldier can **move twice**. A move of up to five steps costs 1 AP (cyan). A six to ten step Dash uses both AP (amber). Hover to preview the route, then click to commit. Half and full shields show cover direction.
- **While concealed**, coral tiles mark the sight of visible guards. Move and Sprint prefer a known quiet route to the same tile at the same AP cost. Hold **Ctrl** while pointing and clicking to take the direct route. **!** marks the first known detection risk. Hidden guards can still spot you.
- During movement or Sprint, hover a destination to see the remaining action points (AP) and projected hit percentages above visible enemies. A yellow ring and broken shield identify a flank where the angle bypasses known adjacent cover. A diamond marks an exposed enemy. Half and full shields show the protection that applies from this angle. Named arrows point toward visible contacts outside the view. **Blocked** and **Out of range** mark unavailable attacks. **Unknown** means the squad lacks enough terrain information for a reliable forecast. A final-AP move still shows the odds for comparison. The soldier will need another turn to attack.
- Unexplored ground is dark. Dim areas show the last observed state of cover. Enemy positions only appear within the squad's shared sight. Moving into a previously explored area can lead to unexpected contact.
- **Shooting, throwing a grenade and choosing Overwatch each end the acting soldier’s turn.** They require at least 1 AP and use all remaining AP. Recover the case before ending that soldier’s turn. A miss or a shot at cover also ends that soldier’s turn. Canceling or previewing an order costs nothing.
- **F** selects Attack. Aim at an opponent or destructible cover. Right-click to cancel. Soldiers crouch at low cover, turn their backs to tall cover and lean through legal side openings. The **Corner** label marks this option.
- In Move or Sprint, hover the reachable floor behind an obstacle to fade it and click the route. Hold **Shift** to aim through a soldier or badge. **F** lets you target the foreground obstacle. Fading preserves the cover and sight rules.
- **G** selects the soldier’s single grenade. Check the highlighted cells for secondary explosions. Known danger to allies or civilians requires a second click on the same tile. Moving the cursor away or right-clicking cancels confirmation.
- **O** activates Overwatch on any soldier. Watchers fire in any direction at the first moving opponent within 12 tiles and a legal firing angle. The red eye on a route marks the first known risk. Hidden watchers can still surprise you. Each attempt spends a shot, including misses. Unused shots expire at the start of the watcher’s next turn. Ending the squad turn never activates Overwatch.
- **R** activates a class ability. Mina can Sprint nine steps for 1 AP. Nora restores up to four health within two tiles for 1 AP. Cem clears an obstacle within four tiles for 1 AP. Arda can use **R** or **O** for **Double Overwatch**. With both AP he guards two separate movement orders. With 1 AP he guards once. A single Sprint only triggers one of his shots.
- Click the gold objective panel or press **C** to locate the active objective. Stand on or beside the case, then press **Space** to recover it for free. A fallen carrier drops it, even on the ramp.
- Bring **every surviving soldier** onto the eight marked tiles at the exit. Check the count and missing names under the objective. Once the squad has the case and everyone is in the zone, use the group action or **Space** with any survivor selected. Departure is free. The turn stays open even if the last dash used the squad’s final AP.
- The dock crane becomes available when discovered. Spend 1 AP beside its controls to change which bay the container occupies. An occupied destination blocks the move.
- The turn ends automatically after the final animation when nobody has AP or a free action. **Enter** lets you pass early. **WASD** or a middle-button drag pans. The wheel zooms. **Q / E** rotates. **H** opens the field guide. **Esc** pauses.
- **F5** saves between orders on your turn. **F9** loads the current mission’s checkpoint. Starting fresh leaves it intact until the next save. **F11** toggles fullscreen.

### Legacy checkpoints

Older Dockside Exchange checkpoints keep their original harbor. F2 opens an editable copy of that layout. A redundant fence inside a warehouse is omitted from the editable copy. The 32 × 32 Last Ferry mission retains its original fixed layout.

### The Last Ferry

When an earlier `user://ferry.dat` exists, choose **Load The Last Ferry** on the title screen to keep playing the original 32 × 32 harbor with its officers, marks, automatic pickup alarm and **V** roof cutaway. **Deploy Squad** uses `user://exchange.dat` separately. An old checkpoint will never be converted into a new mission. This mission keeps nine-tile sight, eight-tile guns and Overwatch, five-tile throws, fixed two-damage grenades and boarding by the carrier alone.

Older checkpoints preserve positions, AP and any reserved shot. Saves from before grenades have empty inventories. For saves made before patrol alerts, carrying the case or leaving it away from its starting tile restores the alarm. An older save with the case dropped back on its exact starting tile triggers the alarm on the next pickup.

## Performance

The Performance preset targets 60 FPS with up to 720 vertical pixels for 3D. Balanced targets up to 900 with sun shadows, and High targets up to 1080 with 2× MSAA. The menu and markers use the window's resolution. Maximize the window or use fullscreen to benefit from the higher presets. Normal play is capped at 60 FPS.

Select **Settings → Run Benchmark** from the main menu for a ten-minute uncapped flyover with the exchange roster, changing cover, camera motion, simulated AI turns, and debris. The benchmark deliberately shows the whole map to stress the renderer. It does not affect your save. Results include frame times and the graphics device in `%APPDATA%\Godot\app_userdata\Breakwater\benchmark.json`. The checkpoints and settings are in the same folder. A correct test of the mini PC requires running the exported game on that hardware.

## Playtest ideas

See [the ranked backlog](BACKLOG.md) for 15 proposed improvements.

## Project

Use Godot 4.5.1 Standard x64 with its Compatibility renderer. Import `project.godot` and press F5. All game assets are included in the source package. No add-ons are required. To regenerate the five original synthesized thunder and combat layers, run `python audio/storm.py` with Python 3. The existing sound sources are listed in [audio/CREDITS.txt](audio/CREDITS.txt).

### Version history

See [CHANGELOG.md](CHANGELOG.md) for the history. After each distinct change, run `python bump_version.py "Describe the change in one sentence."` from the source folder. This increments the patch number in `project.godot` and adds a dated entry. Keep both files together in Git. Rebuilding the same code keeps the same version.

### Building the game

The launchers use Godot's pack export for the current platform. Each build imports a separate copy of the game files and checks that the new pack starts with the expected version before making it available. Keep the source directories in `launcher/launch.gd` and `package_source.py` up to date when adding assets in new folders.

Run `python tests/launcher_test.py /path/to/godot` to exercise the launcher in a temporary profile. Run `bash tests/linux_setup_test.sh` to check Linux menu registration with a simulated engine. Both tests leave your installed game alone.

The shared simulation and older checkpoint rules live in `sim.gd`. The new mission, local crew decisions, civilian routines, hazards and checkpoint format live in `exchange.gd`. The controller replays actions as animations. A mission-sized visibility texture drives fog. Static harbor surfaces are batched and share a lantern lighting texture.

The cast uses original skinned GLB models with 20 bones and two levels of detail. The game switches to the lighter meshes at wide zoom. To regenerate both sets, run `python modeling/cast.py`. To recreate the two stereo loops, run `python audio/compose.py`. Both tools use the Python standard library. The additional effects are already bundled. To regenerate them, install NumPy, SoundFile and py7zr, place the five archives named in `audio/CREDITS.txt` in a separate working directory and run `audio/prepare.py` by its absolute path from there. Reimport the project after running them. See `art/Prompts.md` in the source package for the artwork and `LICENSES.md` for credits.

To build distribution packages, make sure `python` runs Python 3 and run `./build.ps1 -Godot 'path-to-godot-console.exe'` in PowerShell. If needed, supply `-Templates 'path-to-Godot_v4.5.1-stable_export_templates.tpz'` from the [matching release](https://godotengine.org/download/archive/4.5.1-stable/). The script checks that the latest changelog entry matches the project version, imports assets, runs the tests and writes versioned Windows and source archives to `dist`. Both include the changelog. The source ZIP preserves the Linux launcher's executable permission.

For a short diagnostic, pass `-- --benchmark=30` to the game executable. For repeatable in-engine visual checks pass `-- --capture=screens` with an existing screens folder in the working directory. For rendered workshop and generated mission checks, run `tests/workshop_test.gd` and `tests/operations_test.gd` with `-- --pictures`. The scripts in tests run with `godot --headless --script tests/<name>.gd` after import. The controller test can also capture the mission in a rendered run using `--script tests/controller_test.gd -- --pictures`. The `exchange_test.gd` suite runs a quiet theft, a pier fight and a rival diversion through full-squad departure. Use `--script tests/district_test.gd -- --pictures` for both checkpoint menus, cover poses, quiet and direct paths, first contact, grenade impacts, radio calls and the ferry command.
