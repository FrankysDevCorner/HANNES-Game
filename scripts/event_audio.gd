extends Node3D
## World-local one-shot dispatcher. Runtime players are never packed with the scene.
## The exported dictionary holds pathless clips, so standalone projects need no Game app.
const LOCAL_EVENTS:=["landing","shot","reload","pickup","objective","failure"]
const EVENTS:=["landing","shot","reload","pickup","objective","failure","zombie","zombie_step","zombie_alert","zombie_swing"]
const PRIORITY:={"zombie_step":0,"zombie":1,"zombie_alert":2,"zombie_swing":3}
const RANGE_M:={"zombie_step":12.0,"zombie":24.0,"zombie_alert":24.0,"zombie_swing":7.0}
const LEVEL:={"zombie_step":.60,"zombie":.65,"zombie_alert":.76,"zombie_swing":.90}
var voice_gap:=0.0
var step_gap:=0.0
const ENEMY_VOICES:=3
@export var clips:Dictionary={}
@export_range(0.0,1.0) var events_gain:=0.0
@export_range(0.0,1.0) var enemies_gain:=0.0
var channels:Dictionary={}
var spatial:Array[AudioStreamPlayer3D]=[]
var enemy_cooldowns:Dictionary={}
var counts:Dictionary={}
var enemy_emissions:=0
var last_enemy_position:=Vector3.ZERO

func configure_gains(events:float,enemies:float) -> void:
	events_gain=clampf(events,0.0,1.0)
	enemies_gain=clampf(enemies,0.0,1.0)
	for p in channels.values():
		if events_gain<=0.0: p.stop()
		else: p.volume_db=linear_to_db(events_gain)
	if enemies_gain<=0.0: stop_enemies()
	else:
		for p in spatial: p.volume_db=linear_to_db(enemies_gain*float(LEVEL[p.get_meta("cue")]))

func play_event(id:String) -> bool:
	if id not in LOCAL_EVENTS or events_gain<=0.0 or not is_inside_tree() or not clips.get(id) is AudioStreamWAV: return false
	var channel:="movement" if id=="landing" else ("weapon" if id in ["shot","reload"] else "feedback")
	var p:AudioStreamPlayer=channels.get(channel)
	if p==null:
		p=AudioStreamPlayer.new()
		p.name=channel.capitalize()
		add_child(p)
		channels[channel]=p
	p.stop()
	p.stream=clips[id]
	p.volume_db=linear_to_db(events_gain)
	p.pitch_scale=1.0
	p.play()
	counts[id]=int(counts.get(id,0))+1
	return true

# A fixed three-voice pool handles all enemy signals. A warning can take
# a slot from an ordinary step, never the other way round.
func emit_enemy(position_world:Vector3,listener_position:Vector3,cue:="zombie",actor:=0) -> bool:
	if enemies_gain<=0.0 or not is_inside_tree() or not PRIORITY.has(cue) or not clips.get(cue) is AudioStreamWAV: return false
	var reach:float=RANGE_M[cue]
	if not position_world.is_finite() or not listener_position.is_finite() or position_world.distance_squared_to(listener_position)>reach*reach: return false
	var p:AudioStreamPlayer3D=null
	var replace:AudioStreamPlayer3D=null
	var lowest:int=PRIORITY[cue]
	for voice in spatial:
		if not voice.playing:
			p=voice
			break
		var rank:int=PRIORITY[voice.get_meta("cue")]
		if rank<lowest:
			lowest=rank
			replace=voice
	if p==null and spatial.size()>=ENEMY_VOICES:
		if replace==null: return false
		p=replace
		p.stop()
	if p==null:
		p=AudioStreamPlayer3D.new()
		p.name="EnemyVoice%d"%(spatial.size()+1)
		p.attenuation_model=AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.max_db=0.0
		add_child(p)
		spatial.append(p)
	p.set_meta("cue",cue)
	p.set_meta("actor",actor)
	p.unit_size=2.0 if cue in ["zombie_swing","zombie_step"] else 4.0
	p.max_distance=reach
	p.global_position=position_world
	p.volume_db=linear_to_db(enemies_gain*float(LEVEL[cue]))
	# Do not perturb mission RNG or stretch the attack warning past contact.
	p.pitch_scale=1.0 if cue=="zombie_swing" else .91+float(enemy_emissions%7)*.03
	p.stream=clips[cue]
	p.play()
	enemy_emissions+=1
	counts[cue]=int(counts.get(cue,0))+1
	last_enemy_position=position_world
	return true

# Advance group limits once per simulation tick, independent of horde size.
func begin_enemy_frame(delta:float)->void:
	step_gap=maxf(0.0,step_gap-delta)
	voice_gap=maxf(0.0,voice_gap-delta)

func tick_enemy(source:Node3D,listener:Node3D,delta:float,travel:=0.0,spotted:=false,windup:=false) -> bool:
	if enemies_gain<=0.0 or not is_instance_valid(source) or not is_instance_valid(listener) or not source.is_inside_tree() or not listener.is_inside_tree() or not is_finite(delta) or delta<=0.0: return false
	var id:=source.get_instance_id()
	if not enemy_cooldowns.has(id):
		if enemy_cooldowns.size()>=64: return false
		enemy_cooldowns[id]={"growl":1.2+float(id%5)*.37,"stride":0.0,"alert":0.0}
	var state:Dictionary=enemy_cooldowns[id]
	state.alert=maxf(0.0,state.alert-delta)
	state.growl-=minf(delta,1.0)
	var mouth:=source.global_position+Vector3.UP*1.35
	var ear:=listener.global_position
	if windup:
		state.growl=3.0
		state.stride=0.0
		return emit_enemy(mouth,ear,"zombie_swing",id)
	if spotted and state.alert<=0:
		state.alert=4.0
		state.growl=3.0
		if voice_gap<=0.0 and emit_enemy(mouth,ear,"zombie_alert",id):
			voice_gap=.85
			return true
	if state.growl<=0.0:
		state.growl=4.5+float(id%7)*.35
		if voice_gap<=0.0 and emit_enemy(source.global_position+Vector3.UP,ear,"zombie",id):
			voice_gap=1.4
			return true
	# Use distance actually walked. Idle animations, teleports and stalled
	# paths cannot create a string of phantom footsteps.
	if travel>0.0 and travel<=minf(2.5,delta*6.0+.12):
		state.stride+=travel
		if state.stride>=1.05:
			state.stride=fmod(state.stride,1.05)
			if step_gap<=0.0 and emit_enemy(source.global_position+Vector3.UP*.15,ear,"zombie_step",id):
				step_gap=.19
				return true
	return false

func forget_enemy(source:Node3D)->void:
	var id:=source.get_instance_id()
	enemy_cooldowns.erase(id)
	for p in spatial:
		if p.get_meta("actor",0)==id: p.stop()

func stop_enemies() -> void:
	for p in spatial: p.stop()
	enemy_cooldowns.clear()
	step_gap=0.0
	voice_gap=0.0

func stop_all() -> void:
	for p in channels.values(): p.stop()
	stop_enemies()
