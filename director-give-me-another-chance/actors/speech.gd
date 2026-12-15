extends RefCounted
## One vocabulary shared by the letter and the bubble branches.
## Paths are alternatives, not a script the player must complete.
const PATHS := [
	"他 不会 回来 了", "他 还 活着", "他 回来 了", "他 不会 去 车站 了",
	"他 去 车站 了", "他 把 返程 的 车票 留给 了 我", "他 还 等 我",
	"我 不会 回来 了", "我 还 活着", "我 去 车站 等 他", "我 还 等 他",
	"请 别 再 去 车站 等 他 了", "请 回来", "请 等 我", "请 别 等 他 了",
	"别 再 去 车站 了", "别 去 车站", "别 等 我 了", "别 回来",
	"回来 了", "回来 等 我", "等 他 回来", "等 我 回来", "等 他 去 车站"
]
var branches := {}
var known := {}
var words: Array[String] = []
var spoken := 0


func _init() -> void:
	build(PATHS)

func build(paths, revealed := false) -> void:
	branches.clear()
	known.clear()
	for path in paths:
		var prefix := ""
		for word in path.split(" "):
			if revealed: known[word] = true
			if not branches.has(prefix): branches[prefix] = []
			if not word in branches[prefix]: branches[prefix].append(word)
			prefix += word


func add_phrase(phrase: String) -> void:
	var prefix := ""
	for word in phrase.split(" "):
		known[word] = true
		if not branches.has(prefix): branches[prefix] = []
		if word not in branches[prefix]: branches[prefix].append(word)
		prefix += word

func remember(memory: Dictionary) -> void:
	known.clear()
	for letter in memory:
		if not is_instance_valid(letter): continue
		var seen: Array = memory[letter]
		for i in letter.lines.size():
			# Row 0 is the salutation, not part of the letter body.
			var line: String = letter.lines[i]
			var mask: PackedByteArray = seen[i+1]
			for options in branches.values():
				for word in options:
					if known.has(word): continue
					var j := line.find(word)
					while j >= 0:
						if not mask.slice(j,j+word.length()).has(0):
							known[word] = true
							break
						j = line.find(word,j+1)


func choices() -> Array:
	if spoken < words.size(): return branches.get("".join(words),[])
	return branches.get("".join(words),branches[""])


func choose(word: String) -> bool:
	if not known.has(word) or not word in choices(): return false
	if not branches.has("".join(words)):
		if spoken < words.size(): return false
		clear()
	words.append(word)
	return true


func undo() -> void:
	if spoken < words.size(): words.pop_back()


func clear() -> void:
	words.clear()
	spoken = 0

