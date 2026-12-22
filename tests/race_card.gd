extends SceneTree
const Game=preload("res://game.gd")
const Race=preload("res://race.gd")

func _init():
	call_deferred("check")

func check():
	var game:=Game.new()
	root.add_child(game)
	game.missions.save_enabled=false
	game.sound=false
	var race:=game.race
	race.draw_field(136)
	for i in 9:
		game.switch(Game.GRID)
		game.press(Vector2(80,game.row_y(i)),0)
		assert(race.field[game.selected].no==i+1)
		game.press(Vector2(200,700),0)
		assert(race.me==race.riders[i])
		game.switch(Game.GRID)
		game.press(Vector2(game.lineup_x(i),Game.LINEUP_Y),0)
		game.start()
		assert(race.me==race.field[i])
	print("PASS all 9 car rows and 9 lineup selections")
	game.switch(Game.GRID)
	game.press(Vector2(240,594),0)
	assert(game.selected==1)
	for code in [KEY_LEFT,KEY_LEFT,KEY_RIGHT,KEY_DOWN,KEY_UP]:
		var key:=InputEventKey.new()
		key.keycode=code
		key.pressed=true
		var old:=game.selected
		game._input(key)
		if code in [KEY_LEFT,KEY_RIGHT]:
			assert(game.selected==posmod(old+(1 if code==KEY_RIGHT else -1),9))
		else:
			assert(race.field[game.selected].no==posmod(race.field[old].no-1+(1 if code==KEY_DOWN else -1),9)+1)
	print("PASS recommended wheel, line and car number arrow navigation")
	# Cross in the same tick in reverse car-number order.
	race.reset(1)
	race.pacer=false
	var first:=race.riders[2]
	var second:=race.riders[1]
	var third:=race.riders[0]
	var active:Array[Race.Bike]=[third,second,first]
	for mark in [Race.FINAL_BACK-Race.LAP,Race.FINAL_BACK,Race.FINAL_STRAIGHT,Race.FINISH]:
		race.frame+=100
		for i in 3:
			var b:=active[i]
			b.prev_s=mark-1.5+0.5*i
			b.s=b.prev_s+2.0
		race._check_finish(active)
		if mark<Race.FINAL_BACK: assert(not race.back_leader)
	assert(race.back_leader==first)
	assert(is_equal_approx(first.back_key,199.25))
	assert(is_equal_approx(first.fin_key,399.25))
	assert(is_equal_approx(first.closing_time,200*Race.STEP_SEC))
	assert(first.gap_m<0 and is_equal_approx(second.gap_m,0.5*Race.METRES))
	assert(is_equal_approx(third.gap_m,0.5*Race.METRES))
	assert(Game.margin_text(0.0)=="微差" and Game.margin_text(17.0)=="大差")
	race.reset(1)
	assert(not race.back_leader)
	for b in race.riders:
		assert(b.closing_time<0 and b.gap_m<0 and b.straight_key<0 and b.back_key<0)
	print("PASS final B only, sub-tick timing, adjacent margins and replay reset")
	quit()
