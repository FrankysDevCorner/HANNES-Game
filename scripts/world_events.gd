extends RefCounted
## The editor and standalone runtime share a finite vocabulary. Only rule
## values travel in the world. The clock, effects and fired flags are per run.
const LIMIT:=8
const MAX_TEXT:=64
const PLACES:={"horror":"the relay","action":"an ammo cache","survival":"the camp","exploration":"a survey station","ridge":"an uplink"}
const ACTIONS:={"horror":"Relay activated","action":"First zombie eliminated","survival":"Signal fire lit","exploration":"First station recorded","ridge":"First uplink powered"}
const TARGETS:={"horror":"relay","action":"ammo","survival":"camp","exploration":"sites","ridge":"uplinks"}
const EFFECTS:={
	"mist":"Roll in fog",
	"outage":"Blackout",
	"quiet":"Silence birds",
	"power":"Power on beacon",
	"restore":"Restore the scene",
	"notice":"Message only"
}
const HINTS:={
	"mist":"Fog builds over the selected time. Birds fall silent.",
	"outage":"Dim the sky, sunlight and ambient light. The flashlight still works.",
	"quiet":"Mute woodland birds. Other sounds keep playing.",
	"power":"Restore light, fog and birds. Switch on a warm beacon at the event location.",
	"restore":"Return to the mission’s original lighting and birds. Remove the beacon.",
	"notice":"Show a short message without changing the environment."
}
static func make_rule(trigger:="time",effect:="mist",value:=3,text:="")->Dictionary:
	return {"trigger":trigger,"effect":effect,"value":value,"text":text}

const DEVICES:=["generator","switch"]
const OUTPUTS:=["gate","lamp"]
static func make_device(device:String,effect:String,source:Array,target:Array,angle:int)->Dictionary:
	return {"trigger":device,"effect":effect,"source":source,"target":target,"angle":angle,"text":""}

const ZONES:=["enter","exit"]
const MAX_RADIUS:=100
const FOG_PRESETS:={"Light":12,"Medium":40,"Dense":85}
const FOG_DEFAULT:={"density":85,"seconds":2}
static func valid_fog(raw:Variant)->bool:
	if not raw is Dictionary or raw.size()!=2: return false
	for key in FOG_DEFAULT:
		var v:Variant=raw.get(key)
		if not (v is int or v is float) or not is_finite(v) or v!=floorf(v) or v<1 or v>(100 if key=="density" else 30): return false
	return true

static func valid_center(uv:Variant)->bool:
	if not uv is Array or uv.size()!=2: return false
	for v in uv:
		if not (v is float or v is int) or not is_finite(v) or v<0 or v>1: return false
	return true

static func zone_point(uv:Array,size:Vector2)->Vector2:
	return (Vector2(uv[0],uv[1])-Vector2(.5,.5))*size

static func validated(raw:Variant)->Array:
	var out:=[]
	if not raw is Array or raw.size()>LIMIT: return out
	for item in raw:
		if not item is Dictionary: return []
		var trigger:Variant=item.get("trigger")
		var effect:Variant=item.get("effect")
		var value:Variant=item.get("value")
		var text:Variant=item.get("text")
		if not trigger is String: return []
		if trigger in DEVICES:
			if item.size()!=6 or not effect is String or effect not in OUTPUTS or not text is String or text!="": return []
			if not valid_center(item.get("source")) or not valid_center(item.get("target")) or item.source==item.target: return []
			var angle:Variant=item.get("angle")
			if not (angle is int or angle is float) or not is_finite(angle) or angle<0 or angle>=360 or angle!=floorf(angle) or int(angle)%45!=0: return []
			out.append(make_device(trigger,effect,[float(item.source[0]),float(item.source[1])],[float(item.target[0]),float(item.target[1])],int(angle)))
			continue
		var zone:bool=trigger in ZONES
		if not zone and trigger not in ["time","near","action"]: return []
		var fog:bool=item.has("fog")
		if fog and (effect!="mist" or not valid_fog(item.fog)): return []
		if item.size()!=(5 if zone else 4)+int(fog): return []
		if zone and not valid_center(item.get("center")): return []
		if not effect is String or not EFFECTS.has(effect): return []
		if not (value is int or value is float) or not is_finite(value) or value!=floorf(value): return []
		if trigger=="action" and value!=0: return []
		if trigger=="time" and (value<1 or value>600): return []
		if zone and (value<1 or value>MAX_RADIUS): return []
		if trigger=="near" and (value<1 or value>50): return []
		if not text is String or text.length()>MAX_TEXT: return []
		for i in text.length():
			if text.unicode_at(i)<32 or text.unicode_at(i)==127: return []
		if effect=="notice" and text.strip_edges().is_empty(): return []
		var rule:=make_rule(trigger,effect,int(value),text)
		if fog: rule.fog={"density":int(item.fog.density),"seconds":int(item.fog.seconds)}
		if zone: rule.center=[float(item.center[0]),float(item.center[1])]
		out.append(rule)
	return out

