extends SceneTree
# godot --headless --path . --script tests/balance.gd -- 100 1
const R=preload("res://race.gd")

func _init():
	var args:=OS.get_cmdline_user_args()
	var count:=int(args[0]) if args.size()>0 else 100
	var first:=int(args[1]) if args.size()>1 else 1
	var race:=R.new()
	var moves:={"逃":0,"捲":0,"差":0,"マ":0}
	var wins:=[0,0,0]
	var starts:=[0,0,0]
	var positions:=[0,0,0]
	var cuts:=0
	for number in range(first,first+count):
		race.draw_field(number)
		# 9人全員を通常CPUの分岐に通す。操作対象は出走しないダミーにする。
		race.me=R.Bike.new()
		race.me.group=-2
		race.me.dq=true
		for b in race.field: starts[b.style]+=1
		while race.results.is_empty() and race.frame<2000:
			race.step(0)
		if race.results.size()!=9 or not race.results[8].finished:
			printerr("unfinished seed ",number)
			quit(1)
			return
		var w:=race.results[0]
		var move:=race.winning_move(w)
		moves[move]+=1
		wins[w.style]+=1
		positions[w.slot]+=1
		cuts+=race.cut_count
		if (number-first+1)%25==0: print("races ",number-first+1," ",moves," styles ",wins)
	print(JSON.stringify({"first":first,"races":count,"moves":moves,"wins":wins,"starts":starts,"positions":positions,"cuts":cuts}))
	quit()
