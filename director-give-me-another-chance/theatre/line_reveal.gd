extends RefCounted
## 只控制显示。剧本判定、搭档听到的台词和原来的时限仍用全文。
var text := ""
var count := 0
var _beat := 0.0
var _due := 0.0

func _weight(ch: String) -> float:
	if ch in "。！？!?；…": return 3.2
	if ch in "，、：,": return 2.1
	return 1.0

func start(line: String, duration: float, append := false) -> void:
	var continuing := append and not text.is_empty() and line.begins_with(text)
	if not continuing: count = mini(1,line.length())
	text = line
	var beats := 0.0
	for i in range(maxi(0,count-1),text.length()-1): beats += _weight(text[i])
	_beat = minf(0.078,duration*0.58/maxf(1,beats))
	if not continuing or _due<=0: _due = _beat
	if _beat<=0: finish()

func advance(dt: float) -> void:
	if count>=text.length(): return
	_due -= dt
	while _due<=0 and count<text.length():
		_due += _beat*_weight(text[count])
		count += 1

func finish() -> void:
	count = text.length()
	_due = 0

func partial() -> String:
	return text.left(count)
