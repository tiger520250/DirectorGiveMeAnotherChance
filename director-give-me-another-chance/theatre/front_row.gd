extends Node2D
## 固定前排只绘制一次，随台上的表演切换反应。
const GOLD := Color("ffbf39")
const PAPER := Color("fff0bf")
@onready var theatre = get_parent().get_parent()

func _draw() -> void:
	if not theatre or not theatre.is_node_ready(): return
	var m = theatre.marquee
	var watching: bool = theatre.menu and not theatre.guide
	var reaction := maxf(m.flash/0.38,m.costume/0.58) if watching else 0.0
	get_parent().motion.seats(self,theatre.time,reaction,watching and m.tracking,
		null if theatre.menu else theatre.show_run.reception)
