# Game modes and mission settings

## Workflow

1. Start **Play World** in Studio. In Free Play, press **F3** or choose **Game Modes** from the Esc menu.
2. Select a tab to see the objective or mission route and the controls on the left. To start immediately, choose **Play** followed by the mode name.
3. To change the lighting, pick an **Atmosphere** below the objective. For a live preview, open **Edit Atmosphere…**. Choose **Use for mode** to bring the edited preview back to this tab. The settings are still a draft.
4. Adjust the main settings on the right. **More settings** expands the extra rules for this tab. Choose **Fewer settings** to collapse them. A star beside the button flags pending changes inside the section. Changed labels light up and a star marks each edited tab. Return a setting to its saved value to clear its highlight. **Reset this mode** restores the original defaults for this tab, including its atmosphere, events, mission and automatic placement.
5. Choose **Apply** to save every marked tab and return to Free Play. **Apply & Play** saves the same tabs and starts the selected mission. **Cancel** or **Esc** lists the modes you would discard. **Keep editing** preserves the draft.

For example, change the lighting in Survival Horror and set the enemy count in Action FPS. Select Exploration and choose **Apply & Play**. Both edits are saved for this world and Exploration starts.

During a mission, **F3** lets you review the rules, resume, replay a finished mission, switch modes or return to Free Play. Confirm before leaving a mission. To edit the selected tab, choose **Edit** followed by its name. **End run and edit** returns to Free Play and opens that tab directly. Cancel keeps the current run paused in the chooser. Choose **Resume** to continue.

