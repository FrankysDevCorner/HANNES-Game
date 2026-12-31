# Terrain and saved world formats

For the current GLB terrain contract see [version 2](#version-2-glb-world). For the editable archive see [Game World](#game-world).

## Compatibility

The R16 World format is unchanged. For GLB Worlds, ID-less Asset Anchors are
recognized internally as neutral; a catalog choice is a trusted Game-owned
value that is never serialized into or accepted from Studio's World JSON.
Game local preferences are keyed by terrain, world name, anchor layout and
vegetation settings. R12–R15 explicit assets retain the existing importer.

---

## Version 1 raster world

A standard single-disk ZIP (no ZIP64 or encrypted entries) contains:
- world.json, UTF-8 manifest
- terrain.f32, width × height IEEE754 little-endian Float32 values, row-major from top to bottom

Example:
```json
{
  "format": "hannes-game-world",
  "version": 1,
  "name": "My world",
  "terrain": {
    "width": 256, "height": 256,
    "size_x": 200, "size_z": 160,
    "height_scale": 40, "height_offset": -20
  },
  "spawn": [0.30, 0.50],
  "spawn_yaw": -90,
  "buildings": [
    {"center":[0.22,0.35],"width":12,"depth":10,"rotation":0}
  ],
  "bridges": [
    {"a":[0.43,0.50],"b":[0.57,0.50],"width":3.5}
  ]
}
```

All placement points are normalized [u,v] along the source raster. u increases along Godot +X; v increases along +Z. Origin is centered: x=(u−0.5)×size_x, z=(v−0.5)×size_z; y=sample×height_scale+height_offset. Units: metres. Elevations of geometry follow the same piecewise planar triangle interpolation as collision. Values within ±4 are accepted without normalization. The world format has explicit non-square footprints. Spawn yaw is Godot Y rotation in degrees; building rotation is clockwise in the source top-down image, applied as negative Godot Y rotation.

Buildings and bridges are optional arrays, each record is explicit (no interpreting a raster mask as exact footprints). Building width/depth are the maximum footprint in metres (3–40), rotation −180..180 degrees. A 5×5 sample grid checks the pad; >1 m variation or out-of-bounds pad is skipped. A bridge width is 1.5–10 m, span 3–100 m horizontally, grade ≤20°; a sampled obstruction test checks five lanes across the deck (R3). Ends are sampled on the final terrain. These are conservative local heuristic tests, not proofs of collision-free placement or reachability. The single span deck has physical guards and deck collision; no structural simulation. R3 chooses a static appearance from horizontal span: timber up to 16 m, concrete up to 40 m, steel above 40 m. This is a local presentation policy, not a new manifest field.

Default spawn is [0.5,0.5], yaw is 0, optional arrays default empty. R0 does not consume masks, PBR maps, roads, water surfaces, vegetation zones or mission roles. Future versions can extend the neutral format with explicit semantics. Older code rejects unsupported format versions. Malformed files are rejected; archives are read without path extraction or executing any user data.

Studio's original raw values are retained in the importer. Studio node data lacks the complete physical scales and aggregated object semantics required for automatic feature placement by this importer; the default physical scale is explicitly only a preview convention. Future direct Play World integration should export this neutral dataset rather than importing a .hannes editable graph.

## Version 2 GLB world

A ZIP contains `world.json` and `terrain.glb` (exactly one terrain representation, no terrain.f32). Plain GLB import uses the same default manifest without features. Example:

```json
{
  "format":"hannes-game-world",
  "version":2,
  "geometry":"glb",
  "name":"My GLB World",
  "spawn":[0.30,0.50],
  "spawn_yaw":-90,
  "buildings":[{"center":[0.22,0.35],"width":12,"depth":10,"rotation":0}],
  "bridges":[{"a":[0.43,0.50],"b":[0.57,0.50],"width":3.5}]
}
```

All feature records use the same normalized [u,v] convention and metre-based sizes as v1. The native GLB geometry supplies the actual physical dimensions and elevations; no raster resampling occurs. By default, the imported footprint is horizontally centered around X/Z=0 without rescaling or changing relative mesh transforms. R41 adds an optional Game-owned [Map Size](WORLD-EDITING.md#size-and-height) preference, not a new Studio manifest field. The physical terrain and path widths are uniformly stretched in X/Z. R42 independently stretches elevation about the lowest original terrain point and transforms absolute water levels and river depth consistently. Normalized anchor coordinates are preserved. Bounds define u and v. Terrain height at features is the topmost upward ray intersection with only the imported terrain bodies. A missing surface skips a building or anchor, steep/obstructed bridge is skipped, and spawn is searched deterministically on walkable ground. The original mesh topology is not modified. This is a conservative static-terrain subset, not a generic glTF scene importer. No claims of global navigability, optimized runtime LODs, or browser performance.

See the README for limits. Studio does not emit this version 2 package yet: use its GLB export directly for height-only geometry, or combine a GLB with explicit feature records manually. The sample GLB world ZIP is a genuine Studio-exported GLB plus authored metadata. V1 remains unchanged. R1 is an additive prototype, neither format is frozen.


## R4 optional water fields (versions 1 and 2)

```json
{
  "rivers": [
    {"points":[[0.5,0.1],[0.48,0.5],[0.55,0.9]],"width":5,"shoulder":4,"depth":0.72}
  ],
  "water_level": -16
}
```

All optional fields remain compatible with existing dry worlds; the version number and prior fields are unchanged. Points are normalized X/Z in path order, with at least two distinct consecutive points, at most 257 per path, 16 rivers and 4096 total stations. Width is the full bed width (0.002–1000 m); shoulder is the bank width on each side (0–500 m); depth is the requested visual height over the sampled bed (>0, at most 50 m, minimum 0.000001 m). The builder limits it against sampled banks on final terrain where available, clips ribbon edges to the footprint and omits unsuitable segments. water_level is an optional absolute Y coordinate in metres (−100000..100000); it creates one horizontal plane over the world footprint. Both features are visual and non-colliding. Missing fields mean no water. No basin detection, physics or navigation constraints. Older Game builds ignore these fields.


## R5 optional water bodies (versions 1 and 2)

```json
{"water_bodies":[{"level":-6.2,"rects":[[0.15,0.2,0.32,0.4]]},{"level":9.5,"rects":[[0.65,0.5,0.81,0.68]]}]}
```

Each `level` is an absolute Y elevation in metres (−100000..100000). Rectangles are normalized [minimum U, minimum V, maximum U, maximum V], all finite, within [0,1] and strictly positive in both dimensions. At most 32 bodies and 16384 rectangles total; empty bodies, reversed/outside rectangles and invalid heights are rejected. Studio generates non-overlapping rectangular runs approximating each basin on a bounded raster. Game does not derive additional lakes from the imported terrain. Each body becomes one horizontal ArrayMesh at its own Y translation, with no simulation or collision; terrain occlusion defines the visible shoreline. An explicitly enabled global water plane supersedes lower water bodies. Older Game builds ignore the optional field; absent fields import as an empty list. Scene packing and standalone project export preserve the generated meshes.

## Optional automatic vegetation (R6, version 2)

An opt-in world may include:
```json
"vegetation": {
  "seed": 2026,
  "roads": [
    {"points": [[0.22,0.0],[0.29,0.45],[0.22,1.0]], "width": 6.0, "shoulder": 2.4}
  ]
}
```

The absence of this object means no generated vegetation. It is also valid in the legacy raster format; old files without the field are unchanged. Seed must be a non-negative integer up to 2147483647. Roads must be an array of at most 32 records with at least two finite normalized `[u,v]` points per path, no consecutive duplicates, at most 8192 points across all roads, a positive metre width up to 1000, and a shoulder from 0 to 500 metres. The builder uses road and river corridors, building pad rotations, bridge footprints, lake rectangles, global water and actual spawn location as conservative clearance constraints. Spatially unsupported road data is not guessed by Studio.

Tree generation is a bounded deterministic native builder stage using the imported terrain, local slope samples, fixed initial spacing and up to 1000 candidates. Older Game builds may ignore the optional vegetation data. The independently exported project contains the resulting sector-batched meshes and static trunk colliders rather than this seed or a builder dependency. No executable content in the imported vegetation declaration is accepted.

## Optional controlled vegetation (R7)

```json
"vegetation_zones": {
  "seed": 42,
  "roads": [],
  "zones": [
    {"bounds":[0,0,1,1],"width":2,"height":2,"weights":"/wD/AA==","seed":42}
  ]
}
```

This optional field is mutually exclusive with R6 `vegetation` and uses the same validated seed and road definitions. Zones are normalized [minimum U, minimum V, maximum U, maximum V], strictly positive extent and inside [0,1]. Width and height are integers 2..256. Weights are a canonical base64 string containing exactly width × height unsigned 8-bit values, rows in increasing V and columns in increasing U. Zero forbids a tree center, 255 accepts an otherwise valid location, intermediate weights are deterministic probabilities. The example allows the left column. At most 64 zones and 1,048,576 total cells; overlaps use maximum weight. The root seed determines the distribution; the zone seed is informational. In older Games this optional field is ignored.

Game generates the same bounded candidate grid and respects all previous clearances. Coverage is sampled nearest-neighbor and controls trunk positions rather than the extent of crowns. An all-black mask still explicitly overrides automatic vegetation. Exported Godot projects contain native baked geometry and physical trunk shapes, not a dependency on this format.

## R12 Asset Placement (Game 0.11.0)

World v2 adds an optional assets array of at most 256 records, e.g.:

    {"assets":[{"id":"crate","center":[0.25,0.7],"rotation":45,"scale":1.5}]}

Allowed stable catalog IDs: crate (1 × 1 m), rock (1.6 × 1.4 m), pine (2.6 × 2.6 m crown), vehicle (2.1 × 4.4 m). Positions are normalized [u,v] over the final terrain bounding box. Rotation is the Godot Y-axis angle in degrees (-180..180; 0 faces -Z), and scale is uniform (0.25..4). All numbers must be finite. Unknown IDs and malformed or excessive lists are rejected; nothing is resolved as a file path or script. The marker is the base origin; missing ground is reported and skipped. Actual geometry and collision are packed into the played/exported scene. Automatic vegetation and safe GLB spawn use the rotated asset footprint for clearance. Explicitly placed props may overlap and are not flattened, moved or randomly filtered. Older worlds without assets remain unchanged. The Web runtime manifest advertises features:["asset-placement-v1"] so Studio will not silently send an asset world to an old runtime.

## R13 custom GLB assets (Game 0.12.0)

World ZIP v2 optionally contains a `models` array of `{id,name}` records. ID is `model-` followed by lowercase SHA-256 of the canonical base64 encoding of the exact GLB bytes. The ZIP contains one `models/<id>.glb` per declaration, no extra files. An asset's id can be a built-in ID or a declared model ID. Every declaration must be referenced, and all referenced models must be present. The importer validates IDs, byte sizes, static GLB structure, decoded geometry, and aggregate budgets independently. It preserves materials and textures and places the model at the horizontal bounds centre/lowest point, scaled and rotated by the placement record. Native static collisions and resource embedded meshes are baked into the exported scene. See README for limits. Legacy worlds without models are unchanged. Studio requires the `custom-glb-assets-v1` runtime capability.

## R14 custom Building Pad models (Game 0.13.0)

A building record may add an optional `model` field that must match an ID declared in the existing `models` pool and embedded as `models/<id>.glb`. When omitted, the default building is unchanged. The importer validates building references and counts each building model instance together with placed custom props against the shared geometry budget. Pad width and depth remain the world-space ground footprint (metres), not model dimensions. Builder chooses a uniform non-increasing fit scale and the existing rotated pad frame; no changes to terrain generation or the legacy world v2 schema. Studio requires `custom-building-models-v1` for worlds with any custom building. Older worlds without that field remain supported.

## R15 custom Bridge Anchors models (Game 0.14.0)

A bridge record may add `model` (declared model-pool ID), `axis` (optional: Auto, X or Z, default Auto) and `deck` (optional normalized finite number 0–1, fraction of local vertical bounds from bottom; omit for automatic centre-deck alignment). Model is required for axis/deck settings. Existing a, b and width describe the world anchor positions and deck width; the builder fits real transformed model bounds to the 3D span and width, preserving local Y scale. The positive longitudinal axis points from a to b. The frame is pitched to the anchor grade and the selected deck is aligned to the standard deck plane. Game independently validates references, settings, geometry budgets shared with building and prop models, and nine centre surface samples. Disconnected or non-level centre decks can be skipped with an explicit placement warning. No invisible support deck is added. Studio requires the `custom-bridge-models-v1` runtime capability. Legacy bridge records without model remain unchanged.


## R16 neutral asset anchors

For newly authored Studio data, each `assets` entry contains only `center` (normalized x/y), `rotation` (degrees) and `scale` (0.25–4). A missing `id` means unassigned; Game currently resolves this to its internal default crate. Explicit legacy IDs and model references remain accepted and validated. No schema/protocol-version bump is needed; Studio requires the advertised `asset-anchors-v1` capability before transferring such worlds. This deliberately does not define Game-side model selection persistence yet.


## R18 Game-local editor

The World ZIP contract is unchanged. Neutral anchor positions continue to come
from Studio. Game-local choices may override rotation (−180 to 180 degrees)
and uniform scale (0.25 to 4), using the existing world signature. These
overrides are stored only in Game preferences and the applied standalone
Godot scene, not written to the incoming World ZIP. Explicit legacy placements
and user-supplied custom GLB placements are not changed by the editor.


## R19 category mix (Game-local)

World ZIP v2 and the Studio R16 bridge are unchanged. Game recipes are keyed
by each exported zone index under the existing world signature:
`{seed, densities, variation, random_rotation}`. Densities are integer
percentages for the five trusted nature catalog categories. A legacy automatic
vegetation declaration exposes one virtual zone (index 0). No category,
seed override, template, or resource path from a World ZIP can activate
the Game-local recipe system. Incoming internal vegetation fields are erased.
In overlapping painted masks the strongest weight owns each candidate (first
zone breaks ties). Unconfigured owners retain the default forest profile.
The recipe is local configuration; the standalone export embeds the applied
result as static native scene assets, not a dependency on Game.


## R19.1 overlapping category recipes

The World ZIP contract and Game-local recipe schema remain unchanged.
R19.1 supersedes the global overlap ownership rule above: each category
has an independent bounded grid; maximum effective weight controls
coverage and weighted deterministic recipe selection chooses one owner
per candidate. Disjoint categories may coexist in identical masks, and
same-category overlaps are a union rather than stacked grids. Unconfigured
masks retain legacy forest where no explicit tree recipe replaces it.
Grass density uses the adaptive higher-budget grid documented in README.


## R20 refined categories and low-cover clearance

The Studio R16 protocol stays unchanged. Game-local zone recipe densities
now contain ten categories. Saved R19/R19.1 five-key recipes are migrated
on read (see README); the strict live validator rejects old/malformed
recipes. The Game catalog identifiers remain stable. Related tree, bush
and plant/flower types use a shared family grid, coverage and budget.
The legacy forest yields to any explicitly enabled overlapping tree
type. Low cover has separate path/water/terrain clearance; Studio masks
remain authoritative. The vegetation-mix-v1 capability reflects the
same Studio contract; these refinements remain Game-local.


## R21 metre spacing and exact nature grounding

The Studio R16 contract is unchanged. Game-local zone recipes add a spacing
dictionary of all ten category keys (finite target metres 0.2–50).
Prior local R19/R20 recipes receive the default R20 spacings at load;
incomplete live recipes are rejected. Related types use the finest
enabled grid target with larger spacings weighted by inverse area ratio.
The tree/bush/flower family geometry budgets are unchanged; explicitly
tighter targets can favor affordable variants. The model pivot now uses
true transformed vertices across the nature catalog. No World ZIP schema
or runtime capability changes, and mask/edge/path/water protection remains
unchanged.


## R22 terrain-aligned grass rendering

No Studio World ZIP schema changes. The Game owns the per-world local
`grass_settings` dictionary (mode instanced/baked, divisions 1/2/4).
It is not a zone recipe and is never imported as trusted World metadata.
MultiMesh batches use the normalized GLB terrain mesh AABBs and one
shared model mesh per grass variant. The exact R21 scatter placements
and budgets are preserved; other vegetation categories remain baked.
Standalone instanced exports include scripts/grass_batch.gd and the
source meshes and CPU-side transform data to recreate render buffers.


## R23 all-category terrain-aligned vegetation

Studio protocol and World ZIP schema remain unchanged. The Game owns
local `render_settings`: mode instanced/grass_only/baked plus a
`divisions` dictionary with all ten vegetation categories, each 1/2/4.
Saved R22 grass_settings migrate locally, retaining grass subdivision
and initializing other categories at 1 × 1. Both internal configuration
fields are stripped from incoming World ZIP metadata.
Conifers subdivision also controls the unconfigured default forests.
Visual batches and independent collider sectors preserve deterministic
placement and collision parity. Portable project exports now include
scripts/vegetation_batch.gd when instancing is present.



## Chunk textures

With `terrain-chunk-textures-v1`, Studio can bake PBR textures per terrain chunk. Terrain GLBs accept up to three images per declared mesh, with a minimum allowance of eight and a maximum of 768. Static custom models retain the eight-image limit. Maximum dimensions are 4096 × 4096 with a total budget of 64 Mi pixels. Local UVs and per-mesh PBR materials survive Godot export.

## Game World

The editable `.hannesworld` contains the exact Studio ZIP, applied model and placement choices, scale and height, vegetation, renderer settings, lighting, sound replacements, per-mode profiles, rules and selected mode. Mission progress, unsaved drafts, local graphics preferences, preset libraries and the source graph stay outside the file.

Version 1 ZIP with only `settings.json`, `world.zip`, `pack-<id>.hannespack`, and `sound-<slot>.wav` (slot `/` replaced by `-`). Config JSON contains `format: hannes-saved-world`, `version: 1`, SHA-256 of the original archive, pack and sound manifests, and applied configuration. Every referenced pack is embedded as its original validated JSON and GLB payloads, with attribution/license metadata unchanged. Only the required packs are embedded. Do not redistribute third-party assets without rights. The source archive is retained in memory for saving; no ongoing per-frame work is added.

Maximum 200 MiB for saved world transport and total ZIP expanded data; original world uses its existing 128 MiB transport/import and nested limits; settings up to 1 MiB, packs and WAVs retain their original per-file/aggregate limits. Empty, unknown, duplicate and oversized entries, unknown schema versions, bad hashes, malformed configuration and unsupported source archives fail closed. No archive paths are extracted, no scripts/resources loaded from saved files. Numeric settings are restored through existing validators, with integer normalization where JSON lacks integer types. Colors travel as numeric RGBA values. Embedded packs are loaded in a new in-memory catalog; same-ID embedded content wins over local content for that loaded world. Local caches do not override the archive and per-world cache writes after loading use a separate identity. Loading into a running game is transactional up to world construction; if a valid saved mission cannot be planned, the new world opens in Free Play with an explicit placement warning. The current Studio graph is never modified. Missing local sound replacements must be resolved (apply Audio) before saving.

### Signal Ridge settings

R74 adds mode 5 with the `ridge` rules profile. Older four-profile worlds gain defaults on load. The first four mode IDs keep their meanings. Mode 5 requires an explicit profile. Worlds using the optional shuttle require R75 or later. Each station requires one `power:uplinks_N` step in custom sequences. The anchors use `veins_N`, `uplinks_N` and `drones_N` with indices starting at one. Cells, suit damage and patrol progress reset on load.

R75 accepts optional `rules.ridge.rescue_seconds` values of 5, 10, 15, 20 or 30. Omit the field for the original ending. When enabled, `rules.ridge.anchors.extraction` may hold a normalized pickup position. The planner uses the player start when no pin is present. The pickup follows the configured sequence and leaves its step budget unchanged. The countdown resets on reload.

### Survival Horror settings

The optional keys in `rules.horror` are `require_fuse`, `link_antenna`, `antenna_first`, `hold_seconds` and `finish_at_relay`. Store enabled flags as true and omit defaults. The order flag applies only when both tasks are enabled. Store a timed transmission as 10, 20 or 30 seconds. Missing keys retain the classic relay and extraction route. The runtime regenerates the connected placement graph on open.

## R82 World Events

An optional `events` array inside each mode profile contains 1–8 records. Each original R82 record has exactly four fields. The `trigger` is `time`, `near` or `action`. Integer `value` is elapsed active seconds (1–600), metres (1–50), or zero for an action. The `effect` is `mist`, `outage`, `quiet`, `power`, `restore` or `notice`. Single-line `text` has up to 64 characters and must contain visible text for `notice`. The loader checks this data against the fixed vocabulary. No script paths or code are accepted as effects. Older worlds without events keep their existing behaviour. Use R82 or later to open worlds containing events.

## R83 Map zones

The additional trigger values `enter` and `exit` require exactly one more field, `center`. It holds two finite terrain coordinates [u, v] from 0 to 1 along X and Z. Integer `value` is the horizontal radius in metres, from 1 to 100. At generation time, the mission captures the current terrain width and depth as `zone_extent`. Every playthrough computes the zone centers from this span. A point on the circumference counts as inside. The exit rule requires an inside sample first. An editor copy creates two independent records. The loader rejects extra fields on the original R82 triggers. Use R83 or later for worlds with zones.

## R84 Interactive objects

One pair uses one event slot. Its six fields are `trigger` (generator or switch), `effect` (gate or lamp), `source` and `target` (distinct normalized [u, v] terrain points), `angle` (0 through 315 degrees in steps of 45) and an empty `text`. The loader validates these fields and the mission planner resolves both positions on the terrain. When resizing terrain, points track the terrain and object sizes stay in metres. The mission stores the resolved positions for independent Godot export. The player can activate a pair once per run within 2.5 metres with a clear line of sight. A new playthrough resets all pairs. Worlds with interactive objects require R84 or later.

## R86 Event fog

A time, action, proximity or zone rule with effect `mist` may include `"fog":{"density":24,"seconds":6}`. The only valid keys are density (integer 1–100, converted to Godot density by multiplying by 0.001) and seconds (integer 1–30). The clock advances during active simulation. Without this field, retain the original two-second transition to the larger of 0.085 and the initial density multiplied by 1.35. Presets are editor shortcuts. The saved rule holds the values. The object is invalid on other effects. Saved worlds containing this field or embedded v2 packs require R86 or later.

## R88 themes

Saved worlds with embedded version 3 asset packs require Game R88 or later. The outer world format is unchanged. The pack chooses a built-in world design. Standalone exports include the generated geometry, selected actors and device palette. See [Asset packs](ASSET-PACKS.md).