var rules:Array
var fired:Dictionary={}
var centers:Dictionary={}
var entered:Dictionary={}
var clock:=0.0
var targets:=PackedVector3Array()
var banner:Label
var time_left:=0.0
var beacon:Node3D
var saved_env:Environment
var live_env:Environment
var sun_energy:=0.0
var bird_db:=0.0
var birds:AudioStreamPlayer
var mist_time:=-1.0
var mist_target:=.085
var mist_seconds:=2.0
var mist_start:=0.0
var mist_color:Color
var owner:Node3D
var devices:RefCounted

func setup(mode:Node3D,id:String)->void:
	owner=mode
	rules=mode.mission.rules.events
	for i in rules.size():
		if rules[i].trigger in ZONES:
			centers[i]=zone_point(rules[i].center,mode.mission.zone_extent)
	var points:Variant=mode.mission[TARGETS[id]]
	if points is int: points=[points]
	for index in points: targets.append(mode.mission.positions[index])
	if mode.mission.has("devices"):
		devices=load("res://scripts/event_devices.gd").new()
		devices.setup(mode)
	banner=Label.new()
	banner.name="WorldEventNotice"
	banner.mouse_filter=Control.MOUSE_FILTER_IGNORE
	banner.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	banner.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	banner.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	banner.add_theme_font_size_override("font_size",19)
	banner.add_theme_color_override("font_color",Color("#fff2cf"))
	var style:=StyleBoxFlat.new()
	style.bg_color=Color("#101b25e3")
	style.border_color=Color("#f8c874")
	style.border_width_left=3
	style.set_corner_radius_all(5)
	style.set_content_margin_all(9)
	banner.add_theme_stylebox_override("normal",style)
	mode.hud.add_child(banner)
	banner.anchor_left=.23
	banner.anchor_right=.77
	banner.anchor_top=.27
	banner.anchor_bottom=.27
	banner.hide()

func pause_devices()->void:
	if devices!=null: devices.pause()

func try_device(event:InputEvent)->bool:
	if devices==null or not event is InputEventKey or not event.pressed or event.echo or event.keycode!=KEY_E: return false
	if Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED or not owner.player.enabled: return false
	return devices.request()

func restart()->void:
	restore()
	if devices!=null: devices.reset()
	clock=0
	time_left=0
	banner.hide()
	fired.clear()
	entered.clear()

func restore()->void:
	mist_time=-1
	if saved_env!=null:
		var node:=owner.get_parent().get_node("Environment") as WorldEnvironment
		if node.environment==live_env:
			node.environment=saved_env
			owner.get_parent().get_node("Sun").light_energy=sun_energy
		live_env=null
		saved_env=null
	if is_instance_valid(birds):
		birds.volume_db=bird_db
		birds=null
	if is_instance_valid(beacon):
		beacon.hide()
		beacon.queue_free()
		beacon=null

