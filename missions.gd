extends RefCounted
# ミッションの定義・固定レース編成・判定・保存。
# 固定レースで挑めるほか、通常レースで条件を満たしてもトロフィーとして点灯する。
const SAVE_PATH := "user://missions.json"

# tier: 0=初 / 1=中 / 2=上
# riders: [車番, 脚質(0先行/1捲り/2追込), 最高km/h, スタミナ, 余裕] の出走表順9名
const LIST := [
	{
		"id":"first_win", "tier":0, "badge":"1着", "name":"初勝利",
		"desc":"好きな選手で1着を取る", "tag":"最強番手",
		"tip":"先頭の後ろで脚をため、最後の直線で勝負しよう。",
		"preset":{"seed":101, "pick":1, "riders":[
			[1,0,60.3,120.0,0.97],[7,2,69.8,69.0,0.97],[5,2,68.6,64.0,0.94],
			[2,0,58.4,109.0,0.91],[9,2,67.9,58.0,0.90],[4,2,67.6,56.0,0.89],
			[3,1,65.2,97.0,0.91],[6,2,67.8,57.0,0.90],[8,2,67.5,56.0,0.89],
		]},
	},
	{
		"id":"win_escape", "tier":0, "badge":"逃", "name":"逃げ切り",
		"desc":"決まり手「逃げ」で1着", "tag":"最強先行",
		"tip":"残り1周で前に出て、後続を振り切ろう。",
		"preset":{"seed":104, "pick":0, "riders":[
			[1,0,60.5,122.0,0.98],[2,2,69.0,66.0,0.95],[3,2,68.2,62.0,0.93],
			[4,0,58.1,107.0,0.89],[5,2,67.7,57.0,0.89],[6,2,67.6,56.0,0.88],
			[7,1,64.7,95.0,0.90],[8,2,67.8,58.0,0.89],[9,2,67.5,55.0,0.88],
		]},
	},
	{
		"id":"win_sweep", "tier":0, "badge":"捲", "name":"捲り勝ち",
		"desc":"決まり手「捲り」で1着", "tag":"強捲り",
		"tip":"前の動きを見て、最終B線の手前で外から加速。",
		"preset":{"seed":109, "pick":0, "riders":[
			[7,1,67.4,109.0,0.98],[2,2,69.2,66.0,0.95],[5,2,68.0,60.0,0.92],
			[1,0,59.0,111.0,0.92],[4,2,67.9,58.0,0.90],[8,2,67.6,56.0,0.89],
			[3,0,58.5,108.0,0.90],[6,2,67.7,57.0,0.89],[9,2,67.5,56.0,0.88],
		]},
	},
	{
		"id":"win_sashi", "tier":0, "badge":"差", "name":"直線差し",
		"desc":"決まり手「差し」で1着", "tag":"強先頭の番手",
		"tip":"番手を守り、直線で前の選手を抜こう。",
		"preset":{"seed":112, "pick":1, "riders":[
			[1,0,60.2,120.0,0.97],[7,2,69.9,69.0,0.98],[9,2,68.1,60.0,0.91],
			[2,1,65.3,98.0,0.91],[5,2,67.8,58.0,0.90],[8,2,67.6,56.0,0.89],
			[3,0,58.4,109.0,0.90],[4,2,67.7,57.0,0.89],[6,2,67.5,55.0,0.88],
		]},
	},
	{
		"id":"first_block", "tier":1, "badge":"守", "name":"初ブロック",
		"desc":"ブロックを1回成功させる", "tag":"番手の動き",
		"tip":"相手が斜め後ろに来たら、その方向を2連打。",
		"preset":{"seed":203, "pick":1, "riders":[
			[1,0,59.8,118.0,0.96],[2,2,69.2,67.0,0.96],[3,2,68.4,62.0,0.93],
			[4,1,66.4,103.0,0.95],[5,2,68.5,62.0,0.93],[6,2,67.9,59.0,0.91],
			[7,0,59.2,113.0,0.93],[8,2,68.1,60.0,0.91],[9,2,67.7,57.0,0.90],
		]},
	},
	{
		"id":"pressure_top", "tier":1, "badge":"牽", "name":"牽制成功",
		"desc":"牽制を入れて1・2着", "tag":"番手の動き",
		"tip":"相手が斜め後ろに来たら、相手側を長押し。",
		"preset":{"seed":208, "pick":1, "riders":[
			[3,0,59.9,117.0,0.96],[1,2,69.5,67.0,0.96],[6,2,68.3,62.0,0.93],
			[7,1,66.6,104.0,0.95],[4,2,68.6,62.0,0.93],[9,2,67.9,58.0,0.90],
			[2,0,59.1,113.0,0.93],[5,2,68.2,60.0,0.91],[8,2,67.7,57.0,0.90],
		]},
	},
	{
		"id":"mark_second", "tier":1, "badge":"マ", "name":"マーク2着",
		"desc":"決まり手「マ」で2着", "tag":"強先頭の番手",
		"tip":"味方の先頭に離されず、そのまま続いてゴール。",
		"preset":{"seed":214, "pick":1, "riders":[
			[7,0,60.4,121.0,0.98],[2,2,68.6,65.0,0.94],[5,2,67.9,59.0,0.91],
			[1,1,66.1,101.0,0.94],[4,2,68.5,61.0,0.92],[8,2,67.8,58.0,0.90],
			[3,0,58.9,112.0,0.92],[6,2,68.1,59.0,0.91],[9,2,67.6,56.0,0.89],
		]},
	},
	{
		"id":"hold_win", "tier":1, "badge":"突", "name":"突っ張り1着",
		"desc":"突っ張り成功後に1着", "tag":"先行対決",
		"tip":"外から別ラインが上がってきたら、踏み返そう。",
		"preset":{"seed":219, "pick":0, "riders":[
			[1,0,60.1,120.0,0.97],[5,2,68.9,65.0,0.95],[9,2,68.1,61.0,0.92],
			[3,0,59.6,116.0,0.95],[6,2,68.5,62.0,0.93],[8,2,67.9,58.0,0.90],
			[7,1,66.2,102.0,0.94],[2,2,68.3,60.0,0.91],[4,2,67.7,57.0,0.90],
		]},
	},
	{
		"id":"weak_escape", "tier":2, "badge":"逆", "name":"逆境逃げ",
		"desc":"最弱の先行選手で逃げ切る", "tag":"最弱先行",
		"tip":"風よけで脚を残し、仕掛けを遅らせてみよう。",
		"preset":{"seed":305, "pick":0, "riders":[
			[4,0,58.0,107.0,0.89],[6,2,67.8,58.0,0.90],[8,2,67.6,56.0,0.89],
			[1,0,60.3,121.0,0.97],[2,2,69.6,68.0,0.96],[5,2,68.8,64.0,0.94],
			[7,1,67.3,108.0,0.97],[3,2,69.4,67.0,0.96],[9,2,68.6,63.0,0.93],
		]},
	},
	{
		"id":"line_one_two", "tier":2, "badge":"12", "name":"ワンツー",
		"desc":"自分と同ラインの選手で1・2着", "tag":"強ライン番手",
		"tip":"味方の先頭を守り、2人で直線に入ろう。",
		"preset":{"seed":311, "pick":1, "riders":[
			[1,0,60.2,120.0,0.97],[2,2,69.4,67.0,0.96],[3,2,68.3,62.0,0.93],
			[7,1,66.9,106.0,0.96],[4,2,69.1,65.0,0.95],[8,2,68.2,61.0,0.92],
			[5,0,59.5,115.0,0.94],[6,2,68.7,63.0,0.93],[9,2,68.0,59.0,0.91],
		]},
	},
	{
		"id":"third_win", "tier":2, "badge":"3", "name":"３番手1着",
		"desc":"３番手から1着をとる", "tag":"３番手",
		"tip":"番手に続いて脚をため、直線で空いた所へ。",
		"preset":{"seed":317, "pick":2, "riders":[
			[1,0,59.8,117.0,0.95],[5,2,68.8,64.0,0.93],[9,2,69.9,69.0,0.98],
			[3,1,66.8,105.0,0.96],[4,2,69.0,64.0,0.94],[8,2,68.1,60.0,0.92],
			[7,0,59.6,116.0,0.95],[2,2,68.9,64.0,0.94],[6,2,68.0,60.0,0.91],
		]},
	},
	{
		"id":"line_sweep", "tier":2, "badge":"123", "name":"ライン123",
		"desc":"自分が1着で同ラインが上位独占", "tag":"強力ライン",
		"tip":"先頭に合わせて加速し、直線で差し切ろう。",
		"preset":{"seed":324, "pick":1, "riders":[
			[1,0,59.8,116.0,0.98],[2,2,69.6,68.0,0.97],[3,2,69.2,67.0,0.96],
			[4,0,60.0,118.0,0.95],[5,2,69.2,66.0,0.94],[6,2,68.0,59.0,0.91],
			[7,1,67.2,107.0,0.96],[8,2,69.1,65.0,0.93],[9,2,67.9,58.0,0.90],
		]},
	},
]

