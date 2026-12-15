extends Resource
## 剧目保存节目单、舞台配置与角色事件；每轮进度归 Take 和 Performance。
@export var title := ""
@export var lead := ""
@export var partner := ""
@export var notes: PackedStringArray
@export var scenery: PackedStringArray
@export var partner_mark := 2015.0
@export var line := ""
## 演出单和嘴部特写共用本剧的说话意图；分支按搭档的回应更新。
@export var speaking_cues: Dictionary = {}
@export var late_lines: Dictionary = {}
@export var headlines: Dictionary = {}
@export var token := "Letter"
@export var doorstep: Dictionary = {}
@export var paths: PackedStringArray
@export var moods := PackedStringArray(["难过","担心"])
@export var signature := "caught"
## 追问按本场的剧情节点索引。每条答复可以接下一问、收戏或回到原剧本事件。
@export var followups: Dictionary = {}
@export var roles: Dictionary = {}
