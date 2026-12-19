@tool
extends RefCounted
## A path is an ordered list of tokens. A bank permits any order, including repeated words.
const MAX_WORDS := 12
const MAX_LENGTH := 32
const CAPACITY := 7
const MODES := {"path":"按词序说","bank":"自由组词"}
const MATCH := {"exact":"完整句子","keywords":"包含全部关键词"}

static func split(text: String) -> Array:
	return Array(text.replace("　"," ").replace("\t"," ").replace("\n"," ").split(" ",false))

static func issue(data: Dictionary) -> String:
	if not data.get("events",[]) is Array or not data.get("role","") is String: return "台词适用范围无效"
	if not MODES.has(data.get("mode","path")) or not MATCH.has(data.get("match","exact")): return "台词模式无效"
	if not data.get("words") is Array or data.words.is_empty(): return "请填写台词，用空格分开词语"
	if data.words.size()>MAX_WORDS: return "一句最多 12 个词"
	var vocab := {}
	for word in data.words:
		if not word is String or word=="翻页›" or word.strip_edges()=="" or word.length()>6 or split(word)!=[word]: return "每个气泡请写 1 至 6 个字"
		vocab[word]=true
	if "".join(data.words).length()>MAX_LENGTH: return "一句最多 32 个字"
	if data.get("mode")=="bank" and vocab.size()>CAPACITY: return "自由词库最多 7 个不同的词"
	if not data.get("locks",{}) is Dictionary: return "阅读解锁条件无效"
	for token in data.get("locks",{}):
		var rule = data.locks[token]
		if not vocab.has(token) or not rule is Dictionary or not rule.get("letter") is String or rule.letter.is_empty() or not rule.get("clue") is String or rule.clue.is_empty(): return "请为受限词选择信件和线索"
	if data.get("match")=="keywords":
		if not data.get("keywords") is Array or data.keywords.is_empty(): return "请指定关键词"
		for key in data.keywords:
			if not vocab.has(key): return "关键词必须来自台词气泡"
	return ""

static func allows(data: Dictionary, role: String) -> bool:
	return data.get("role","") in ["",role]

static func matches(data: Dictionary, tokens: Array) -> bool:
	if issue(data)!="" or tokens.is_empty(): return false
	if data.get("mode","path")=="path" and tokens!=data.words: return false
	if data.get("mode")=="bank" and not tokens.all(func(word): return data.words.has(word)): return false
	if data.get("match","exact")=="exact": return tokens==data.words
	for key in data.keywords:
		if not tokens.has(key): return false
	return true

static func unlocked(data: Dictionary, token: String, memory: Dictionary) -> bool:
	var lock = data.get("locks",{}).get(token)
	return not lock or memory.get(lock.letter,{}).has(lock.clue)

static func options(sources: Array, tokens: Array, memory: Dictionary) -> Dictionary:
	var result := {"choices":[],"known":{},"terminal":false}
	for data in sources:
		var path: Array = data.words
		var bank: bool = data.get("mode")=="bank"
		if bank:
			if not tokens.all(func(t): return path.has(t)): continue
		elif tokens.size()>path.size() or path.slice(0,tokens.size())!=tokens: continue
		if not tokens.all(func(t): return unlocked(data,t,memory)): continue
		if not tokens.is_empty() and (bank or tokens.size()==path.size()): result.terminal = true
		if tokens.size()>=MAX_WORDS: continue
		var next: Array = path if bank else path.slice(tokens.size(),tokens.size()+1)
		for token in next:
			if "".join(tokens).length()+token.length()>MAX_LENGTH: continue
			if not result.choices.has(token): result.choices.append(token)
			if unlocked(data,token,memory): result.known[token] = true
	return result

static func heard(data: Dictionary, tokens: Array, memory: Dictionary) -> bool:
	if not matches(data,tokens): return false
	for token in tokens:
		if not unlocked(data,token,memory): return false
	return true

static func exposed(letter,seen: Array,clue: String) -> bool:
	if clue=="" or seen.size()<=letter.lines.size(): return false
	for i in letter.lines.size():
		var text: String = letter.lines[i]
		var at := text.find(clue)
		while at>=0:
			if seen[i+1].size()>=at+clue.length() and not seen[i+1].slice(at,at+clue.length()).has(0): return true
			at = text.find(clue,at+1)
	return false
