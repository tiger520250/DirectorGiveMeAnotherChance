extends Resource
## 点序：手、脚、膝、肘、头、胸、胯、肩、腿根。横坐标相对胯，纵坐标相对舞台。
@export var id: StringName
@export var title: String
@export var version := 1
@export var threshold := 0
@export var seconds := 0.0
@export var points: PackedVector2Array
@export var required: Array[int] = []
@export var allowed: Array[int] = []
@export var hint := ""
@export var inverted := false
@export var min_split := 0.0
@export var max_split := 180.0
