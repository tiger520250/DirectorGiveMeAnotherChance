extends "res://props/interactive/slate_view.gd"
## 保留普通场记板的单次击打；节拍版在合板的瞬间判定，松手提交。
var age := 0.0
var hits := 0
var misses := 0
var struck := false
var good := false
var notice := 0.0

func hint() -> String:
	return "这两声得落在拍子上。拖着金圈往下压，等白点走进金格子，正好合板！松手，再来一声。"

func cursor() -> float:
	return sin(age*2.85-1.5)*235

func target() -> float:
	return -78.0 if hits==0 else 98.0

func in_time() -> bool:
	return absf(cursor()-target())<64+minf(14*misses,60)

func advance_prop(dt: float) -> void:
	var was := in_time()
	age+=dt
	notice=maxf(0,notice-dt)
	if not was and in_time(): theatre.sound.cue("tick",1.3)

func move(point: Vector2) -> void:
	if not grabbed or struck: return
	var axis := point+contact_offset-PIVOT
	if axis.x<80: return
	angle=clampf(axis.angle(),OPEN,0)
	if angle>=-0.025:
		struck=true
		good=in_time()

func finish(_point: Vector2) -> void:
	if not struck: return
	if good:
		hits+=1
		clapped=hits==2
		notice=0
		theatre.sound.cue("thud",1.0+hits*0.14)
	else:
		misses+=1
		notice=0.68
		theatre.sound.cue("knock",0.82)

func cancel() -> void:
	super()
	struck=false
	if not clapped: angle=OPEN

func perform_step(dt: float) -> void:
	advance_prop(dt)
	if in_time():
		press(handle())
		move(handle()+Vector2.DOWN*244)
		finish(handle())
		cancel()

func _draw() -> void:
	paint_slate()
	var width := 64+minf(14*misses,60)
	draw_rect(Rect2(-302,99,604,91),Art.INK)
	draw_line(Vector2(-255,144),Vector2(255,144),Art.PAPER,5)
	draw_rect(Rect2(target()-width,124,width*2,40),Art.GOLD)
	var dot := Vector2(cursor(),144)
	draw_circle(dot,19,Art.INK)
	draw_circle(dot,13,Art.PAPER)
	var line := "拖金圈往下压，白点进金格子时合板"
	if notice>0: line="这声没赶上拍子，等白点回来！"
	if in_time(): line="趁这一拍，往下压！" if grabbed or hits>0 else "就这会儿！拖住金圈，往下打！"
	if struck: line="板合上了，松手！"
	draw_string(theatre.hud.heavy,Vector2(-396,271),"%d / 2    "%hits+line,HORIZONTAL_ALIGNMENT_CENTER,792,29,Art.PAPER)
