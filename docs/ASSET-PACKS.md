# Assets, vegetation and packs

From Free Play, press **F2** or choose **Edit World → Assets & Vegetation**. Switch the active pack in the inspector. Choose **Add…** next to the pack name to import or create a pack. Use **Asset Library** to edit the active pack or copy **Wasteland**. Wasteland is a preset using the same HANNES models. The standard pack is protected.

| What you have | What to do |
| --- | --- |
| An installed pack | Pick it from the list. Choose Apply when the preview looks right. |
| A .hannespack file | Choose Add… → Import pack… and select the file. The installation stays on this device. |
| A self-contained static .glb model | Choose Add… → Create pack… → Models → Add GLB models…. Set its size, category and mappings. Complete Pack details, then choose Install & Select. |
| A world without editable anchors or painted zones | You can still select a pack for gameplay roles. Add Asset Anchors or Vegetation in Studio to edit individual placements or zones. |

## Live preview

In **F2**, the lower-left card shows a model from the selected pack. Drag inside the card to rotate, scroll to zoom, double-click to reset the view or use **−** to collapse it. Dimensions are at scale 1. The card has its own camera.

- **Anchors**. Pick a marker and hover over a row in the model list to inspect it. Click to stage it at the marker. Without a selected anchor, the arrows cycle through examples from the pack.
- **Vegetation**. Hover over a category, density or spacing field to inspect its actual pool. Use the arrows to see each variant. Browsing leaves the random selection, seed and placement settings unchanged.
- **Asset pack**. Change the pack to see its mapped anchors, default buildings, bridges and vegetation. Direct model placements and your own structures retain their models. With fog enabled, the F2 camera reduces haze as you zoom out. Gameplay keeps the original fog.

The landscape updates after a brief pause. While it builds, you can continue editing. The preview uses MultiMesh with the existing terrain and spawn. It skips collision generation for plants. Renderer settings and collisions take effect on **Apply**. The final placement can change if the spawn moves. **Cancel** discards the world draft. Pack installation is a separate local action. The R88 example worlds and packs work without conversion.

## Matching a style

Each R88 file includes 117 static GLBs. They cover all 116 static catalog slots plus the default crate. The ten vegetation pools contain 63 models. The other 54 objects include equipment, props and the crate. Eleven mission roles reuse these props. Both animated characters are supplied by Game and have six animations each.

| Pack | Visual direction |
| --- | --- |
| [Ember Vale](examples/themes/Ember-Vale.hannespack) | Timber, moss green and warm ochre |
| [Frost Relay](examples/themes/Frost-Relay.hannespack) | Cold blues, ice spires and safety orange |
| [Deadwood](examples/themes/Deadwood.hannespack) | Hanging moss, briars, dark basalt and boarded windows |
| [Rust County](examples/themes/Rust-County.hannespack) | Dry grass, layered red rock and rusted panels |
| [Sunny Shores](examples/themes/Sunny-Shores.hannespack) | Coconut palms, dune grass and turquoise trim |
| [Signal Ridge](examples/themes/Signal-Ridge.hannespack) | Survey equipment, crystals, indigo and cyan |

**Ember Vale** is also the built-in default. **Wasteland** is a catalog preset that uses the Deadwood world design. Importing an R88 example gives you a separate editable pack. For a pack ID already installed, export a backup of any local edits before accepting a replacement. Older saved worlds keep their embedded files.

Use **F2 → Add… → Import pack…** and choose **Apply**. For a visible comparison on your own map, select base catalog assets or **Default crate**. A directly placed custom GLB stays pinned. Existing vegetation categories, density, sky, lighting and terrain remain world settings. Increase **Palms** in a zone to see more coconut palms in Sunny Shores.

In **Pack details** choose a world design for animated characters, default structures and interactive generators, switches, gates and lamps. Game provides those variants. Custom buildings and bridges are left intact. The included sample worlds also set a sky and vegetation mix. Open a sample in Studio and select **F3 → Exploration** for a generator controlling a gate and a switch controlling a lamp.

To regenerate the examples, catalog and actors locally with Python 3 and NumPy, run `python tools/build_complete_themes.py` from the Game folder. This replaces the generated files. The older generators run as intermediate steps. Running them alone writes partial examples. Run `python tests/theme_inventory.py` to check the resulting files. Generated artwork uses the project MIT license with the original Signal Ridge exceptions below.

For your own set, start in **Create pack…**. Name your visual style in **Pack details**. This optional label records a direction such as “moss, ochre, matte steel”. It does not recolor meshes. Match the silhouette, saturation, scale and level of detail of your source models.