func tick(delta:float)->void:
	clock+=delta
	if time_left>0:
		time_left=maxf(0,time_left-delta)
		banner.visible=time_left>0
		banner.modulate.a=minf(1,time_left*3)
	if mist_time>=0:
		mist_time+=delta
		var t:=smoothstep(0,mist_seconds,mist_time)
		live_env.fog_density=lerpf(mist_start,mist_target,t)
		live_env.fog_light_color=mist_color.lerp(Color("#566577"),t)
		if t>=1: mist_time=-1
	if devices!=null:
		var activated:int=devices.tick(delta)
		if activated>=0:
			fired[activated]=true
			owner.player.play_game_event("objective")
			banner.text="Gate opening" if rules[activated].effect=="gate" else "Light switched on"
			banner.modulate.a=1
			banner.show()
			time_left=2.2
	if fired.size()==rules.size(): return
	var foot:Vector3=owner.player.global_position-Vector3.UP
	for i in rules.size():
		if fired.has(i): continue
		var rule:Dictionary=rules[i]
		if rule.trigger=="time" and clock+0.00001>=rule.value:
			fire(i,foot)
		elif centers.has(i):
			# Horizontal distance follows the map even on hills, decks and jumps.
			# An exit must see an inside sample first, including on spawn.
			var inside:=Vector2(foot.x,foot.z).distance_squared_to(centers[i])<=float(rule.value*rule.value)
			if inside:
				if rule.trigger=="enter": fire(i,foot)
				else: entered[i]=true
			elif entered.has(i): fire(i,foot)
		elif rule.trigger=="near":
			for point in targets:
				if foot.distance_squared_to(point)<=rule.value*rule.value:
					fire(i,point)
					break

func milestone(at:Vector3)->void:
	for i in rules.size():
		if not fired.has(i) and rules[i].trigger=="action": fire(i,at)

func fire(i:int,at:Vector3)->void:
	fired[i]=true
	var rule:Dictionary=rules[i]
	var world:=owner.get_parent()
	if rule.effect in ["mist","outage"] and saved_env==null:
		# Snapshot lazily, after the mode's environment and mix have been applied.
		var node:=world.get_node("Environment") as WorldEnvironment
		saved_env=node.environment
		live_env=saved_env.duplicate() as Environment
		node.environment=live_env
		sun_energy=world.get_node("Sun").light_energy
	if rule.effect in ["mist","quiet"] and not is_instance_valid(birds):
		birds=world.get_node_or_null("Ambience/woodland") as AudioStreamPlayer
		if birds!=null:
			bird_db=birds.volume_db
			birds.volume_db=-80
	match rule.effect:
		"mist":
			mist_start=live_env.fog_density if live_env.fog_enabled else 0.0
			# Previous worlds have adaptive density and a two-second fade.
			mist_target=float(rule.fog.density)*.001 if rule.has("fog") else maxf(.085,mist_start*1.35)
			mist_seconds=float(rule.fog.seconds) if rule.has("fog") else 2.0
			mist_color=live_env.fog_light_color
			live_env.fog_density=mist_start
			live_env.fog_enabled=true
			mist_time=0
		"outage":
			world.get_node("Sun").light_energy=sun_energy*.08
			live_env.ambient_light_energy=saved_env.ambient_light_energy*.16
			live_env.background_energy_multiplier=saved_env.background_energy_multiplier*.14
			if is_instance_valid(beacon): beacon.hide()
		"restore": restore()
		"power":
			restore()
			light_beacon(at)
	if not rule.text.strip_edges().is_empty():
		banner.text=rule.text
		banner.modulate.a=1
		banner.show()
		time_left=4

func light_beacon(at:Vector3)->void:
	beacon=Node3D.new()
	beacon.name="EventBeacon"
	owner.add_child(beacon)
	# Choose nearby walkable ground instead of spawning a pole through the
	# player or the objective. This search runs only when powering a beacon.
	var best:=INF
	var ground:=at
	for point in owner.mission.positions:
		var distance:float=point.distance_to(at)
		var score:=absf(distance-1.6)+absf(point.y-at.y)
		if score<best:
			best=score
			ground=point
	beacon.position=ground+Vector3.UP*2.7
	var mast:=MeshInstance3D.new()
	var pole:=CylinderMesh.new()
	pole.bottom_radius=.085
	pole.top_radius=.042
	pole.height=2.9
	pole.radial_segments=8
	mast.mesh=pole
	mast.position.y=-1.45
	var steel:=StandardMaterial3D.new()
	steel.albedo_color=Color("#354150")
	mast.material_override=steel
	mast.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beacon.add_child(mast)
	var light:=OmniLight3D.new()
	light.light_color=Color("#ffcc83")
	light.light_energy=5.0
	light.omni_range=11
	light.shadow_enabled=false
	beacon.add_child(light)
	var lamp:=MeshInstance3D.new()
	var globe:=SphereMesh.new()
	globe.radius=.17
	globe.height=.34
	globe.radial_segments=12
	globe.rings=6
	lamp.mesh=globe
	lamp.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material:=StandardMaterial3D.new()
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color=Color("#ffedba")
	lamp.material_override=material
	beacon.add_child(lamp)
