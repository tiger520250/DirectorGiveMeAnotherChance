@abstract
extends Node2D
## 特写容器把舞台坐标转换为局部坐标。取消手势后仍可继续操作。
@abstract func press(point: Vector2) -> void
@abstract func move(point: Vector2) -> void
@abstract func cancel() -> void
@abstract func complete() -> bool
