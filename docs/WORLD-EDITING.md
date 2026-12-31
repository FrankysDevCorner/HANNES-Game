# Edit a world

Press Esc in Free Play. Select **Map Size & Height** directly or expand **Edit World** for **Assets & Vegetation**, **Environment** and **Audio**. In the editor, change a setting and choose **Apply**. A star in Game Modes marks each edited tab. Cancel or Esc asks before discarding a changed draft. If a number field still has focus, press Enter to finish editing. Save a Game World before leaving to keep a portable copy.

## Size and height

Choose **Map Size & Height**. The panel shows the imported dimensions and the projected result. **Longest side** scales the footprint proportionally up to 1000 m. A 120 × 80 m import becomes 240 × 160 m at a longest side of 240 m. The original size is the minimum.

**Height relative to import** adjusts relief independently. A 40 m height difference becomes 60 m at 150%. The range is 25–1000%, with total relief capped at 1000 m. Game treats the Studio export as 100%. Scaling applies to GLB terrain and preserves normalized placement positions. **Reset to imported size and height** restores both values on Apply.

Changing the footprint also changes the area available for [vegetation](ASSET-PACKS.md#vegetation). Check zone coverage after enlarging a map. Static collision follows the resized terrain.

## Environment

Choose **Edit World → Environment** or press F4. Pick a preset, then adjust the sky, sun, ambient light and fog. Drag with the left mouse button to orbit, middle or right to pan and the wheel to zoom. **Player View** returns to the player camera. Time-of-day choices set a fixed look.

The F4 header counts the modes that follow world lighting. Hover over the count to see the list. In **F3 → Game Modes**, check the Atmosphere heading.

- **World lighting** follows future changes made in F4.
- **Horror default** uses dark lighting. Survival Horror can also use world lighting.
- **Mode only** keeps a separate copy of the lighting.

Choose **Edit Atmosphere…** to preview a mode. To restore the link, choose **Use world lighting**. For Survival Horror, **Use Horror default** restores its dark look. **Use for mode** returns the preview to the tab. Choose **Apply** in Game Modes to keep the draft. Canceling the preview leaves other pending mode edits intact.

## Audio

Open **Edit World → Audio** or press **F5**. Under **Mix for**, select **World / Free Play** to edit the shared mix. Hover over the linked mode count to see which modes follow it. To change only one mode, select it and turn off **Use world mix**. Each edited mix gets a star. **Apply** keeps all pending mixes in this world. Named presets are saved locally.

- **Ambience** controls wind, birds, rain, insects and forest sounds.
- **Gameplay** controls footsteps, events and positional enemy sounds.
- **Water** plays throughout the world in **Background (2D)**. Choose **World water (3D)** to adjust **Hearing range** near water. Switching back to 2D preserves that distance. Without generated water, 3D water stays silent.

### Enemy sounds

1. From Free Play, press **F5**. To keep Free Play quiet, set **Mix for** to **Action FPS** and turn off **Use world mix**.
2. Select **Zombie encounter** under **Preset**. This mix includes light wind, player footsteps, game events and 3D enemy sounds. To keep your current ambience, raise **Enemies (3D)** instead.
3. Choose **Test enemy sounds**. Listen for two shuffling steps, first on the left and then the right, a snarl ahead and a close attack on the right. **Stop test** ends the sequence. Adjusting the mix or opening **Sound Library…** also stops the test.
4. Choose **Apply**. For the full set of signals, open **F3 → Action FPS** and choose **Sight & Sound**.

Nearby zombies shuffle only when they move. Their occasional growls and footsteps also work in Classic and Survival Horror. In Sight & Sound, the snarl signals a new sighting. The short rush marks an attack starting, so you can still dodge. Nearby sounds share three spatial voices. Attack warnings take priority over footsteps. Sound levels affect playback only. Muting the enemy mix does not make the player quieter to enemies.

### Custom sounds

**Sound Library…** lets you audition, replace and restore recordings. Replacements apply across modes in the current world. Mix presets store levels separately. Select Apply to keep the draft. Use recordings you may redistribute.

| WAV slots | Duration |
| --- | --- |
| Wind, woodland, water, spatial water, rain, night, unease | 0.05–30 s |
| Grass, gravel, wood and hard surfaces, three variants each | 0.05–2 s |
| Landing, shot, reload, pickup, objective and failure | 0.05–5 s |
| Enemy growl, shuffling step, spotted you and attack wind-up | 0.05–5 s |

For an attack warning, keep the replacement short with an immediate onset. The swing resolves after half a second regardless of the clip length.

Use signed 16-bit PCM RIFF/WAVE, mono or stereo, 8–48 kHz. Files may use up to 6 MiB each and 12 MiB per world. The device cache limit is 96 MiB. Ambience should loop cleanly. The importer mixes stereo footsteps, events and positional water down to mono. If cached audio is missing, restore the original or apply the built-in replacement before saving the world.

## Graphics and performance

Choose **Apply locally** to use these settings across all worlds and modes in this browser or on this device. They stay outside Game World saves and exported projects.

- **Render scale** affects 3D resolution. The interface remains at full resolution. Below 100%, the browser uses bilinear upscaling.
- **MSAA** smooths edges at a GPU cost. Try Off, 2× and 4×. **Sun shadow quality** changes shadow resolution. Choose 2048 for an initial comparison or 4096 for finer detail when your GPU has enough headroom.
- Sun shadows use four blended ranges across the entire map. All terrain chunks share a single light. Each range reserves 64 m toward the sun for objects casting shadows from outside the view. The first two ranges end at 4 m and 12 m. The third ends at 36 m on a typical 100 × 100 m map and extends farther on larger maps. The last range covers the scaled terrain, including relief. Both Game and exported projects use back faces to cast sunlight shadows with zero normal offset. Closed meshes work best. Single-sided surfaces can lose shadows from one direction and double-sided materials may show self-shadowing. Thin shadows soften with distance. Multiple ranges can increase GPU work when many chunks or vegetation batches cast shadows. Small edge changes with camera motion remain possible.
- **FPS limit** requests an upper bound. Browser display pacing can cap frame rate separately. VSync appears only on supported native displays.
- For vegetation, compare renderers with the same view and window size. Keep the tab visible during optimization. Recheck after changing map size, density or device.

## Save and export

**Apply** updates the current world. **Save Game World…** downloads a portable copy including applied rules, referenced packs and replacement sounds. Check that the download arrived before returning to Studio. **Project → Open Game World…** loads the file as a fresh attempt. Keep the Studio project separately for graph edits.

**Export Godot Project…** embeds the current world and selected mission for Godot 4.8. The browser transfer limit is 256 MiB. The exported scene contains the initial mission, terrain and referenced resources. Check third-party notices before distributing your project.
