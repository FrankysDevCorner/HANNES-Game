# Build and test HANNES Game

Run these commands from `game/`. Use Godot 4.8 stable with the Compatibility renderer, Python 3 and Node.js. The prebuilt runtime is included. Only rebuild it after changing game code or assets.

## Checks

| Command | Scope |
| --- | --- |
| `python tests/theme_inventory.py` | All six themes, GLB headers, slot coverage, CC0 originals and twelve animated variants |
| `python tests/run_quality.py` | Native import, editor, gameplay and standalone regression suites |
| `node --test tests/web-runtime.test.mjs` | Browser bridge and shipped artifact checks |
| `python tools/verify_web_pack.py web-runtime/index.pck` | Load the shipped pack using native Godot and verify its exports |
| `python tools/verify_portable_projects.py web-runtime/index.pck` | Export and reopen textured terrain, Free Play and the four original missions in isolation |

For an actual browser test, install the package in Studio and run `python -B tests/quality_gate.py integration` from the Studio directory with Playwright and Chromium available. Set `HANNES_GAME_ROOT` to an alternate Game directory if needed. The test starts Play World, exports a project, returns and reopens the world.

The native and Web pack suites also check the Signal Ridge mission and shuttle ending in independent exports.

### Mission Designer

Run `python tests/run_chase_quality.py pck` or replace `pck` with `native`. The R80 suite adds 83 checks for both tools across five modes, including marker selection, previews, placement, undo, discard and saved positions. The R72 suite runs 78 checks covering input validation, nested drafts, editing, application, saved worlds, mission completion and resets. The four independent Godot projects repeat 37 gameplay checks, including early eliminations, paused holds, relay prerequisites, rescue timing and survey order.

In Free Play, choose **F3 → Action FPS → Mission Designer… → Try example**. Select the hold step, change the duration, then click **Replace step 2**. Verify that **Undo** restores ten seconds. Choose **Use mission → Apply & Play**, move inside the gold ring and leave it. Verify the countdown pauses. After clearing the encounter, return to the start to finish.

### Gameplay anchors

Run `python tests/run_chase_quality.py pck` for the packaged game or use `native` for source. The R71 suite checks placement, draft isolation, invalid inputs, route connections, a zombie crossing a real bridge, saved worlds and all four exports. It runs 59 checks in Game and 16 more across the independent projects.

For a manual check, open **F3 → Action FPS → Gameplay Anchors…**. Select a zombie, zoom in, place it on open ground, click the player marker and verify that the selection changes without moving either point. Zoom in and try to place the zombie within a few metres of the player on open ground. The clearance check should reject that move. Test **Undo**, **Use automatic position** and **Cancel**. Apply a valid layout, reopen the saved world and compare the starting positions after a restart.

### Spatial enemy sounds

The chase test below includes 30 checks for the R70 editor and mission and repeats 16 checks in an independent export. The tests cover the mix, replacement WAVs, cue positions, group limits, priority, pause, elimination and restart.

In a browser, press F5 in Free Play. Select **Zombie encounter** and click **Test enemy sounds**. With stereo headphones, verify left then right, centre and close right. Interrupt the sequence with **Stop test**, **Stop preview**, a volume adjustment and **Sound Library…**. Each should stop the audition. Select **Apply** and play Action FPS with Sight & Sound. Check that the warning starts before damage and that a missed attack also has a warning. A new world should still start with only the player's footsteps.

### Zombie perception and attack timing

Run `python tests/run_chase_quality.py pck` for the packaged game or replace `pck` with `native` to test local sources. The R69 suite exercises 33 checks in Game and replays 24 gameplay checks in a freshly exported Action project. It uses real collisions, the player controller, animated enemies, a saved world and the mission editor.

In Free Play select **F3 → Action FPS → Zombie behavior → Sight & Sound → Apply & Play**. Observe a distant patrol, fire once, then retreat around a solid obstacle. Confirm that a zombie investigates the noise, tracks its last sighting and eventually searches. Once a zombie is close, watch for the attack animation and **Dodge!**. Try staying put on the first attempt and stepping sideways on the next. Press **T** and confirm that all patrols restart. Switch back to **Classic** to check immediate pursuit.

### Asset Library

The native and packaged quality suites run the R73 pack update test. For a focused run, create an empty temporary folder outside the project and run `godot --headless --path . --script tests/pack_changes_smoke.gd -- fixtures /absolute/path/to/empty-folder`. Its 28 checks cover stable IDs, replacements, stale cache prevention, removal, conflict handling, rollback, attribution and saved copies. Use a fresh folder each time.