| Purpose | Assignment in the editor | Runtime selection |
| --- | --- | --- |
| Scatter vegetation | Pick its category in Models | Random member of that exact category |
| Replace the default crate | Props → Assign to… → Default crate | One model for unassigned anchors |
| Replace a mission item | Props → Assign to… → choose a role | One static prop per role |
| Replace a specific base asset | Mappings → Anchor replacements | Replacement of that catalog ID |
| Choose an enemy | Mappings → Gameplay roles → Threat / enemy | Bundled animated actors only |

New v3 packs automatically add a newly categorized vegetation model to its matching pool if space is available. You can have several models per category. Changing a category removes incompatible assignments. **Assign to…** only fills free slots. Use **Mappings** to review and replace an existing choice.

The coverage counts track the ten vegetation categories and twelve core prop slots (crate plus eleven static roles). They count slots filled entirely by this pack, independently of how many models it contains. In **Mappings**, choose a group and enable **Show gaps** to list unfilled or mixed core slots in that group. Hover over the coverage text for a summary. **Standard** means no override, **Catalog** means an explicit built-in choice, **Pack** means only your own models, and **Mixed** means both. A partial set is valid. These counts do not judge the artwork or include pinned anchors.

## Asset Library

Open **F2 → Asset Library** in Free Play. The gallery loads twelve previews at a time. The header shows the selected pack. The gallery includes the standard crate, 118 bundled models and models from installed packs.

- Search by name, ID, category or source. Combine words such as **pine 5**, or filter by category and source. **Clear filters** restores the full list if nothing matches.
- Click a card for an isolated 3D view. Drag to rotate, scroll to zoom and choose **Reset view** to start over. Dimensions are width × height × depth in metres at scale 1. Rotating the preview leaves the anchor transform unchanged.
- Choose the destination at the bottom, then select **Use model**. Check placement in the world, adjust rotation or scale if needed and choose **Apply**. **Back** or **Esc** from the gallery returns to your existing editor draft without staging the highlighted card.
- Without an editable anchor, you can still inspect models. To place an individual model, add an Asset Anchor in Studio. For scattered vegetation, use the zone controls in **Assets & Vegetation**.

A name like **Default crate → Trashcan** follows the selected pack. The thumbnail, dimensions and source describe the actual replacement. Choose the separate **Trashcan** card to assign it directly.

## Signal Ridge

Open [Signal-Ridge.hannesworld](examples/worlds/Signal-Ridge.hannesworld) using **Project → Open Game World…** in Studio. The world opens in Free Play with the pack embedded. Choose **F3 → Signal Ridge** to start the mission. Return to Free Play before editing the pack.

To try the pack on another terrain, choose **F2 → Add… → Import pack…**, select [Signal-Ridge.hannespack](examples/themes/Signal-Ridge.hannespack) and choose **Apply**. The cargo pod fills the default crate slot. Direct placements retain their assignments when you change packs.

1. With the editable pack installed, open **F2 → Asset Library**, find the cargo pod and choose **Edit model…**.
2. Choose **Replace GLB…** and select [Power-Cell.glb](examples/signal-ridge/Power-Cell.glb) from the extracted Game folder. Inspect the new shape and choose **Use changes**.
3. Check the preview and choose **Apply**. Placements mapped to the cargo pod will use the power cell. Use **Save Game World…** to keep a portable copy.

Signal Ridge retains the three original meshes Prism, Cargo and Uplink. The sample Power Cell is an additional original model. All four are provided under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). The rest of the Game assets retain their existing licenses.

## Edit, update or remove a pack

- **Edit pack…** reopens its details, models and mappings. The pack ID stays locked. Rename the pack or model freely. **Replace GLB…** changes the selected geometry while keeping its model ID, size, category, collision, role and pool assignments. Choose **Use changes** to stage your edits. Vegetation and game roles refresh on **Apply**.
- **Import pack…** with an existing ID opens changed files for review. Review the incoming models and credits before confirming the update. Identical files are skipped. A different ID installs a separate pack.
- **Remove pack…** asks for confirmation. Removing the selected pack switches the preview to Ember Vale. Removing a model or importing a pack that drops a model resets affected direct anchors to the default slot. Their transforms survive. The dialog shows the number of affected direct anchors in this world.
- **Local pack** changes affect the local installation when you choose **Apply**. Other Studio terrains using that pack will see the updated version the next time they load. Missing models fall back to their default slots. Export a backup from the editor first if needed.
- **World copy** means the pack came from a saved world. Changes stay with that session and never overwrite a local installation. Use **Save Game World…** to keep changes, or **Export pack…** to reuse the pack. An embedded pack takes precedence over a local pack with the same ID in this world.
- **Back** returns to the previous view. **Cancel** in Assets & Vegetation discards staged updates and removals. Previously downloaded files are unchanged. During a staged pack revision, additional installations also wait for **Apply**. Otherwise new installations are immediate.

