# HANNES Game 0.88.0 · Early Access

**Create. Play. Own.**

Turn a HANNES Studio terrain into a playable world in your browser. Try a mission, change the scenery and take the result into Godot as an independent project. The download includes the ready-to-run browser module, source code, six original **low-poly** asset packs and six example worlds.

## Install locally

1. Extract [HANNES Studio 1.10.1](https://github.com/FrankysDevCorner/HANNES/releases). Studio 1.10.0 is also compatible.
2. Download **HANNES-Game-v0.88.0.zip** from [Game releases](https://github.com/FrankysDevCorner/HANNES-Game/releases). When upgrading, save your worlds and export edited packs first. Move your old `game` folder somewhere safe outside Studio.
3. Extract the Game ZIP inside `HANNES-Studio/`. Check for `HANNES-Studio/game/web-runtime/runtime.json`. If you see `game/game/`, move the inner folder up one level.
4. Start Studio with its local launcher. Reload the page after an update. Check **Project → HANNES Settings → Game → Enable HANNES Game**.

## Walk through your first world

In Studio, choose **Project → Open Game World…** and select [Deadwood.hannesworld](docs/examples/worlds/Deadwood.hannesworld) from the extracted folder. Click the world, walk with **WASD**, sprint with **Shift**, jump with **Space** and press **Esc** for the menu. Choose **F3 → Exploration → Apply & Play**. Approach the generator and press **E** to open the gate.

Return to Studio and open [Sunny-Shores.hannesworld](docs/examples/worlds/Sunny-Shores.hannesworld). You can recognize the same terrain under the palms. Each [example world](docs/examples/worlds) opens in Free Play with the matching pack, sky and vegetation already set.

To play your own terrain, connect a heightmap to a terrain output in Studio, select that output and click **Play World**. Use **Esc → Map Size & Height** to adjust the landscape.

## Make it yours

| Key | Editor | Try this |
| --- | --- | --- |
| F2 | [Assets & Vegetation](docs/ASSET-PACKS.md) | Hover over a model or vegetation category. Drag the preview to rotate and use the wheel to zoom. |
| F3 | [Game Modes](docs/GAME-MODE-STUDIO.md) | Try Survival Horror, Action FPS, Survival, Exploration or Signal Ridge. Link a switch to a lamp or trigger fog when the player enters an area. |
| F4 | [Environment](docs/WORLD-EDITING.md#environment) | Adjust the sky, fog and sunlight from the player’s viewpoint. |
| F5 | [Audio](docs/WORLD-EDITING.md#audio) | Set footsteps, water and ambience for the world or for one mode. |

In Free Play, choose **F2 → Add… → Import pack…** and pick one of the [six packs](docs/examples/themes). Try Ember Vale, Frost Relay, Deadwood, Rust County, Sunny Shores or Signal Ridge. Each covers 117 static model slots. **Create pack…** lets you add your own static GLBs.

Allow a moment for dense vegetation to refresh. **Apply** keeps the draft and builds collisions. **Cancel** discards the world edits. Installed packs stay on the device. Directly placed custom models keep their assignments when you switch themes. Older worlds that relied on the built-in catalog may look different.

## Keep your work

- **Save Project** in Studio keeps your editable terrain graph.
- **Save Game World…** downloads a portable `.hannesworld` with the terrain and applied settings. Opening it starts a fresh attempt.
- **Export Godot Project…** creates a standalone ZIP. Start the desired mission before exporting to include it. Extract the ZIP and open `project.godot` in Godot 4.8. Playing in Studio requires no Godot installation.

## Source and credits

[Studio repository](https://github.com/FrankysDevCorner/HANNES) · [File formats](docs/WORLD-FORMAT.md) · [Build and test](docs/TESTING.md)

See the [MIT license](LICENSE) and [model credits](templates/HANNES-MODELS.txt). The original Signal Ridge Prism, Cargo and Uplink models and the Power Cell example are [CC0](docs/ASSET-PACKS.md#signal-ridge). Keep the [Godot license](web-runtime/licenses/GODOT-LICENSE.txt), [third-party notices](web-runtime/licenses/GODOT-COPYRIGHT.txt) and applicable pack credits when redistributing. Check the licenses of any content you add.
