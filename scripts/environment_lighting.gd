extends RefCounted
## Uses built-in Compatibility-renderer Sky, PanoramaSkyMaterial and distance
## fog. Only runtime-created, pathless ImageTextures enter portable scenes.
const Profiles=preload("res://scripts/environment_profiles.gd")
static var textures:Dictionary={}
# One directional light covers all terrain meshes. Splits depend only on
# the global scaled bounds, never on a chunk, its visibility or the player.
const SHADOW_FADE_START:=0.9
const SHADOW_MARGIN_METRES:=50.0
const MIN_SHADOW_DISTANCE:=100.0

static func shadow_distance(span:Vector3)->float:
	# Maximum separation of two terrain points, including scaled relief.
	# The margin allows for player height, nearby structures and vegetation.
	return maxf(MIN_SHADOW_DISTANCE,ceilf((span.length()+SHADOW_MARGIN_METRES)/SHADOW_FADE_START))

# Keep the first two ranges fixed in metres for close-up detail. With
# split blending the second map already contributes at 2 m. Use a 3:1
# progression on a standard 100 m square, then grow the third endpoint
# with the square root of the coverage distance on larger worlds.
const NEAR_END_METRES:=4.0
const MID_END_METRES:=12.0
const MIN_FAR_END_METRES:=36.0
const FAR_SCALE_METRES:=6.0

static func cascade_splits(distance:float)->Vector3:
	var far_end:=maxf(MIN_FAR_END_METRES,sqrt(FAR_SCALE_METRES*distance))
	return Vector3(NEAR_END_METRES,MID_END_METRES,far_end)/distance

static func apply_sun_shadows(world:Node3D,sun:DirectionalLight3D,profile:Dictionary)->void:
	var span:Vector3=world.get_meta("terrain_shadow_span",Vector3.ZERO)
	var distance:=shadow_distance(span)
	var splits:=cascade_splits(distance)
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_split_1=splits.x
	sun.directional_shadow_split_2=splits.y
	sun.directional_shadow_split_3=splits.z
	# At grazing light angles the default normal offset moves the ground
	# shadow by a different distance in each cascade. Use back faces of
	# closed casters to avoid self-shadowing without that normal offset.
	# A small depth bias remains for surfaces rendered from both sides.
	sun.shadow_reverse_cull_face=true
	sun.shadow_normal_bias=0.0
	sun.shadow_bias=0.01
	sun.directional_shadow_blend_splits=true
	sun.directional_shadow_max_distance=distance
	# Leave room toward the sun for off-screen casters. With zero depth
	# even a nearby tree behind the camera can lose branches on a wall.
	# Bound the extra range to preserve depth precision on large maps.
	sun.directional_shadow_pancake_size=64.0
	sun.directional_shadow_fade_start=SHADOW_FADE_START
	sun.shadow_enabled=profile.shadows
	# The camera far plane is also a hard upper bound for shadow coverage.
	var eyes:=world.get_node_or_null("Player/Eyes") as Camera3D
	if eyes!=null:
		eyes.far=maxf(1500.0,distance)

static func panorama(id: String) -> ImageTexture:
	if textures.has(id): return textures[id]
	if id not in Profiles.SKIES or id=="clear": return null
	var source:=load("res://hannes_environment/"+id+".jpg") as Texture2D
	if source==null: return null
	var image:=source.get_image()
	if image==null or image.is_empty(): return null
	var embedded:=ImageTexture.create_from_image(image)
	textures[id]=embedded
	return embedded

static func sky_for(profile: Dictionary) -> Sky:
	var sky:=Sky.new()
	sky.radiance_size=Sky.RADIANCE_SIZE_128
	var id:String=profile.sky
	if id!="clear":
		var image:=panorama(id)
		if image!=null:
			var material:=PanoramaSkyMaterial.new()
			material.panorama=image
			sky.sky_material=material
			return sky
	var clear:=ProceduralSkyMaterial.new()
	clear.sky_top_color=profile.sky_top
	clear.sky_horizon_color=profile.sky_horizon
	sky.sky_material=clear
	return sky

static func apply(world: Node3D,profile: Dictionary) -> bool:
	if not is_instance_valid(world): return false
	var node:=world.get_node_or_null("Environment") as WorldEnvironment
	var sun:=world.get_node_or_null("Sun") as DirectionalLight3D
	if node==null or sun==null or Profiles.validated(profile)!=profile: return false
	# Replace the resource, never mutate one shared with a committed snapshot.
	var env:=Environment.new()
	env.background_mode=Environment.BG_SKY
	var sky_key:Array=[profile.sky,profile.sky_top,profile.sky_horizon]
	var old:=node.environment
	if old!=null and old.sky!=null and old.sky.get_meta("hannes_sky_key",[])==sky_key:
		env.sky=old.sky
	else:
		env.sky=sky_for(profile)
		env.sky.set_meta("hannes_sky_key",sky_key)
	env.background_energy_multiplier=profile.sky_energy
	env.sky_rotation=Vector3(0,deg_to_rad(profile.sky_rotation),0)
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=profile.ambient_color
	env.ambient_light_energy=profile.ambient_energy
	env.fog_enabled=profile.fog_enabled
	env.fog_light_color=profile.fog_color
	env.fog_density=profile.fog_density
	env.fog_sky_affect=profile.fog_sky_affect
	node.environment=env
	sun.rotation_degrees=Vector3(-profile.sun_elevation,profile.sun_azimuth,0)
	sun.light_color=profile.sun_color
	sun.light_energy=profile.sun_energy
	apply_sun_shadows(world,sun,profile)
	return true

static func horror_sky(profile: Dictionary) -> Sky:
	# A deliberately dark sky; the mode retains its fixed darkness/torch rules.
	var night:=Profiles.preset("Horror Night")
	if profile.sky in ["night","alien"]: night.sky=profile.sky
	return sky_for(night)