Use **Export Godot project…** during a mission to create an independently playable project with its rules. See [Environment](WORLD-EDITING.md#environment) for automatic lighting and presets.

## World Events

Press **F3**, select a mode and open **World Events…**. During a mission, the menu previews up to two events. Confirm **End run and edit** to stop the run and edit its settings, or cancel to keep your progress.

Select an event on the left to see what it does on the right. To add one, pick an example from the empty editor or select **+ New event**. Each mode can have up to eight events. **Undo removal** restores the last removed event while there is space in the draft.

### Interactive objects

1. Choose **Generator opens a gate** or **Switch turns on a lamp**. HANNES looks for clear ground near the start. The two objects are already linked.
2. Choose **Apply & Play** to save the pending changes across all mode tabs and start playing. Click the game, walk to the generator or switch and press **E** when prompted. If several pairs are present, match their numbers.
3. Restart to try again. A gate slides up and stays open. A lamp stays lit. These objects run alongside the mission and leave its objectives unchanged.

Drag the marker or name of the object you want to move. Clicking empty ground leaves both objects in place. A dashed line shows which objects belong together. **Rotate gate** turns the gate by 45 degrees. The gate stands on its own. You can walk around it in open terrain. Use the two menus to change either end of the pair. For example, a switch can also open a gate. If placement fails, move the indicated object away from water, steep ground, mission locations or other objects.

**Done** keeps your changes in the Game Modes draft. **Apply & Play** applies all edited tabs and starts the chosen mode. **Play** starts the mode when nothing has changed. Choose **Save Game World…** after applying to keep a copy on disk.

### Custom events

Choose **Fog, then a beacon  (2 events)** for an example or **Custom event…** to make your own.

1. Choose **When**. Set a delay of 1–600 seconds from mission start, a distance of 1–50 metres from a mission location, the mode’s first matching action or a [map zone](#map-zones).
2. Choose **Then**. Fog builds over two seconds and silences birds. Blackout dims ambient light, sunlight and sky. Silence birds affects the woodland channel. Restore the scene returns the original lighting and bird volume and removes the beacon. Power on beacon also restores the scene and lights a warm lamp near the trigger.
3. Enter a message of up to 64 characters. This is optional unless you choose **Message only**. A new message replaces the current one and stays for up to four seconds of play.
4. Choose **Apply & Play**. Canceling inside World Events leaves other mode edits in place. Save a Game World to keep the events in a file.

| Mode | Nearby location | Action |
| --- | --- | --- |
| Survival Horror | Relay | Activate the relay |
| Action FPS | Any ammo cache | Eliminate the first zombie |
| Survival | Camp | Light the signal fire |
| Exploration | Any survey station | Record the first station |
| Signal Ridge | Any uplink | Power the first uplink |

Events are independent and run once per playthrough. Multiple rules can share a trigger. Rules for the same action run in list order. Proximity uses the planned location, even after an item is collected. Moving a gameplay anchor also moves the corresponding trigger. Pausing stops the clock. Restart the mission to reset all effects and triggers. Action FPS uses **T** to restart. The other modes use **R**.

**Export Godot Project…** during a mission includes that mode’s rules and starts a fresh run. The exported runtime needs no editor or plug-in.

### Fog controls

Pick **Roll in fog** under **Then**. The fog controls only appear for this effect. Choose **Light** (12%), **Medium** (40%) or **Dense** (85%). Set **Density** from 1 to 100% and **Fade in** from 1 to 30 seconds. The percentage is a strength control. It does not measure visibility in metres. **Auto** restores the original adaptive target and two-second fade. Other presets keep the current fade time.

The first time field controls when an event starts. The fade controls how long it takes to reach the new density. Fog remains until another effect changes it or the mission restarts. Add a **Restore the scene** event to clear it. On a map, **Add exit** creates that event for you.

In either Lookout Valley sample, choose **F3 → Exploration → World Events (2)…**. Fog starts six seconds into play and reaches 24% six seconds later. The original lighting and visibility return after 24 seconds of play.

### Map zones

1. In Free Play, choose **F3**, a game mode, **World Events…** and **Fog when entering an area**. The map shows the terrain, roads, buildings and bridges. **S** marks the player start. Hover over the pale dots to identify mission locations.
2. Click the terrain or drag with the left mouse button to place the center. The gold circle shows the selected area. Use the wheel to zoom around the pointer, drag with the right button to pan and choose **Fit map** to reset the view. Choose a reachable area. You can place circles over water and terrain obstacles.
3. Set **Radius** to 1–100 metres. **Enter an area** runs the first time the player is inside, including at the start. **Leave an area** waits until the player has been inside, then fires on the first exit. Height changes and jumping do not count as leaving.
4. Choose the effect and optional message. For example, choose **Roll in fog**, then **Add exit**. The copy starts with the same center and radius and **Restore the scene** as its effect. Both rules count towards the eight-event limit. They are independent copies. Moving one leaves the other in place.
5. Select an area in the list to reopen its map. Choose **Apply & Play**. A restart resets the triggers.

The center follows the terrain when you resize the world. The radius stays in metres. Only the editor displays circles. Game World files keep your zones, and the Godot project includes the current mode’s triggers.

## Mission Designer

Open **F3 → Game Modes** in Free Play, choose a mode and select **Mission Designer…**. During a mission, select **Edit** for your chosen mode and confirm to end the run. The world keeps its applied settings.

1. Choose **Try example** for a playable sequence, or pick an existing step on the left. The center map shows the player start (S), other locations (rings) and the selected target (gold). For a specific zombie, it shows the initial spawn. During play the HUD tracks the moving target.
2. Change the objective, target or duration on the right. **Preview** means the list has not changed yet. Choose **After step 2**, for example, to insert after the second step, **Replace step 2** to change it, or **Keep step 2** to drop the preview. At the end of the list, choose **Add step**. In Survival Horror, **Before step** keeps the final required interaction last.
3. For an objective with a location, choose **Place target…** or **Move target…** below the map. The location is already selected in Gameplay Anchors. Click open ground and choose **Use positions** to return to the same step. A location can serve multiple steps. Moving one ammo cache moves both the arrival and hold targets that refer to it. A preview stays a preview when you come back.
4. Reorder the list with **Move up** and **Move down** or delete a step with **Remove**. **Undo** restores up to 40 previous edits. One accepted map visit counts as one edit. Missions can contain 1–12 steps. Resolve previews and any validation errors before choosing **Use mission**.
5. Choose **Use mission** to stage both steps and positions, then **Apply & Play** to save and launch. **Cancel** or **Esc** on the map returns to the designer. Cancelling the designer discards its local route and position changes and keeps earlier Game Modes edits. **Use default** restores the original mode flow and keeps your anchors. **Reset this mode** in Game Modes also resets anchors, rules and atmosphere.

### What counts as a step

- **Reach a location** when your feet are within 1.6 m of its center. The location remains available even after the corresponding pickup is gone.
- **Hold a location** for 5, 10, 15, 20 or 30 seconds. Stay within 3 m of its center. Stepping outside or pausing the game freezes the timer. The game checks the active step only.
- **Action FPS** can target one zombie or require all of them. Earlier eliminations count when the matching step becomes active. You can finish without clearing the area if you leave that step out.
- **Survival Horror** keeps the enabled fuse, antenna, relay and extraction interactions in their configured order. Add location steps before or between those actions. To change the core goals, restore the default mission first, edit the Horror settings and reopen the designer.
- **Survival** can require a specific supply, lighting the signal fire, or surviving the rescue countdown. Supplies already picked up and a lit fire count. Rescue time runs from the beginning of active play. Include both **Light the signal fire** and **Wait for rescue** if you want both conditions.
- **Signal Ridge** lets you order the uplinks and add location steps. **Try example** sends you to the first deposit and through each uplink in order. With the shuttle enabled, the pickup follows the uplinks. Otherwise, the example ends with a ten-second hold at the start.
- **Exploration** can require specific stations in any sequence you choose. Press **E** to record the active station. **M** opens the map with the target highlighted. After completing the route, you can continue exploring.

The final step determines victory. A restart resets the entire sequence. Changing a setting that would remove a required target is blocked until you edit that step. Locations come from the current layout. Use **Gameplay Anchors…** to reposition them. A pin keeps the same target identity when its location changes.

**Save Game World…** keeps the editable missions for all modes. Worlds with custom steps require R72 or newer. **Export Godot Project…** during a mission includes its resolved steps, runtime and a numbered list in the project README. In Godot, the active mode node stores the steps in its Mission dictionary under `objectives`. A saved world and a project export both start a fresh run.

## Gameplay Anchors

In Free Play, select a mode in **F3 → Game Modes**. Set counts and optional objectives first. Open **Gameplay Anchors…** under **Mission tools**.

1. Select **Player start** or another location in the list on the left, or click a numbered marker on the map. Click open ground to place the selection. Zoom in to work close to another marker. A white ring marks your selection. Gold markers are pinned, blue outlines are automatic. The small dots show the local walking network. The wheel zooms around the cursor, right-drag pans and **Fit map** restores the full view.
2. Place as many slots as you like. Moving the start recalculates automatic positions. Manual points stay in place. If a click would leave a point blocked, isolated or too close to another pin, the message below the map explains why the last valid layout was kept.
3. Choose **Use automatic position** for the selected slot or **Reset all** for this mode. **Undo** steps back through up to 40 accepted edits. **Cancel** or **Esc** leaves the parent draft intact.
4. Choose **Use anchors** to return directly to Game Modes. If you came from Mission Designer, choose **Use positions** and then **Use mission**. **Apply** saves all changed tabs for this world. **Apply & Play** also starts the selected mode. Use **Save Game World…** for an editable copy. Export the active mode to Godot for a playable project with that starting layout.

| Mode | Slots in addition to the player start |
| --- | --- |
| Survival Horror | Threat, relay, batteries, enabled fuse cabinet and antenna, optional extraction |
| Action FPS | Individual zombies, ammo caches and medkits |
| Survival | Camp, wood, food and water supplies |
| Exploration | Individual survey stations |
| Signal Ridge | Gold deposits, uplinks, drone starting positions and optional shuttle pickup |

Extraction shares the player start until you move it. The relay pin overrides the target distance. Leave room for batteries along the route. Reducing a count or disabling an objective removes the corresponding pins from the draft. A removed slot returns to automatic placement when enabled again.

The planner checks a local grid up to 17 steps in each direction around the start. Spacing ranges from 0.8 to 3 metres. A pin can be between dots if it has a clear connection. Zombies and the threat need at least 5 metres from the start. For a distant area, place the start there first. Generated timber, concrete and steel bridges can connect the banks for pinned layouts where the grid and collision checks allow a crossing. Custom bridges have no guaranteed walkable surface. Automatic-only missions retain their earlier dry-ground planner.

Pins are relative to the terrain dimensions. The game checks elevation, clearance and reachability again when starting a mission. If a change to terrain scale or assets invalidates a layout, return to Free Play and move the affected pins or reset them. Open worlds containing pins with R71 or newer. Free Play keeps its original start.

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

### Zombie behavior

**Classic** keeps the original constant pursuit and immediate contact damage. It remains the default for new worlds and for worlds created before R69.

For a chance to hide, open **F3 → Action FPS** from Free Play, choose **Sight & Sound** and select **Apply & Play**. The nearest threat readout tells you what that zombie is doing.

| Status | What to expect |
| --- | --- |
| Patrolling | The zombie walks between nearby waypoints and pauses. Approach from behind. |
| Chasing | It can see you within 22 m in a 120° forward cone. At 2.4 m or less it also checks behind itself. Solid cover blocks sight. |
| Tracking | It has lost sight of you and heads to your last known position. |
| Investigating | It heard movement or a shot. Walk away from the noise before it arrives. |
| Searching | It turns to look around for about three seconds. If it finds no new clue, it resumes patrol. |
| Dodge! | A swing takes half a second to connect. Sidestep, step back or get behind cover. |

Walking can alert zombies within 5 m, sprinting within 13 m and firing within 38 m. These are gameplay distances. Sound can travel through cover, and changing the audio volume or disabling footsteps does not affect detection. The view and hearing ranges stay the same in darkness and fog. Other zombies have their own memories. The HUD describes only the nearest one.

**T** restarts the encounter with fresh patrols. An editable world and an independent Godot export both preserve the chosen behavior and start a fresh encounter. Survival Horror keeps its flashlight and transmission rules.

## Survival

Press E to gather food, water and wood. Use Q to eat and F to drink. Collect the required logs and press E at the signal fire. You win once the countdown has elapsed and the fire is lit. R starts over.

## Signal Ridge

Activate the abandoned research uplinks. Click the world to start. Your suit carries up to four cells. Each **GOLD** deposit yields one cell when you hold **E** for 1.15 seconds within 2.35 m. Releasing the key or leaving range cancels mining. A depleted deposit regenerates after 12 seconds. The blue landscape crystals in the sample world are scenery.

Follow the bearing and distance at the upper left. Once you have enough cells, approach a numbered **UPLINK** and press **E**. A powered station turns cyan and restores up to 25 suit points. The default game accepts stations in any order. The Mission Designer can require an order and additional location steps.

Drones lock on at close range. Sprint away or take cover before the shot. Each hit costs 20 suit points. **Q** spends one cell to disable all active drones within 12 m. If no drone is in range, you keep the cell. For a quiet survey, set **Patrol drones** to zero in Free Play.

**Esc** releases the mouse and pauses the mission. **R** restarts it. Saving a Game World or exporting to Godot preserves the layout and rules. Each new session starts with a full suit and empty inventory.

### Shuttle pickup

In Free Play, open **F3 → Signal Ridge → Mission ending**. **Finish on objective** keeps the original mission. Choose **Shuttle pickup** with a hold time of 5, 10, 15, 20 or 30 seconds to add the rescue after all objectives. **Apply & Play** starts the new mission.

The pickup shares your starting position by default. To move it, choose **Gameplay Anchors… → Shuttle pickup**, click a reachable point, then choose **Use anchors**. Switching back to **Finish on objective** removes the pickup pin when applied. The Mission Designer keeps all custom steps, including any previous hold at the start.

Follow the bearing to the cyan ring. The shuttle descends while you stay within the 3.5 m radius. Leave the ring to take cover or mine a cell and the countdown pauses. Drones converge on the pickup and can still fire. A spare cell gives you one more EMP. At zero, extraction is automatic. The independent Godot project includes the shuttle and starts at the beginning of the mission.

## Exploration

Press E near each survey station to record its name and elevation. M opens the map and journal. Click to recapture the mouse. R resets the survey. You can keep exploring after recording every station.

## Supported settings

In Free Play, choose **More settings** to access these values. All other rules stay in the main view. While a mission is paused the saved rules are visible together for review.

| Mode | More settings |
|---|---|
| Survival Horror | Charge per battery, threat movement speed, target relay distance |
| Action FPS | Enemy movement speed, player health, contact damage, starting reserve ammunition |
| Survival | Food drain, water drain |
| Exploration | Search radius multiplier |
| Signal Ridge | Cells per uplink, EMP duration, drone speed |

### Defaults and limits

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
| Action FPS | Zombie behavior | Classic | Classic or Sight & Sound |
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
| Signal Ridge | Mission ending | Finish on objective | Optional shuttle pickup, 5–30 s |
| Signal Ridge | Research stations | 3 | 1–5 |
| Signal Ridge | Patrol drones | 2 | 0–4 |
| Signal Ridge | Cells per uplink | 1 | 1–3 |
| Signal Ridge | EMP duration | 7 s | 3–15 s |
| Signal Ridge | Drone speed | 2.5 m/s | 1–5 m/s |

All counts and meters are fictional game parameters. Rules preserve
the default gameplay contracts. Enemy limit is a maximum, the relay
distance is a target, and station spread is bounded by the local reachable
dry ground graph. Actual positions depend on the imported terrain.

A saved configuration stays available if the terrain cannot support it. Return to Free Play, reduce the affected values and try again. A new Godot export starts a fresh mission with the applied settings.
