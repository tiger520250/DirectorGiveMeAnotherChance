@tool
extends RefCounted
## 复用舞台搭档的内置表演；表达性演出不用于通过玩家动作判定。
const LABELS:={"look":"看向对方","listen":"倾听","wave":"挥手","concern":"担忧","cheer":"欢呼","sad":"难过","bow":"鞠躬","curtsy":"屈膝礼","clap":"鼓掌","stagger":"摇摇欲坠","collapse":"摔倒"}
const TASKS:={"approach":"走到身边","follow":"跟随搭档","give":"递出手中道具","receive":"接过对方的道具"}
static func supported(value:Variant) -> bool:
	return TASKS.has(value) or LABELS.has(value)
