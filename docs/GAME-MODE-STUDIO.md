# Game modes and mission settings

## Workflow

1. Start **Play World** in Studio. In Free Play, press **F3** or choose **Game Modes** from the Esc menu.
2. Select a tab to read the objective. To start immediately, choose **Play** followed by the mode name.
3. To change the lighting, pick an **Atmosphere** below the objective. For a live preview, open **Edit Atmosphere…**. Choose **Use for mode** to bring the edited preview back to this tab. The settings are still a draft.
4. Adjust mission settings as needed. Changed labels light up and a star marks each edited tab. Return a setting to its saved value to clear its highlight. **Reset this mode** restores the original defaults for this tab, including its atmosphere.
5. Choose **Apply** to save every marked tab and return to Free Play. **Apply & Play** saves the same tabs and starts the selected mission. **Cancel** or **Esc** lists the modes you would discard. **Keep editing** preserves the draft.

For example, change the lighting in Survival Horror and set the enemy count in Action FPS. Select Exploration and choose **Apply & Play**. Both edits are saved for this world and Exploration starts.

During a mission, **F3** lets you review the rules, resume, replay a finished mission, switch modes or return to Free Play. Confirm before leaving a mission. To edit rules again, return to Free Play.

Use **Export Godot project…** during a mission to create an independently playable project with its rules. See [Environment](WORLD-EDITING.md#environment) for automatic lighting and presets.

## Survival Horror

The classic mission asks you to activate the relay and return to extraction. Existing worlds keep that route. To try the longer version, enable **Find fuse** and **Link antenna**, select **Transmit for 10 s** and leave **Return to extraction** on.

| Step | In the world |
| --- | --- |
| Find fuse | Press E to open the orange cabinet. Wait for the door to swing open and press E again to take the fuse. |
| Link antenna | Approach the blue light and press E. The antenna turns towards the relay and the light turns green. |
| Activate relay | Press E at the radio after completing the enabled tasks. |
| Transmit | Stay within 5 m. The signal pauses when you move away. Aim the flashlight at the threat to hold it still. Cover blocks the beam. |
| Return to extraction | Press E inside the ring. Disable this step to win at the relay. |

**Swap order** appears when both preparation goals are enabled. The heading shows their order. The relay follows both tasks. Five possible preparation sequences, four transmission times and two endings give 40 combinations.

The arrow points to the next objective. While transmitting in range it points to the threat. F toggles the flashlight. Outside transmission, the threat moves when the flashlight is off. Walk over batteries to recharge. Default charge is 25 seconds, so plan for a recharge or increase initial charge before a 30-second transmission. R restarts the full mission.

The planner uses connected dry ground near the start. If space is tight, remove one preparation task or choose a larger dry area. The door belongs to the supply cabinet. Imported buildings keep their original geometry. Use R61 or newer to reopen a world that includes the antenna.

## Action FPS

Eliminate the zombies. Left click fires, R reloads and T restarts. Look for ammunition and medical supplies. The game checks the available ammunition before starting.

## Survival

Press E to gather food, water and wood. Use Q to eat and F to drink. Collect the required logs and press E at the signal fire. You win once the countdown has elapsed and the fire is lit. R starts over.

## Exploration

Press E near each survey station to record its name and elevation. M opens the map and journal. Click to recapture the mouse. R resets the survey. You can keep exploring after recording every station.

## Supported settings

| Mode | Setting | Default | Range |
|---|---|---:|---|
| Survival Horror | Find fuse | Off | On/off |
| Survival Horror | Link antenna | Off | On/off, swap order with fuse |
| Survival Horror | Transmission | Instant | Instant, 10, 20 or 30 s |
| Survival Horror | Return to extraction | On | On/off |
| Survival Horror | Initial flashlight charge | 25 s | 5–36 s |
| Survival Horror | Charge per battery | 22 s | 5–36 s |
| Survival Horror | Battery pickups | 3 | 1–3 |
| Survival Horror | Threat speed | 3.7 m/s | 1–6 m/s |
| Survival Horror | Target relay distance | 38 m | 15–50 m, approximate |
| Action FPS | Maximum enemies | 6 | 1–10, terrain-dependent |
| Action FPS | Hits per enemy | 2 | 1–3 |
| Action FPS | Enemy speed | 2.25 m/s | 1–4.5 m/s |
| Action FPS | Player health | 100 | 50–150 |
| Action FPS | Contact damage | 12 | 4–25 |
| Action FPS | Starting reserve | 6 | 0–24 |
| Survival | Rescue countdown | 120 s | 30–180 s |
| Survival | Food drain | 1/s | 0.4–1.4/s |
| Survival | Water drain | 1.35/s | 0.5–1.75/s |
| Survival | Wood for signal fire | 3 | 1–6 |
| Exploration | Survey stations | 4 | 2–6 |
| Exploration | Search radius multiplier | 1× | 0.5–1.5× |
| Exploration | Compass guidance | On | On/off |

All counts and meters are fictional game parameters. Rules preserve
the default gameplay contracts. Enemy limit is a maximum, the relay
distance is a target, and station spread is bounded by the local reachable
dry ground graph. Actual positions depend on the imported terrain.

A saved configuration stays available if the terrain cannot support it. Return to Free Play, reduce the affected values and try again. A new Godot export starts a fresh mission with the applied settings.