## Try a pack without installing anything

1. Open a world with an unassigned anchor. Select its numbered marker.
2. Select **Wasteland**. The default crate previews as a trashcan.
3. Search for **trashcan**. The highlighted **Default crate → Trashcan** entry follows the active pack. The separate **Trashcan** entry assigns that model directly. Changing the search alone leaves the assignment untouched.
4. Choose **Ember Vale** to restore the default mapping, or **Apply** to use the current selection. Vegetation and mission visuals update on application.

## Keeping changes

Back leaves the pack creator and restores your Asset Library search. Back again returns to the selected anchor or vegetation zone with its staged settings. Cancel or Esc asks before discarding a changed draft. Discarding the world selection leaves locally installed packs available. Up to eight custom packs can be installed alongside the bundled ones.

**Apply** updates the current world. **Save Game World…** downloads a new portable world including the selected custom pack and any packs referenced by anchor choices. **Export pack…** in the creator saves the pack separately.

## Vegetation

1. In Free Play press **F2**. If the terrain has anchors and vegetation, choose **Vegetation**. A vegetation-only world opens directly on its zone controls.
2. Select a zone. White areas in the mask show its painted coverage. Only active categories appear. **+ Add category** offers the remaining types.
3. Adjust **Density** to fill more or fewer spots. **Spacing** is the target grid distance in metres. For denser grass try 85% and 0.3 m. For widely spaced dead trees try 12 m. Related types share a placement budget. Slopes, paths and water can leave gaps.
4. Uncheck a category to remove it. Adding it back in the same editing session restores its previous density and spacing for this zone. An empty mix leaves that zone clear.
5. Choose **Apply** to rebuild the world. Use **Save Game World…** to download a copy.

**Placement** controls size variation, random rotation and seed for the zone. Turn off **Use category mix** to use a legacy forest preset. Re-enable it to restore the current draft. Worlds saved with a forest preset still open with that preset.

**Performance** contains the world-wide MultiMesh or Baked setting. With MultiMesh, set subdivisions for each category across all zones. More subdivisions can increase draw calls. **Apply & optimize performance** applies the draft and compares renderers on this device. The [world editing guide](WORLD-EDITING.md) covers dimensions and graphics.

## Build a pack in Game

1. In **Free Play**, open **Assets & Vegetation** (F2).
2. Choose **Create pack…** in **Asset Library**. For an existing .hannespack file, use **Import pack…** instead.
3. Fill out the three tabs. You can use both your own static GLBs and
   compatible assets from the bundled Ember Vale catalog.

### Pack details

Enter a name, unique ID, author, license and attribution/notice. The ID is
generated from the name until you customize it. It is also the export filename.
Include all notices required by your own assets' licenses; the program does not
grant redistribution rights. Different licenses can be described in the notice.

### Models

**Add GLB models…** allows multiple self-contained GLB files in one selection.
Choose a model to see its real normalized geometry, dimensions and triangle
count. Rotate preview turns it by 45 degrees. Adjust its display name, category,
size in metres, sizing axis (longest dimension or height), and collision hint.
The preview uses the same vertex-based fitting and ground pivot as installation.
Duplicate filenames generate unique stable model IDs.

Categories are Props and the existing ten vegetation categories. Models initially
use Props, one metre along their longest dimension, and no collision. Configure
these explicitly to suit your assets. Static/trunk collision hints apply to
anchor placement; vegetation uses the established category-specific collider
and rendering rules. Removing a draft model clears its references in mappings.
Changing a category clears only mappings that become incompatible.

### Mappings

Pick a mapping group, a slot, then the desired compatible asset(s). Click
**Use selected** to assign; **Restore Original** clears the mapping for that slot.

- **Anchor replacements**: select the base catalog model (including Default
  crate), and a compatible bundled or imported model to take its place.
  Animated anchor models require bundled actors.
- **Vegetation pools**: select a category and one or more compatible models
  (Ctrl-click for multiple selections; maximum 16). **Fill vegetation** adds imported vegetation models according to their assigned
  categories, keeping any previously selected models. You can then refine
  any pool. Missing slots retain their Original assets.
- **Gameplay roles**: relay, battery, weapon, ammo, medkit, food, water, wood,
  camp (unlit signal fire), campfire (lit signal fire), survey_marker
  (Exploration station prop) require static props;
  threat uses a bundled animated zombie. Role mappings affect visuals only.

A mapping affects the selected pack, not the underlying Studio data. Existing
world density, spacing, category mix, seeds, transforms and rendering settings
continue to govern placement.

## Export or install