For a visual check, follow the [Signal Ridge walkthrough](ASSET-PACKS.md#signal-ridge). Cancel the first replacement and confirm the pod remains. Repeat, apply, save and reopen the world. Verify the cell at the spawn and the ammo pickup in Action FPS.

The R89 native and Web PCK suites run 25 checks for model inspection, variant browsing, landscape changes, cancellation and draft isolation. To test a full R88 example separately, supply an empty scratch directory and Deadwood as an extra argument. The fourth argument activates the 29-check scenario, including preview and committed vegetation counts, fog, default structures, and standalone export.

```sh
godot --headless --path . --editor --import --quit
godot --headless --path . --script tests/asset_preview_smoke.gd -- fixtures docs/examples/themes /absolute/path/to/scratch /absolute/path/to/Deadwood.hannesworld
```

Run `godot --headless --path . --script tests/asset_workflow_smoke.gd -- fixtures`. The 55 checks cover the gallery, filters, preview controls, anchor drafts, mapped and imported models, compact layout, browse-only mode and pack transactions.

In a browser, open a world with several anchors. Press F2 and select **Asset Library**. Search for **Pine Tree 5**, rotate and zoom the model and select an anchor. Choose **Use model**, check the world preview and choose **Apply**. Export the Godot project and open it separately. Confirm that the pine appears on the chosen anchor and that the other anchors are unchanged.

### Sun shadows

Run `godot --headless --path . --script tests/terrain_shadows_smoke.gd -- fixtures/studio-neutral-anchors.zip` from the Game folder. The 42 checks include 1×1 to 16×16 Studio GLBs, coverage of the scaled terrain, blended shadow ranges and shadow bias on small and large maps, save/load and the directional shadow filter in both Game and standalone export.

For a visual comparison keep the render scale, shadow atlas, time of day and player position fixed. At Golden Hour, look at a thin branch casting a shadow on a pale wall from 6 m and 12 m away. Stand 2 m from the wall. Compare the same thin branch at 3.9 m, 4 m and 4.1 m before returning to 2 m. Turn 30 degrees each way without moving. Check that the silhouettes of objects 8 to 24 m behind the camera stay visible. Check a long shadow that reaches across a tile border at low sun, turn away from the caster while watching the receiving ground, then walk through the 4 m and 12 m cascade boundaries. At a fixed atlas size, compare a slanted shadow and the centre of a horizontal bar shadow on the ground. Place a 15 cm thick bar 85 cm above the ground at a 12 degree sun elevation. Measure its shadow about 4 m downsun while walking and turning across the 4 m and 12 m splits. Include a closed model and a single-sided mesh. Check that the shadow stays attached and look for changes in sharpness as each range switches. Check the same view at 1×1, 8×8 and 16×16. Measure frame pacing on the target GPU.

### Focused horror test

Create an empty output folder. Run this from Game with an absolute output path.

```sh
godot --headless --path . --script tests/horror_route_smoke.gd -- fixtures/studio-controlled-vegetation.zip /absolute/output/folder
```

The test checks all 40 combinations through JSON and exercises specific routes through editor, save, reload, restart, victory and loss. It creates `route.zip` and `antenna.zip`. Run each exported project in its own folder. The two regression gates also check their scripts and starting state.

## Rebuild the Web runtime

- `python tools/repack_web.py` uses the matching Godot 4.8.stable.official.6b1d9928d shell. It rebuilds the PCK and updates the manifest, bridge and HTML byte count.
- `python tools/build_web.py` performs a full build with matching export templates.
- Keep gameplay scripts and the copies in `templates/` byte-identical. An independent export uses the template copies. Run the pack and browser checks after rebuilding.

Studio serves the allowlisted files in `web-runtime/` over the same origin. Keep the manifest protocol `hannes-web-play-v2` and world format 2 compatible. A successful headless run establishes functional behaviour. Check frame pacing, lighting, pointer capture and audio on the intended browser and hardware.

## Signal Ridge

Run `godot --headless --path . --script tests/ridge_smoke.gd -- fixtures/studio-neutral-anchors.zip /absolute/path/to/empty-folder`. The test exercises F3, anchors, the mission example, save and reload, mining, EMP, drones, win and loss, replay and the peaceful variant. Unpack the generated `ridge.zip` and run `godot --headless --path /path/to/unpacked-project --script /absolute/path/to/tests/ridge_smoke.gd -- standalone` to verify the independent mission.

For the optional shuttle, use `tests/shuttle_smoke.gd` with the same arguments and a fresh output folder. The 46 app checks cover the ending selector, saved rules, placement, ordering, countdown, drone pressure, EMP, success, failure and retry. Repeat in the extracted `shuttle.zip` with the standalone argument for 18 checks. The R75 companion world uses the automatic pickup and no custom sequence.
