extends RefCounted
## Device-local preferences. No terrain, material, atmosphere or world mutations.
const PATH := "user://graphics.cfg"
const SCALES := [100,85,75,67,50]
const AA := [0,2,4]
const SHADOWS := [0,1024,2048,4096]
const LIMITS := [0,30,60,90,120,144,165,240]
const VSYNC := ["default","on","off"]
var path := PATH
var applied: Dictionary = {}
var initial_vsync := DisplayServer.VSYNC_ENABLED

static func defaults() -> Dictionary:
	return {"scale":100,"msaa":0,"shadows":0,"fps":0,"vsync":"default"}

static func valid(config:Dictionary) -> bool:
	if config.size()!=defaults().size(): return false
	for key in ["scale","msaa","shadows","fps"]:
		if not config.get(key) is int: return false
	return config.scale in SCALES and config.msaa in AA and config.shadows in SHADOWS and config.fps in LIMITS and config.get("vsync") in VSYNC

static func vsync_available() -> bool:
	# The Web display loop is controlled by the browser's animation scheduling.
	return not OS.has_feature("web") and DisplayServer.get_name()!="headless"

func read() -> Dictionary:
	var file:=ConfigFile.new()
	if file.load(path)!=OK: return defaults()
	var config:=defaults()
	for key in config: config[key]=file.get_value("graphics",key,config[key])
	return config if valid(config) else defaults()

func write(config:Dictionary) -> bool:
	if not valid(config): return false
	var file:=ConfigFile.new()
	for key in config: file.set_value("graphics",key,config[key])
	return file.save(path)==OK

func initialize(viewport:Viewport) -> Dictionary:
	if vsync_available(): initial_vsync=DisplayServer.window_get_vsync_mode()
	# The unmodified project's settings are already active. Never change
	# them on startup unless an explicit local setting says to do so.
	applied=defaults()
	var config:=read()
	apply(viewport,config)
	return config

func apply(viewport:Viewport,config:Dictionary) -> bool:
	if not is_instance_valid(viewport) or not valid(config): return false
	# Use the actual root viewport's 3D buffer, not the canvas/window size.
	# HUD, input coordinates, and UI scale remain native.
	if applied.get("scale")!=config.scale:
		viewport.scaling_3d_mode=Viewport.SCALING_3D_MODE_BILINEAR
		viewport.scaling_3d_scale=float(config.scale)/100.0
	if applied.get("msaa")!=config.msaa:
		match config.msaa:
			0: viewport.msaa_3d=Viewport.MSAA_DISABLED
			2: viewport.msaa_3d=Viewport.MSAA_2X
			4: viewport.msaa_3d=Viewport.MSAA_4X
	if applied.get("shadows")!=config.shadows:
		# Atlas resolution only. Never change shadow distances, light enable
		# flags, cascade mode, biases, or the authored environment profile.
		var size:int=config.shadows if config.shadows>0 else int(ProjectSettings.get_setting_with_override("rendering/lights_and_shadows/directional_shadow/size"))
		var bits:=bool(ProjectSettings.get_setting_with_override("rendering/lights_and_shadows/directional_shadow/16_bits"))
		RenderingServer.directional_shadow_atlas_set_size(size,bits)
	if applied.get("fps")!=config.fps: Engine.max_fps=config.fps
	if vsync_available() and applied.get("vsync")!=config.vsync:
		var mode:=initial_vsync
		if config.vsync=="on": mode=DisplayServer.VSYNC_ENABLED
		if config.vsync=="off": mode=DisplayServer.VSYNC_DISABLED
		DisplayServer.window_set_vsync_mode(mode)
	applied=config.duplicate()
	return true
