extends SceneTree

const Part = preload("res://actors/body_part.gd")
const PREVIEW := preload("res://actors/wardrobe.tscn")


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	var preview := PREVIEW.instantiate()
	root.add_child(preview)
	await process_frame
	var actor: ActorRig = preview.get_node("Actor")
	var poses := {}
	for joint in actor.find_children("*", "Node2D"):
		if not joint is Sprite2D:
			poses[joint] = joint.global_transform
	var sprites := actor.find_children("Art", "Sprite2D")
	assert(sprites.size() == 14 and poses.size() == 15)
	for joint in poses:
		assert(joint is Part)
	for chain in actor.arms + actor.legs:
		assert(chain.pose == chain.middle.pose and chain.pose == chain.tip.pose)
	assert(actor.arms[0].pose != actor.legs[0].pose)
	var original := actor.skin
	var target := actor.get_global_transform_with_canvas().origin
	for costume in ["mime", "velvet"]:
		assert(actor.skin.resource_path.ends_with(costume + ".tres"))
		for joint in poses:
			assert(poses[joint].is_equal_approx(joint.global_transform))
		for part in sprites:
			assert(part.texture != null)
		for path in ["Chest/%sShoulder/Elbow", "Chest/%sShoulder/Elbow/Wrist", "%sHip/Knee", "%sHip/Knee/Ankle"]:
			var left: Node2D = actor.get_node(path % "Left")
			var right: Node2D = actor.get_node(path % "Right")
			assert(is_equal_approx(left.position.length(), right.position.length()))
			assert(left.global_position.is_equal_approx(Vector2(2.0 * target.x - right.global_position.x, right.global_position.y)))
		if DisplayServer.get_name() != "headless" and OS.get_cmdline_user_args().size() == 1:
			await RenderingServer.frame_post_draw
			var out := OS.get_cmdline_user_args()[0].path_join(costume + ".png")
			assert(root.get_texture().get_image().save_png(out) == OK)
		var click := InputEventMouseButton.new()
		click.pressed = true
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = target
		preview._unhandled_input(click)
	assert(actor.skin == original)
	var custom := original.duplicate() as ActorSkin
	actor.skin = custom
	custom.hand = GradientTexture2D.new()
	assert(actor.get_node("Chest/LeftShoulder/Elbow/Wrist/Art").texture == custom.hand)
	assert(actor.get_node("Chest/RightShoulder/Elbow/Wrist/Art").texture == custom.hand)
	assert(custom.hand != original.hand)
	print("PASS: two costumes, 14 sprites, symmetric joints, unchanged pose, live hand swap")
	quit()
