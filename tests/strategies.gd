extends SceneTree
# 同じ通常出走表と操作選手で仕掛けだけ変える。勝数、3着以内、着順合計、出走数。
const R=preload("res://race.gd")
func _init():
	var args:=OS.get_cmdline_user_args()
	var count:=int(args[0]) if args.size() else 12
	var first:=int(args[1]) if args.size()>1 else 1
	var race:=R.new()
	var scores:={}
	for n in range(first,first+count):
		race.draw_field(n)
		for index in 9:
			for plan in ["300","150","80","43","auto","throw","order","open"]:
				if args.size()>2 and plan!=args[2]: continue
				var distance:=int(plan) if plan.is_valid_int() else 80
				race.reset(index)
				var b:=race.me
				var role:String=R.STYLES[b.style] if b.slot==0 else R.POSITIONS[b.slot]
				var key:String=plan+"_"+role
				if not scores.has(key): scores[key]=[0,0,0,0]
				var launch:=-1
				var ordered:=false
				var side:=R.OUT
				var prev:=0
				while race.results.is_empty() and race.frame<1900:
					var held:=0
					if plan=="order" and not ordered and race.bell and b.slot>0:
						held|=R.ACTION
						ordered=true
					if plan!="auto" and not b.finished and not b.dq and (R.FINISH-b.s)*R.METRES<=distance:
						if launch<0 and (plan!="open" or b.s>=R.FINAL_STRAIGHT-45.0):
							launch=race.frame
							if plan=="open":
								var path:=race.open_side()
								side=R.IN if path<0 else (R.OUT if path>0 else 0)
						held=R.PACE_UP
						if launch>=0 and race.frame-launch<13: held|=side
						if plan=="throw" and race.throw_window(): held|=R.ACTION
					race.step(held,held&~prev)
					prev=held
				if race.results.size()!=9 or b.dq:
					printerr("Invalid race ",n," ",index," ",distance)
					quit(1)
					return
				var rank:=race.results.find(b)+1
				scores[key][0]+=int(rank==1)
				scores[key][1]+=int(rank<=3)
				scores[key][2]+=rank
				scores[key][3]+=1
	print(JSON.stringify(scores))
	quit()
