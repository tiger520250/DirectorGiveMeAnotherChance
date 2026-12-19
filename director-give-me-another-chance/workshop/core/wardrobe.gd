@tool
extends RefCounted
## A book names a catalogue entry; never load a resource path from user data.
const LABELS={"":"演员自选","mime":"白脸默剧","velvet":"红黑菱格"}
const INDEX={"mime":0,"velvet":1}
static func resolve(actors:Array,role:String,preferred:int) -> int:
	for entry in actors:
		if entry.role==role: return INDEX.get(entry.get("skin",""),preferred)
	return preferred
