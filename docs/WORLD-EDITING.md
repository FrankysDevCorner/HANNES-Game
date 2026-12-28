# Edit a world

Press Esc in Free Play. Select an editor, change a setting and choose **Apply**. A star in Game Modes marks each edited tab. Cancel or Esc asks before discarding a changed draft. If a number field still has focus, press Enter to finish editing. Save a Game World before leaving to keep a portable copy.

## Size and height

Choose **Map Size & Height**. The panel shows the imported dimensions and the projected result. **Longest side** scales the footprint proportionally up to 1000 m. A 120 × 80 m import becomes 240 × 160 m at a longest side of 240 m. The original size is the minimum.

**Height relative to import** adjusts relief independently. A 40 m height difference becomes 60 m at 150%. The range is 25–1000%, with total relief capped at 1000 m. Game treats the Studio export as 100%. Scaling applies to GLB terrain and preserves normalized placement positions. **Reset to imported size and height** restores both values on Apply.

Changing the footprint also changes the area available for [vegetation](ASSET-PACKS.md#vegetation). Check zone coverage after enlarging a map. Static collision follows the resized terrain.

## Environment

Open **Environment** with F4. Pick a preset, then adjust the sky, sun, ambient light and fog. Drag with the left mouse button to orbit, middle or right to pan and the wheel to zoom. **Player View** returns to the player camera. Time-of-day choices set a fixed look.

Most modes inherit the world lighting. Survival Horror applies its dark default unless you explicitly select world lighting or another profile. In **F3 → Game Modes**, use **Edit Atmosphere…** to preview a mode. **Use for mode** returns the edited preview to the tab. Apply the draft there to keep it. A saved mode profile keeps its own copy even if you later edit the named preset.

## Audio

Open **Audio** with F5. **Mix for** chooses the world or a particular mode. Disable **Use world mix** for an independent mix. Adjust ambience, footsteps, game events and 3D enemy sounds. Footsteps play as you move. Spatial water follows nearby water features. Choose a lower volume if the ambience competes with enemy cues.

**Sound Library…** lets you audition, replace and restore recordings. Replacements apply across modes in the current world. Mix presets store levels separately. Select Apply to keep the draft. Use recordings you may redistribute.

| WAV slots | Duration |
| --- | --- |
| Wind, woodland, water, spatial water, rain, night, unease | 0.05–30 s |
| Grass, gravel, wood and hard surfaces, three variants each | 0.05–2 s |
| Landing, shot, reload, pickup, objective, failure and zombie | 0.05–5 s |

Use signed 16-bit PCM RIFF/WAVE, mono or stereo, 8–48 kHz. Files may use up to 6 MiB each and 12 MiB per world. The device cache limit is 96 MiB. Ambience should loop cleanly. The importer mixes stereo footsteps, events and positional water down to mono. If cached audio is missing, restore the original or apply the built-in replacement before saving the world.

## Graphics and performance

Graphics preferences apply to this device. They stay outside Game World saves and exported projects.

- **Render scale** affects 3D resolution. The interface remains at full resolution. Below 100%, the browser uses bilinear upscaling.
- **MSAA** smooths edges at a GPU cost. Try Off, 2× and 4×. **Sun shadow quality** changes shadow resolution.
- **FPS limit** requests an upper bound. Browser display pacing can cap frame rate separately. VSync appears only on supported native displays.
- For vegetation, compare renderers with the same view and window size. Keep the tab visible during optimization. Recheck after changing map size, density or device.

## Save and export

**Apply** updates the current world. **Save Game World…** downloads a portable copy including applied rules, referenced packs and replacement sounds. Check that the download arrived before returning to Studio. **Project → Open Game World…** loads the file as a fresh attempt. Keep the Studio project separately for graph edits.

**Export Godot Project…** embeds the current world and selected mission for Godot 4.8. The browser transfer limit is 256 MiB. The exported scene contains the initial mission, terrain and referenced resources. Check third-party notices before distributing your project.
