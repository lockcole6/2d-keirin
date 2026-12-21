extends SceneTree
const Game = preload("res://game.gd")
const Race = preload("res://race.gd")

func _init():
	call_deferred("check")

func check():
	var game:=Game.new()
	root.add_child(game)
	game.race.draw_field(17)
	game.selected=3
	game.start()
	game.sound=false
	game.ready_frame=91
	var count:=0
	for height in [656,748,812,900]:
		game.close_h=roundf((height-287)*0.53)
		for s in [0.0,55.0,130.0,200.0,301.0]:
			game.camera_s=s
			for ds in [-11,0,11]:
				var last_y:=-1.0
				for offset in [Game.INNER_EDGE,Race.INNER,Race.PACK_OFFSET,Game.OUTER_BAND,Game.YELLOW_LINE,Race.OUTER,Game.OUTER_EDGE]:
					var p:=game.road_point(s+ds,offset)
					assert(p.y>last_y and p.y<game.close_h)
					assert(absf(p.y-game.road_y(p.x,offset))<0.001)
					if ds==0:
						assert(p.y>65*Game.CLOSE_SCALE*game.depth_scale(offset))
					last_y=p.y
					count+=1
	assert(game.track_radius(Game.OUTER_BAND)<game.track_radius(Game.YELLOW_LINE))
	# The lower view crosses B at the same instant as the overview on all three laps.
	for lap in 3:
		var crossing:=Race.FINISH-Race.JAN_REM+(lap-1)*Race.LAP
		for delta in [-10.0,0.0,10.0]:
			game.camera_s=crossing+delta
			var mark:=game.nearby_mark(Game.BACK_LINE)
			assert(is_equal_approx(mark,crossing))
			assert(absf(game.nearby_mark(0.0)-game.camera_s)>19)
			for offset in [Game.INNER_EDGE,Game.YELLOW_LINE,Game.OUTER_EDGE]:
				var x:=game.road_point(mark,offset).x
				assert(is_equal_approx(x,Game.CAMERA_X-delta*Game.TRACK_SCALE*game.depth_scale(offset)))
				assert(game.track_pos(mark,offset).is_equal_approx(game.track_pos(Game.BACK_LINE,offset)))
	print("PASS B line across all three laps")
	var b:=game.race.me
	var white:=game.road_point(game.camera_s,Game.OUTER_BAND)
	var yellow:=game.road_point(game.camera_s,Game.YELLOW_LINE)
	for action in [Race.OUT,Race.IN]:
		for i in 75:
			game.race.step(action,action if i==0 else 0)
			assert(game.road_point(game.camera_s,Game.OUTER_BAND).is_equal_approx(white))
			assert(game.road_point(game.camera_s,Game.YELLOW_LINE).is_equal_approx(yellow))
		print("lateral offset ",b.offset)
		if action==Race.OUT:
			assert(b.offset>Game.YELLOW_LINE)
		else:
			assert(b.offset<Game.YELLOW_LINE)
	print("PASS ",count," projections and fixed paint under steering")
	quit()

