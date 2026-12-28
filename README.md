# HANNES Game — 0.60.0 · Early Access

**Create. Play. Own.**

HANNES Game turns a Studio terrain into an editable, playable world. It runs locally and can export an independent Godot project. This first public preview includes four game modes, customizable worlds, asset packs and independent Godot export. Survival Horror supports ordered preparation and timed transmission.

## Install

Download the packaged ZIP from [Releases](https://github.com/FrankysDevCorner/HANNES-Game/releases). For development, clone this repository as the `game/` folder inside Studio and open `project.godot` in Godot 4.8.

1. Install [HANNES Studio 1.10.0](https://github.com/FrankysDevCorner/HANNES/releases). Back up your previous Game folder and extract this ZIP inside `HANNES-Studio/`. Check that `HANNES-Studio/game/web-runtime/runtime.json` exists.
2. Start Studio with its local launcher. Open **Project → HANNES Settings → Game** and enable HANNES Game.
3. Choose a terrain output and click **Play World**. To reopen a saved world, use **Project → Open Game World…**.

## First session

Click the game to capture the mouse. Move with WASD, sprint with Shift, jump with Space and release with Esc. Start in Free Play and open the menu to change **Map Size & Height** or **Graphics**. After editing, choose **Apply** to update the current world.

| Key | Open | What you can do |
| --- | --- | --- |
| F2 | [Assets & Vegetation](docs/ASSET-PACKS.md) | Change models, adjust planting and install packs |
| F3 | [Game Modes](docs/GAME-MODE-STUDIO.md) | Set goals and rules, choose a mode atmosphere and start playing |
| F4 | [Environment](docs/WORLD-EDITING.md#environment) | Preview sky, lighting and fog |
| F5 | [Audio](docs/WORLD-EDITING.md#audio) | Set ambience, footsteps and effects or import WAV files |

## Keep your work

- **Save Project** in Studio keeps the editable terrain graph.
- **Save Game World…** downloads a `.hannesworld` file with the terrain and applied settings. Opening it starts a fresh attempt.
- **Export Godot Project…** downloads a standalone project. Extract the ZIP and open `project.godot` in Godot 4.8. Export during a mission to include that mission.

## Reference

[World editing](docs/WORLD-EDITING.md) · [File formats](docs/WORLD-FORMAT.md) · [Building and testing](docs/TESTING.md) · [MIT license](LICENSE) · [Third-party notices](hannes_assets/licenses/THIRD-PARTY-NOTICES.md)

Keep attribution for the supplied assets and follow the licenses of any content you add.
