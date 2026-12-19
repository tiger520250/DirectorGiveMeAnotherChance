extends "res://theatre/sound.gd"
## 同一个工坊只有一台播放器。剧库、桌面、素材浮层共享，试演由正式舞台接手。
const KEY := &"workshop_audio"

static func find_player(host:Node) -> AudioStreamPlayer:
	var node := host
	while node:
		if node.has_meta(KEY): return node.get_meta(KEY)
		node = node.get_parent()
	return null

static func mount(host:Control, audible:=true) -> AudioStreamPlayer:
	var existing := find_player(host)
	if existing: return existing
	var desk = new()
	host.set_meta(KEY,desk)
	host.add_child(desk)
	desk.enabled = audible and DisplayServer.get_name()!="headless"
	desk.music("practice")
	host.visibility_changed.connect(desk._sync)
	desk._sync()
	desk._watch(host)
	return desk

func _exit_tree() -> void:
	enabled = false
	stream = null
	for voice in get_children(): voice.stream = null

func section(key:String) -> void:
	if key==track or not TRACKS.has(key): return
	music(key)
	_sync()

func mix_level() -> float:
	return LEVELS[track] - (7.0 if duck>0 else 2.0)

func _sync() -> void:
	stream_paused = not get_parent().is_visible_in_tree()
	if stream_paused:
		for channel in get_children(): channel.stop()

func _watch(node:Node) -> void:
	if node is CanvasLayer:
		if node.layer!=80: return
	elif not node is Control: return
	if node is BaseButton:
		if node is Button: preload("res://workshop/ui/playbill_art.gd").bind_button(node)
		if not node.pressed.is_connected(_click.bind(node)): node.pressed.connect(_click.bind(node))
		return
	if node is LineEdit or node is TextEdit or node is GraphEdit: return
	if node.child_entered_tree.is_connected(_watch): return
	node.child_entered_tree.connect(_watch)
	for child in node.get_children(): _watch(child)

func _click(button:BaseButton) -> void:
	if stream_paused: return
	var key:String=button.get_meta(&"cue","tick")
	if key=="tick" and button is Button:
		var caption:String=button.text
		if caption in ["撤销","重做","复制","粘贴","刷新"]: key="shelf"
		elif caption.begins_with("＋") or caption in ["定格为目标","更新目标"]: key="pop"
		elif caption in ["开场布置","剧情连线","剧情片段","全部","示范","我的作品","试演记录","试演设置","改编","编辑","查看判定"]: key="paper"
		elif caption in ["从头开始","当前幕","自由试演","选中事件","正式演出"]: key="curtain"
	if key!="": cue(key,1.0,-5.0)

func actor(host:Control, body:Node) -> void:
	_watch(host)
	body.hit_floor.connect(func(): cue("thud"))
	body.landed.connect(func(_part,_a,_b): cue("step"))
	cue("paper",1.0,-4.0)
