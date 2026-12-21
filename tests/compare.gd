extends SceneTree
# Run tests/reference.py first, then pass the generated file after -- .
class Replay:
	extends "res://race.gd"
	var rolls: Array[float] = []
	var cursor := 0
	func _roll()->float:
		cursor+=1
		return rolls[cursor-1] if cursor<=rolls.size() else 0.0

var total := 0
var max_delta := 0.0

func _init():
	var args:=OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("Pass the reference.bin path after --")
		quit(1)
		return
	var file:=FileAccess.open(args[0],FileAccess.READ)
	if not file:
		printerr("Cannot open ",args[0])
		quit(1)
		return
	var count:=file.get_32()
	for i in count:
		if not compare(file):
			quit(1)
			return
	print("PASS ",count," Pyxel replays, ",total," frames, max absolute delta ",max_delta)
	quit()

func compare(file:FileAccess)->bool:
	var race:=Replay.new()
	var case_id:=file.get_32()
	var index:=file.get_32()
	race.draw_field(case_id)
	for r in race.field:
		r.no=file.get_32()
		r.style=file.get_32()
		r.max_sp=file.get_double()
		r.st_max=file.get_double()
		r.spurt_rem=file.get_double()
		race.riders[r.no-1]=r
	var draws:=file.get_32()
	var frames:=file.get_32()
	for i in draws: race.rolls.append(file.get_double())
	race.reset(index)
	for i in frames:
		var held:=file.get_8()
		var edge:=file.get_8()
		race.step(held,edge)
		var p:=race.guide
		var now:=[p.s,p.offset,p.v,race.pacer,race.gone,race.akaban,race.bell,race.last_lap,
			race.cut_count,race.ch_lid,race.front_lid,race.next_ch_timer,race.bell_next,race.finish_frame,race.cursor]
		for r in race.order: now.append(r.no)
		for r in race.riders:
			now.append_array([r.s,r.offset,r.v,r.st,r.draft,r.side_draft,r.following,r.advancing,
				r.adv_timer,r.hover_t,r.blocked,r.block_cd,r.stagger,r.anchor,
				r.sprinting,r.climbing,r.finished,r.fin_key,r.dq])
		for k in now.size():
			var expected:=file.get_double()
			var difference:=absf(float(now[k])-expected)
			max_delta=maxf(max_delta,difference)
			if difference>0.00000001:
				printerr("case ",case_id," frame ",i+1," field ",k," expected ",expected," got ",now[k])
				return false
		if race.results.is_empty()!=(i<frames-1):
			printerr("Unexpected termination: ",case_id," frame ",i+1)
			return false
		total+=1
	return true
