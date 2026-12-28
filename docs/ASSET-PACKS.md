# Assets, vegetation and packs

From Free Play, press **F2** or choose **Assets & Vegetation**. The inspector always starts with the installed pack selector and its two actions. The world determines which editing tools appear below it.

| What you have | What to do |
| --- | --- |
| An installed pack | Pick it from the list. Choose Apply when the preview looks right. |
| A .hannespack file | Choose Import pack… and select the file. The installation stays on this device. |
| A self-contained static .glb model | Choose Create pack… → Models → Add GLB models…. Set its size, category and mappings. Complete Pack details, then choose Install & Select. |
| A world without editable anchors or painted zones | You can still select a pack for gameplay roles. Add Asset Anchors or Vegetation in Studio to edit individual placements or zones. |

## Try a pack without installing anything

1. Open a world with an unassigned anchor. Select its numbered marker.
2. Select **Wasteland**. The default crate previews as a trashcan.
3. Search for **trashcan**. The highlighted **Default crate → Trashcan** entry follows the active pack. The separate **Trashcan** entry assigns that model directly. Changing the search alone leaves the assignment untouched.
4. Choose **HANNES Standard** to restore the default mapping, or **Apply** to use the current selection. Vegetation and mission visuals update on application.

## Keeping changes

Back leaves the pack creator and restores the current editor, including your search, selected anchor and staged settings. Cancel or Esc asks before discarding a changed draft. Discarding the world selection leaves locally installed packs available. Up to four custom packs can be installed alongside the bundled ones. The current build has no removal or update action.

**Apply** updates the current world. **Save Game World…** downloads a new portable world including the selected custom pack and any packs referenced by anchor choices. **Export pack…** in the creator saves the pack separately.

## Vegetation

Choose a zone to adjust its categories, density, spacing and seed. Trees, dead trees and palms have separate pools. Ground cover and rocks follow the terrain. Paths and water reserve clearance. Physical spacing stays in metres when enlarging the terrain. Instance and triangle budgets can limit coverage.

Choose the renderer per category. Compare baked geometry and instancing on your target device. More MultiMesh subdivisions allow finer culling and can increase draw calls. Keep the camera and window size consistent during a comparison. The [world editing guide](WORLD-EDITING.md) covers dimensions and graphics.

## Build a pack in Game

1. In **Free Play**, open **Assets & Vegetation** (F2).
2. Choose **Create pack…** above the pack selector. For an existing .hannespack file, use **Import pack…** instead.
3. Fill out the three tabs. You can use both your own static GLBs and
   compatible assets from the bundled HANNES Standard catalog.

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
  (Ctrl-click for multiple selections; maximum 16). **Add categorized models
  to pools** adds imported vegetation models according to their assigned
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
  that draft saved. An invalid or duplicate installation leaves the draft
  accessible so that you can correct it, export it or choose a new ID.

Use **Import pack…** above the pack selector. A pack exported here is
compatible with the R25 file format. Created models in standalone Godot exports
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
4. In the Game F2 editor select **Import pack…** above the pack selector, pick the file, then
   **Apply**. Installation itself persists locally even if you Cancel
   the current edit.
   Imported models appear in the existing anchor catalog (name includes pack).
5. Export Godot Project as before. Static geometry/textures are embedded;
   `ASSET-PACK-NOTICES.txt` preserves the selected custom pack's attribution and
   the notices of directly assigned custom pack models. Quaternius notices
   remain where applicable. You remain responsible for redistribution rights.

No raw third-party ZIP, FBX, glTF with separately referenced files, materials
or scripts are accepted in v1. Convert to GLB with embedded textures first.
The first iteration has no automatic categorizer, pack removal/update UI,
cross-pack references, terrain material swap, bridge/building-pad swap, nor
arbitrary animated actor import. Existing custom Studio buildings/bridges are
untouched. To change packs, keep the same map/world and choose a different
pack; a new ID is needed for an updated custom pack until update support
exists. Data is saved in browser local Godot storage or native user storage;
clearing site data clears packs and preferences. Four custom packs can be
installed in addition to the two built-in choices.

## Format

Required top-level fields: format `hannes-asset-pack`, version `1`,
id (1–40 lowercase ASCII letters, digits, hyphens; unique), name,
author, license, notice. Optional models, replacements, vegetation, roles.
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
  references. Tree subcategories share a family; similar rules apply to
  bushes and plants/flowers. Missing category entries use the original pool.
  A mapped Conifers pool also supplies the legacy forest's first model.
- **roles** accepts relay, battery, threat, weapon, ammo, medkit, food, water,
  wood, camp, campfire and survey_marker. All except threat require static props; threat
  must be one of the bundled animated actors. Missing roles fall back to
  the original Game models. 
  Game mechanics are independent of these IDs.

Limits: 12 MiB encoded file, 16 models per pack, 4 MiB per GLB,
50,000 triangles/model, 200,000 triangles/pack, 8 Mi pixels/pack,
2,048×2,048 texture maximum. Runtime vegetation placement budgets remain
in force. This is an early public preview; no asset store or
network service is involved.
