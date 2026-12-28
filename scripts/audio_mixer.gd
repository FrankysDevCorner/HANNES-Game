extends RefCounted
## Native 2D ambience plus an optional single positional water source.
const Profiles=preload("res://scripts/audio_profiles.gd")
const SpatialPlayer=preload("res://scripts/spatial_water_player.gd")
const FootstepPlayer=preload("res://scripts/footstep_player.gd")
const EventAudio=preload("res://scripts/event_audio.gd")
static var event_cache:Dictionary={}
static var footstep_cache:Dictionary={}
static var streams:Dictionary={}

static func stream_for(id:String,custom:Dictionary={}) -> AudioStreamWAV:
	if id not in Profiles.LAYERS and id!="water_spatial": return null
	if custom.has(id): return custom[id].stream
	if streams.has(id): return streams[id]
	var imported:=load("res://hannes_audio/"+id+".wav") as AudioStreamWAV
	if imported==null or imported.data.is_empty(): return null
	var stream:=AudioStreamWAV.new()
	stream.format=imported.format
	stream.mix_rate=imported.mix_rate
	stream.stereo=imported.stereo
	stream.data=imported.data
	stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin=0
	stream.loop_end=int(stream.get_length()*stream.mix_rate+.5)
	streams[id]=stream
	return stream

static func default_footstep_bank() -> Dictionary:
	if not footstep_cache.is_empty(): return footstep_cache
	var bank:Dictionary={}
	for surface in FootstepPlayer.SURFACES:
		var clips:Array[AudioStreamWAV]=[]
		for i in range(1,4):
			var imported:=load("res://hannes_audio/footsteps/%s_%d.wav"%[surface,i]) as AudioStreamWAV
			if imported==null or imported.data.is_empty(): return {}
			var clip:=AudioStreamWAV.new()
			clip.format=imported.format
			clip.mix_rate=imported.mix_rate
			clip.stereo=imported.stereo
			clip.data=imported.data
			clip.loop_mode=AudioStreamWAV.LOOP_DISABLED
			clips.append(clip)
		bank[surface]=clips
	footstep_cache=bank
	return footstep_cache

static func footstep_bank(custom:Dictionary={}) -> Dictionary:
	var base:=default_footstep_bank()
	if custom.is_empty() or base.is_empty(): return base
	var bank:=base.duplicate(true)
	for surface in FootstepPlayer.SURFACES:
		for i in range(1,4):
			var id:="footsteps/%s_%d"%[surface,i]
			if custom.has(id): bank[surface][i-1]=custom[id].stream
	return bank

static func apply_footsteps(world:Node3D,mix:Dictionary,custom:Dictionary={}) -> bool:
	var walker:=world.get_node_or_null("Player")
	if walker==null: return true
	var gain:=float(mix.master)*float(mix.footsteps)/10000.0
	var player:=walker.get_node_or_null("Footsteps")
	if gain<=0.0:
		if player!=null:
			player.stop()
			walker.remove_child(player)
			player.free()
		return true
	var bank:=footstep_bank(custom)
	if bank.is_empty(): return false
	if player==null:
		player=FootstepPlayer.new()
		player.name="Footsteps"
		player.clips=bank
		walker.add_child(player)
		player.owner=world
	elif player.clips!=bank:
		player.reset_stride(true)
		player.clips=bank
	player.volume_db=linear_to_db(gain)
	return true

static func default_event_bank() -> Dictionary:
	if not event_cache.is_empty(): return event_cache
	var bank:Dictionary={}
	for id in EventAudio.EVENTS:
		var imported:=load("res://hannes_audio/events/"+id+".wav") as AudioStreamWAV
		if imported==null or imported.data.is_empty(): return {}
		var clip:=AudioStreamWAV.new()
		clip.format=imported.format
		clip.mix_rate=imported.mix_rate
		clip.stereo=imported.stereo
		clip.data=imported.data
		clip.loop_mode=AudioStreamWAV.LOOP_DISABLED
		bank[id]=clip
	event_cache=bank
	return event_cache

static func event_bank(custom:Dictionary={}) -> Dictionary:
	var base:=default_event_bank()
	if custom.is_empty() or base.is_empty(): return base
	var bank:=base.duplicate()
	for id in EventAudio.EVENTS:
		var slot:="events/"+str(id)
		if custom.has(slot): bank[id]=custom[slot].stream
	return bank

static func sample_for_slot(slot:String,custom:Dictionary={}) -> AudioStreamWAV:
	if custom.has(slot): return custom[slot].stream
	if slot.begins_with("events/"): return default_event_bank().get(slot.get_file())
	if slot.begins_with("footsteps/"):
		var name:=slot.get_file().split("_")
		if name.size()!=2 or name[0] not in FootstepPlayer.SURFACES or not name[1].is_valid_int() or int(name[1]) not in [1,2,3]: return null
		var bank:=default_footstep_bank()
		if bank.is_empty(): return null
		return bank[name[0]][int(name[1])-1]
	return stream_for(slot)

