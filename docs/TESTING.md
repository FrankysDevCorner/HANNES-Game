# Build and test HANNES Game

Run these commands from `game/`. Use Godot 4.8 stable with the Compatibility renderer, Python 3 and Node.js. The prebuilt runtime is included. Only rebuild it after changing game code or assets.

## Checks

| Command | Scope |
| --- | --- |
| `python tests/run_quality.py` | Native import, editor, gameplay and standalone regression suites |
| `node --test tests/web-runtime.test.mjs` | Browser bridge and shipped artifact checks |
| `python tools/verify_web_pack.py web-runtime/index.pck` | Load the shipped pack using native Godot and verify its exports |
| `python tools/verify_portable_projects.py web-runtime/index.pck` | Export and reopen textured terrain, Free Play and all four missions in isolation |

For an actual browser test, install the package in Studio and run `python -B tests/quality_gate.py integration` from the Studio directory with Playwright and Chromium available. Set `HANNES_GAME_ROOT` to an alternate Game directory if needed. The test starts Play World, exports a project, returns and reopens the world.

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
