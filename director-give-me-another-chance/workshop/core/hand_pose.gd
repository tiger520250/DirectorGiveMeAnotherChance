@tool
extends RefCounted
## 以持物手为基准，换手后无需重写分支。共用物品和个人副本都按实际持有人采样。
const NAMES:={"held":"手掌持有","present":"持物手举到胸前","heart":"另一只空手放心口","signal":"另一只空手举到脸旁"}
static func collect(facts:Array,body,item,id:String,key:String) -> void:
	if body.fallen or item.required_hands!=1: return
	var hand:int=item.guest_hand if item.grips.is_empty() else item.grips[0]
	if hand not in [0,1] or not body.carrying[hand]: return
	var base:={"kind":"hand_prop","ref":id,"role":key}
	facts.append(base.merged({"value":"held"}))
	if body.controls[hand].y<body.rig.position.y-65:
		facts.append(base.merged({"value":"present"}))
	var free:=1-hand
	if body.carrying[free] or body.pinned[free]: return
	var point:Vector2=body.controls[free]
	if point.distance_to(body.controls[body.CHEST])<=54:
		facts.append(base.merged({"value":"heart"}))
	if point.y<=body.controls[body.HEAD].y+38:
		facts.append(base.merged({"value":"signal"}))
