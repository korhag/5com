# Breakwater · Ranked playtest ideas after v0.4

These are proposals for future builds, ordered by the benefit I expect for players. The first two address issues visible while moving through Customs and cycling the squad.

| Rank | Improvement | What to try and how to judge it |
| --- | --- | --- |
| 1 | Keep objectives clear of soldiers | The gold case diamond can cover the soldier standing beside it. Shift it away from the body and draw a fine line back to the case. Check all four camera rotations and keep the soldier selectable. |
| 2 | Keep the camera steady on Tab | Leave the view alone when the next soldier is already inside the central play area. Otherwise pan just enough to show the soldier and nearby tiles. Test a full cycle at the market crossing. |
| 3 | Save at the start of each round | Keep one rolling autosave alongside the manual checkpoint. Show both round numbers and the case carrier in the load menu so a restart cannot silently replace a good save. |
| 4 | Offer dash confirmation | A two-point move can leave no actions for an attack. Let players opt into a second click on the same tile to confirm a dash. Keep single-click movement for everyone else. |
| 5 | Make the squad cards show intent | Mark the carrier, reserved reaction, remaining grenade and free interactions with distinct symbols. Keep the face readable and make a zero-AP soldier with a free action stand out. |
| 6 | Add a round recap | Let players expand the short event log to review visible hits, misses, damage and cover changes. Keep unseen enemy actions out of the history. |
| 7 | Hold for overview | Hold a key to pull back and show known objectives and squad positions. Restore the exact previous camera when released. Retain the fog and last-seen terrain. |
| 8 | Show object durability | While targeting a window, crate or wall, show current and projected durability beside it. Use remembered information only when the object is in fog. |
| 9 | Preview the crane move | Outline the container’s current and future footprint before committing an action. Mark known obstructions while keeping unseen occupants hidden. |
| 10 | Add contextual poses | Give soldiers a distinct idle stance at a low barrier, a wall and a doorway. Disable small motions at wide zoom and check that feet stay on the selected tile. |
| 11 | Give the squad a debrief | Show who boarded, who carried the case, who went down and which class actions mattered. Keep a quick replay button on the result screen. |
| 12 | Vary optional goals | Randomly offer one side objective such as recovering an abandoned manifest in the yard. Keep the ferry route viable and avoid forcing a detour or countdown. |
| 13 | Cache unchanged previews | Reuse forecast data while the cursor stays on the same tile. Invalidate on changes to mode, selection, visibility, cover or actions. Compare idle CPU time before and after. |
| 14 | Scale distant animation and fog work | On the Performance preset, reduce distant pose updates and skip unchanged fog uploads. Check frame times and verify that visibility and close movement still update immediately. |
| 15 | Benchmark player interactions | Replay a fixed sequence of Tab, movement hovers, zooms, wall cutaways and area previews. Record slow frames alongside the existing flyover on the intended integrated GPU. |