static func apply_events(world:Node3D,mix:Dictionary,custom:Dictionary={}) -> bool:
	var events:=float(mix.master)*float(mix.events)/10000.0
	var enemies:=float(mix.master)*float(mix.enemies)/10000.0
	var player:=world.get_node_or_null("EventAudio")
	if events<=0.0 and enemies<=0.0:
		if player!=null:
			player.stop_all()
			world.remove_child(player)
			player.free()
		return true
	var bank:=event_bank(custom)
	if bank.is_empty(): return false
	if player==null:
		player=EventAudio.new()
		player.name="EventAudio"
		player.clips=bank
		world.add_child(player)
		player.owner=world
	elif player.clips!=bank:
		player.stop_all()
		player.clips=bank
	player.configure_gains(events,enemies)
	return true

static func water_points(world:Node3D) -> PackedVector3Array:
	var water:=world.get_node_or_null("Water")
	if water==null: return PackedVector3Array()
	return water.get_meta("water_audio_points",PackedVector3Array())

static func gains(mix:Dictionary) -> Dictionary:
	var result:={}
	var sum:=0.0
	for id in Profiles.LAYERS: sum+=float(mix[id])/100.0
	for id in Profiles.LAYERS:
		result[id]=float(mix.master)/100.0*float(mix[id])/100.0/maxf(1.0,sum)
	return result

static func apply(world:Node3D,mix:Dictionary,custom:Dictionary={}) -> bool:
	if not is_instance_valid(world) or Profiles.validated(mix)!=mix: return false
	var levels:=gains(mix)
	var spatial:bool=mix.water_spatial
	var points:=water_points(world) if spatial and levels.water>0 else PackedVector3Array()
	if spatial and points.is_empty() and levels.water>0:
		var audible:=mix.duplicate()
		audible.water=0
		levels=gains(audible)
	# Validate resources before mutating; dry worlds never play a 2D fallback.
	for id in Profiles.LAYERS:
		if levels[id]>0 and stream_for("water_spatial" if id=="water" and spatial else id,custom)==null: return false
	# Validate optional banks before changing any player.
	if mix.master>0 and mix.footsteps>0 and footstep_bank(custom).is_empty(): return false
	if mix.master>0 and (mix.events>0 or mix.enemies>0) and event_bank(custom).is_empty(): return false
	if not apply_footsteps(world,mix,custom) or not apply_events(world,mix,custom): return false
	var group:=world.get_node_or_null("Ambience")
	for id in Profiles.LAYERS:
		var player:Node=null
		var use_spatial:bool=id=="water" and spatial
		if group!=null: player=group.get_node_or_null(id)
		if player!=null and (levels[id]<=0 or use_spatial!=(player is AudioStreamPlayer3D)):
			player.stop()
			group.remove_child(player)
			player.free()
			player=null
		if levels[id]<=0: continue
		var sample:=stream_for("water_spatial" if use_spatial else id,custom)
		if group==null:
			group=Node.new()
			group.name="Ambience"
			world.add_child(group)
			group.owner=world
		if player==null:
			if use_spatial:
				player=SpatialPlayer.new()
				player.water_points=points
				var start:Node3D=world.get_node_or_null("Player")
				player.position=player.nearest(start.position if start!=null else Vector3.ZERO)
				player.stream=sample
				player.attenuation_model=AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
				player.max_distance=float(mix.water_range)
				player.unit_size=maxf(2.0,float(mix.water_range)*.3)
				player.max_db=0.0
			else:
				player=AudioStreamPlayer.new()
				player.stream=sample
			player.name=id
			player.volume_db=linear_to_db(levels[id])
			player.autoplay=true
			group.add_child(player)
			player.owner=world
		else:
			if player.stream!=sample:
				player.stop()
				player.stream=sample
			player.volume_db=linear_to_db(levels[id])
			if use_spatial:
				player.max_distance=float(mix.water_range)
				player.unit_size=maxf(2.0,float(mix.water_range)*.3)
		if player.is_inside_tree() and not player.playing: player.play()
	if group!=null and group.get_child_count()==0:
		world.remove_child(group)
		group.free()
	return true

static func stop_all(world:Node3D) -> void:
	if not is_instance_valid(world): return
	var events:=world.get_node_or_null("EventAudio")
	if events!=null: events.stop_all()
	var footstep:=world.get_node_or_null("Player/Footsteps")
	if footstep!=null: footstep.reset_stride(true)
	var group:=world.get_node_or_null("Ambience")
	if group==null: return
	for node in group.get_children():
		if node is AudioStreamPlayer or node is AudioStreamPlayer3D: node.stop()
