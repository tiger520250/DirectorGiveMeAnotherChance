extends RefCounted
## Each actor uses their own vocabulary, reading memory and mouth.
const Speech=preload("res://actors/speech.gd")
const Lines=preload("res://workshop/core/lines.gd")
const Schema=preload("res://workshop/core/schema.gd")
var playing:={}
var notes:={}
var memories:={}

func reset(opening:Dictionary) -> void:
	playing.clear()
	notes.clear()
	memories.clear()
	for role in opening.actors:
		memories[role.role]=role.get("words",{}).duplicate(true)

func stop(key:String,body,restore:=true) -> void:
	if playing.has(key) and restore:
		body.rig.expression.jaw=playing[key].rest
		body.rig.expression.notify_animated()
	playing.erase(key)
	notes.erase(key)

func _prepare(play,key:String,body,cue:Dictionary) -> bool:
	var asset:=Schema.find(play.book.assets,cue.id)
	if asset.get("kind")!="line" or not Lines.allows(asset.data,key) or not play._enabled_line(asset.data):
		notes[key]="此时不能说这句台词"
		return false
	var memory:Dictionary=memories.get(key,{})
	var words:Array=asset.data.words
	if asset.data.get("mode")=="bank" and asset.data.get("match")=="keywords": words=asset.data.keywords
	for word in words:
		if not Lines.unlocked(asset.data,word,memory):
			var lock:Dictionary=asset.data.get("locks",{}).get(word,{})
			notes[key]="等待读到「%s」"%lock.get("clue",word)
			return false
	var line:=Speech.new()
	line.use_script([asset.data],memory)
	for word in words:
		if not line.choose(word): return false
	line.choices()
	if not line.terminal or not Lines.heard(asset.data,line.words,memory): return false
	playing[key]={"cue":cue,"line":line,"time":-0.24,"rest":body.rig.expression.jaw,"name":asset.name,"done":false}
	return true

func advance(play,key:String,body,cue:Dictionary,dt:float) -> void:
	if cue.is_empty() or playing.get(key,{}).get("cue",{})!=cue: stop(key,body)
	if cue.is_empty(): return
	if not playing.has(key) and not _prepare(play,key,body,cue): return
	var state:Dictionary=playing[key]
	if state.done: return
	var line:Speech=state.line
	state.time+=dt
	if state.time<0: return
	if line.spoken==0 or state.time>=0.32:
		state.time=0.0
		if line.spoken==line.words.size():
			body.rig.expression.jaw=state.rest
			body.rig.expression.notify_animated()
			state.done=true
			notes[key]="说完「%s」"%state.name
			play.accept_line(key,cue.id,line,memories.get(key,{}))
			return
		line.spoken+=1
		var text:="".join(line.words.slice(0,line.spoken))
		notes[key]="说台词 %d / %d · %s"%[line.spoken,line.words.size(),text]
		play.perform_word(key,text)
	var emphasis:=0.72 if line.spoken%2==1 else 0.49
	body.rig.expression.jaw=lerpf(state.rest,emphasis,sin(PI*clampf(state.time/0.32,0.0,1.0)))
	body.rig.expression.notify_animated()