const TIER_NAMES := ["初","中","上"]

# cleared: 通常レース・固定レースどちらでも達成したトロフィー
# fixed_cleared: その目標の固定レースで達成した印
var cleared: Dictionary = {}
var fixed_cleared: Dictionary = {}
var races_played := 0
var save_enabled := true

func load_progress():
	cleared.clear()
	fixed_cleared.clear()
	races_played = 0
	if not FileAccess.file_exists(SAVE_PATH): return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not file: return
	var parsed = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY: return
	races_played = int(parsed.get("races", 0))
	for item in parsed.get("cleared", []):
		cleared[str(item)] = true
	for item in parsed.get("fixed_cleared", []):
		var id := str(item)
		fixed_cleared[id] = true
		cleared[id] = true

func save_progress():
	if not save_enabled: return
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if not file: return
	var ids := []
	var fixed_ids := []
	for entry in LIST:
		var id: String = entry["id"]
		if cleared.has(id): ids.append(id)
		if fixed_cleared.has(id): fixed_ids.append(id)
	file.store_string(JSON.stringify({"cleared":ids, "fixed_cleared":fixed_ids, "races":races_played}))

func is_cleared(id:String) -> bool:
	return cleared.has(id)

func is_fixed_cleared(id:String) -> bool:
	return fixed_cleared.has(id)

