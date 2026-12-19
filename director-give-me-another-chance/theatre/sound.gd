extends AudioStreamPlayer
## 主播放器管配乐，子声道留给动作。幕间暂停和静音同时作用于两者。
const LEVELS := {"scattered_claps":-17.0,"gasp":-12.0,"hush":-14.0,"pencil":-13.0,"shelf":-15.0,
	"heel_pair":-12.0,"slip":-16.0,"start_whistle":-16.0,"hoist":-13.0,
	"overture":-15.0,"practice":-18.0,"score":-15.0,"score_b":-16.0,
	"laugh":-5.0,"clap":-1.0,"director":-3.0,"actor":-7.0,
	"tap":-16.0,"tick":-17.0,"step":-15.0,"thud":-10.0,"bow":-12.0,
	"knock":-10.0,"latch":-12.0,"slide":-12.0,"tear":-8.0,"curtain":-11.0,
	"wind":-5.0,"paper":-10.0,"pop":-16.0,"chime":-15.0}
const TRACKS := ["overture","practice","score","score_b"]
const GAP := {"scattered_claps":2.3,"gasp":2.8,"hush":5.0,"pencil":2.0,"shelf":0.16,
	"heel_pair":0.5,"slip":0.6,"start_whistle":2.0,"hoist":0.7,
	"step":0.105,"thud":0.25,"actor":0.115,"clap":2.8,"laugh":2.8,"director":0.7,"tick":0.065}
@export var clips: Dictionary[String, AudioStream] = {}
var track := ""
var elapsed := 0.0
var next := {}
var duck := 0.0
var enabled := true:
	set(value):
		enabled = value
		if not value:
			stop()
			for player in get_children(): player.stop()
			next.clear()
		elif not track.is_empty(): music(track)

func _ready() -> void:
	for key: String in LEVELS:
		var path := "res://theatre/audio/" + key
		path += ".mp3" if key in TRACKS or key in ["actor","director","laugh","clap"] else ".wav"
		if ResourceLoader.exists(path): clips[key] = load(path)
	for i in 10: add_child(AudioStreamPlayer.new())

func music(key: String) -> void:
	track = key
	if not enabled or not clips.has(key):
		stop()
		return
	if stream==clips[key] and playing: return
	stream = clips[key]
	if stream is AudioStreamMP3: stream.loop = true
	volume_db = -44
	play()

func _process(dt: float) -> void:
	if stream_paused: return
	elapsed += dt
	duck = maxf(0,duck-dt)
	if not playing or track.is_empty(): return
	var target := mix_level()
	volume_db = move_toward(volume_db,target,dt*(85 if target<volume_db else 38))

func mix_level() -> float:
	var stage = get_parent()
	var target: float = LEVELS[track]
	if stage.detail.visible or duck>0: target -= 6.0
	if not stage._pending.is_empty() and not stage._break and stage._pending in ["start","perform","curtain","menu"]: target -= 26.0
	if stage.farewell: target -= 62*smoothstep(1.1,5.8,stage.farewell.elapsed)
	return target

func cue(key: String, pitch := 1.0, gain := 0.0) -> void:
	if not enabled or not clips.has(key) or elapsed<next.get(key,0.0): return
	var channel: AudioStreamPlayer
	for player in get_children():
		if player.stream==clips[key] and key in ["actor","director","laugh","clap"]:
			channel = player
			break
		if not player.playing and not channel: channel = player
	if not channel: return
	next[key] = elapsed+GAP.get(key,0.0)
	if key in ["actor","director","chime","knock"]: duck = maxf(duck,0.62 if key!="director" else 1.4)
	channel.stream = clips[key]
	channel.volume_db = LEVELS.get(key,-7.0)+gain
	channel.pitch_scale = pitch*(randf_range(0.94,1.08) if key in ["actor","step","paper","thud"] else 1.0)
	channel.play()
