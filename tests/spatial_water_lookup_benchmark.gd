extends SceneTree
func _initialize():
	var script=load("res://scripts/spatial_water_player.gd")
	var p=script.new()
	var points:=PackedVector3Array()
	for z in 50:
		for x in 50: points.append(Vector3(x*4.0,0,z*4.0))
	p.water_points=points
	var times:=PackedFloat64Array()
	var rng:=RandomNumberGenerator.new()
	rng.seed=1234
	for i in 200:
		var q:=Vector3(rng.randf_range(0,200),2,rng.randf_range(0,200))
		var start:=Time.get_ticks_usec()
		var near:Vector3=p.nearest(q)
		times.append(float(Time.get_ticks_usec()-start))
		assert(near.is_finite())
	times.sort()
	print("Spatial lookup 2500 points: median ",times[100]," us; p95 ",times[190]," us (headless, not browser FPS)")
	p.free()
	quit()
