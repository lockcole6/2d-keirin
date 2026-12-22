extends Node
# 合成時だけ専用の乱数を使う。出走表やリプレイの乱数には触れない。
enum Cue { SELECT, CHANGE, START, BELL, LAST, HIT, MISS, FOUL, FINISH, KICK, CROWD, THROW_OK, WIN, SHUTTER }
const RATE:=22050
const DURATION:=[0.11,0.14,0.29,0.84,0.38,0.21,0.16,0.52,0.54,0.12,1.8,0.31,0.92,0.14]
var voices:Array[AudioStreamPlayer]=[]
var enabled:=true
var music:=AudioStreamPlayer.new()

func sync_music(on:bool,racing:bool):
	music.volume_db=-21.0 if racing else -15.0
	if on and not music.playing: music.play()
	if not on and music.playing: music.stop()


func _ready():
	music.stream=preload("res://night.ogg")
	add_child(music)
	for cue in Cue.size():
		var voice:=AudioStreamPlayer.new()
		# 打鐘が最速0.1秒間隔でも、他の音とチャンネルを取り合わない。
		voice.max_polyphony=9 if cue==Cue.BELL else 1
		voice.stream=_synth(cue)
		add_child(voice)
		voices.append(voice)

func play(cue:Cue):
	if enabled: voices[cue].play()

func crowd(wanted:bool):
	var voice:=voices[Cue.CROWD]
	if enabled and wanted:
		if not voice.playing: voice.play()
	elif voice.playing: voice.stop()

func silence():
	for voice in voices: voice.stop()

static func _synth(cue:Cue) -> AudioStreamWAV:
	var rng:=RandomNumberGenerator.new()
	rng.seed=731+cue
	var wave:=AudioStreamWAV.new()
	wave.format=AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate=RATE
	var length:float=DURATION[cue]
	var n:=int(RATE*length)
	var data:=PackedByteArray()
	data.resize(n*2)
	var air:=0.0
	var low:=0.0
	for i in n:
		var t:=float(i)/RATE
		var u:=t/length
		var x:=TAU*t
		var noise:=rng.randf_range(-1,1)
		air+=0.35*(noise-air)
		low+=0.065*(air-low)
		var a:=0.0
		match cue:
			Cue.SELECT, Cue.CHANGE:
				var phase:=x*(550 if cue==Cue.SELECT else 740)
				a=0.18*(sin(phase)+0.23*sin(phase*2.01))*exp(-4.5*u)
			Cue.START:
				a=0.68*(noise-air)*exp(-36*t)+1.15*low*exp(-12*t)+0.31*sin(x*(173-200*t))*exp(-21*t)
			Cue.BELL:
				# 打音、鐘の胴鳴り、非整数倍の金属音。高音から先に減衰。
				a=0.126*sin(x*862)*exp(-5.8*t)+0.085*sin(x*1100)*exp(-7*t)
				a+=0.058*sin(x*2356)*exp(-12*t)+0.034*sin(x*3607)*exp(-17*t)+0.16*noise*exp(-115*t)
			Cue.LAST:
				a=0.16*sin(x*880)*exp(-9*t)
				if t>0.10: a+=0.15*sin((t-0.10)*TAU*1320)*exp(-10*(t-0.10))
			Cue.HIT:
				a=0.48*sin(x*(168-316*t))*exp(-18*t)+0.5*air*exp(-42*t)
			Cue.MISS:
				a=0.36*(air-low)*sin(PI*u)*exp(-1.25*u)
			Cue.FOUL:
				var pulse:=fmod(t,0.26)
				a=(0.19*sin(x*246)+0.09*sin(x*261))*sin(PI*pulse/0.26)
			Cue.FINISH:
				for note in 3:
					var at:=t-note*0.094
					if at>0:
						var hz:float=[784,988,1175][note]
						a+=0.16*sin(TAU*hz*at)*exp(-8*at)
			Cue.KICK:
				a=0.17*sin(x*1160)*exp(-100*t)+0.27*(air-low)*exp(-27*t)
			Cue.THROW_OK:
				a=0.13*sin(x*1568)*exp(-11*t)
				if t>0.055: a+=0.12*sin(x*2093)*exp(-13*(t-0.055))
			Cue.WIN:
				for note in 5:
					var at:=t-note*0.09
					if at>0:
						var hz:float=[523,659,784,1047,1319][note]
						a+=(0.115*sin(TAU*hz*at)+0.04*sin(PI*hz*at))*exp(-6*at)
			Cue.SHUTTER:
				a=(noise-air)*0.35*(exp(-85*t)+0.65*exp(-110*absf(t-0.065)))
			Cue.CROWD:
				a=(air-low)*0.13*(0.68-0.18*cos(x/length)+0.12*sin(x*3/length))
		var ramp:=0.04 if cue==Cue.CROWD else 0.002
		a*=clampf(minf(t,length-t)/ramp,0.0,1.0)
		data.encode_s16(2*i,roundi(32767*clampf(a,-0.98,0.98)))
	wave.data=data
	if cue==Cue.CROWD:
		wave.loop_mode=AudioStreamWAV.LOOP_FORWARD
		wave.loop_end=n
	return wave