func cleared_count() -> int:
	var n := 0
	for entry in LIST:
		if cleared.has(entry["id"]): n += 1
	return n

func fixed_count() -> int:
	var n := 0
	for entry in LIST:
		if fixed_cleared.has(entry["id"]): n += 1
	return n

func total_count() -> int:
	return LIST.size()

static func find_by_id(id:String) -> Dictionary:
	for entry in LIST:
		if entry["id"] == id: return entry
	return {}

static func index_of(id:String) -> int:
	for i in LIST.size():
		if LIST[i]["id"] == id: return i
	return 0

static func is_weakest_escaper(race) -> bool:
	var me = race.me
	if not me or me.style != 0: return false
	for r in race.field:
		if r == me or r.style != 0: continue
		if r.max_sp < me.max_sp - 0.0001: return false
	return true

# レース結果を評価し、新しく点灯（または固定達成）した目標の配列を返す。
func evaluate(race, active_mission:Dictionary = {}) -> Array[Dictionary]:
	races_played += 1
	var newly: Array[Dictionary] = []
	var me = race.me
	var results: Array = race.results
	var active_id: String = active_mission.get("id", "")
	if not me or results.size() < 3:
		save_progress()
		return newly
	var place := results.find(me)
	var move: String = race.winning_move(me) if not me.dq else ""
	var same_12: bool = (not me.dq and place >= 0 and place <= 1 and results[0].group == me.group and results[1].group == me.group)
	var same_123: bool = (not me.dq and place == 0 and results[1].group == me.group and results[2].group == me.group)
	for entry in LIST:
		var id: String = entry["id"]
		var hit := false
		match id:
			"first_win":    hit = (not me.dq and place == 0)
			"win_escape":   hit = (place == 0 and move == "逃")
			"win_sweep":    hit = (place == 0 and move == "捲")
			"win_sashi":    hit = (place == 0 and move == "差")
			"first_block":  hit = (race.my_blocks >= 1)
			"pressure_top": hit = (not me.dq and place >= 0 and place <= 1 and race.my_pressure_ticks >= 1)
			"mark_second":  hit = (place == 1 and move == "マ")
			"hold_win":     hit = (not me.dq and place == 0 and race.my_held_rival)
			"weak_escape":  hit = (place == 0 and move == "逃" and is_weakest_escaper(race))
			"line_one_two": hit = same_12
			"third_win":    hit = (not me.dq and place == 0 and me.slot == 2)
			"line_sweep":   hit = same_123
		if not hit: continue
		var new_trophy := not cleared.has(id)
		var new_fixed := (id == active_id and not fixed_cleared.has(id))
		if new_trophy: cleared[id] = true
		if new_fixed: fixed_cleared[id] = true
		if new_trophy or new_fixed:
			newly.append(entry)
	save_progress()
	return newly