- **Export pack…** validates the complete draft through the regular pack
  validator, then downloads a self-contained `.hannespack` file in the browser
  or opens a native save dialog. It does not install a pack or change the world.
- **Install & Select** validates, stores and registers the pack locally, returns
  to Assets & Vegetation and stages it in the Asset pack selector. **Apply**
  is still required to rebuild the live world. Cancel discards the staged world
  selection, not the installed pack.
- Closing a dirty draft asks before discarding it. Exporting or installing marks
  that draft saved. An invalid installation or duplicate ID in the creator leaves the draft
  accessible so that you can correct it, export it or choose a new ID.

Use **Import pack…** in **Asset Library**. New packs use v3. Editing an older pack preserves its original version. Created models in standalone Godot exports
are embedded, including pack license notices. The optional CLI builder and
manifest example are still available for advanced users.

## Build a pack from a manifest

1. Copy `docs/examples/pack-manifest.json` into a working directory.
2. Place your self-contained static GLBs beside it; edit the example's model
   metadata, mappings and attribution. Do not copy the placeholder attribution
   or cite an asset license you do not have.
3. Run `python tools/build_asset_pack.py path/to/pack-manifest.json path/to/my-theme.hannespack`
   from the Game source directory. The output is a single local JSON file with
   base64 GLBs; the builder never fetches assets.
4. In the Game F2 editor select **Import pack…** in **Asset Library**, pick the file, then
   **Apply**. Installation itself persists locally even if you Cancel
   the current edit.
   Imported models appear in the existing anchor catalog (name includes pack).
5. Export Godot Project as before. Static geometry/textures are embedded;
   `ASSET-PACK-NOTICES.txt` preserves the selected custom pack's attribution and
   the notices of directly assigned custom pack models. Built-in model credits appear in HANNES-MODELS.txt. You remain responsible for redistribution rights.

No raw third-party ZIP, FBX, glTF with separately referenced files, materials
or scripts are accepted. Convert to GLB with embedded textures first.
The current version has no automatic categorizer,
cross-pack references, terrain material swap, bridge/building-pad swap, nor
arbitrary animated actor import. Existing custom Studio buildings/bridges are
untouched. To change packs, keep the same map/world and choose a different
pack. Data is saved in browser local Godot storage or native user storage;
clearing site data clears packs and preferences. Eight custom packs can be
installed in addition to the two built-in choices.

## Format

Required top-level fields are format `hannes-asset-pack`, version `3` (legacy `1` or `2`),
id (1–40 lowercase ASCII letters, digits, hyphens; unique), name,
author, license and notice. Optional fields include models, replacements, vegetation and roles. Versions 2 and 3 support an optional single-line `style` label of up to 60 characters.
Version 3 adds the optional `design` field. Choose `ember-vale` (default), `frost-relay`, `deadwood`, `rust-county`, `sunny-shores` or `signal-ridge`.
Each model: id, name, category, glb (base64, supplied by the builder),
size_m (0.05–20, default 1), size_axis (`longest` or `height`),
collision (`none`, `static`, `trunk`). Valid categories: Props, Trees,
Conifers, Dead trees, Palms, Grass, Rocks, Bushes, Flowering bushes,
Plants, Flowers. Meshes are scaled and grounded using transformed vertices.
The existing static GLB validator rejects external resources, skins, unsupported
extensions, excessive geometry and texture dimensions.

- **replacements** maps a base catalog ID (see `hannes_assets/catalog.json`),
  or `crate`, to another compatible bundled ID or `local:model-id`.
  Actor anchors can only be substituted by bundled actors. Directly selected
  imported models remain pinned when switching packs.
- **vegetation** maps a category to a nonempty array of up to 16 model
  distinct references. Versions 2 and 3 require an exact category match. For example, `Trees` means broadleaf trees, while `Palms`, `Dead trees` and `Conifers` have their own pools. Version 1 accepts related models from a shared tree, bush or plant family. Missing category entries use the original pool.
  A mapped Conifers pool also supplies the legacy forest's first model.
- **roles** accepts relay, battery, threat, weapon, ammo, medkit, food, water,
  wood, camp, campfire and survey_marker. All except threat require static props; threat
  must be one of the bundled animated actors. Missing roles fall back to
  the original Game models. 
  Game mechanics are independent of these IDs.

Limits: 12 MiB encoded file, 128 models per v3 pack (24 in v2, 16 in v1), 8 MiB total model data in the editor, 4 MiB per GLB,
50,000 triangles/model, 200,000 triangles/pack, 8 Mi pixels/pack,
2,048×2,048 texture maximum. Runtime vegetation placement budgets remain
in force. This is an early public preview; no asset store or
network service is involved.
