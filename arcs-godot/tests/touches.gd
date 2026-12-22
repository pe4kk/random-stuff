extends SceneTree
# le vrai jeu, avec de vraies touches : 1er saut backflip + grab, puis images dans -- préfixe
func _initialize() -> void:
	var m = load("res://main.tscn").instantiate(); root.add_child(m); await process_frame
	m.menu.close(); var o: String = OS.get_cmdline_user_args()[0]; var s: Skier = m.skier; var k: Dictionary = m._kicks[12]
	var f := Vector3(sin(k.yaw), 0, cos(k.yaw)); m._depart(Vector3(k.x - f.x * 18.0, 0, k.z - f.z * 18.0), k.yaw); s.vel = f * 20.0; m._hint_t = 60.0
	Input.action_press("jump"); var n := 0; var down := 0
	for i in 2000:
		await process_frame
		if down == 0 and (not s.grounded or Vector2(s.pos.x - k.x, s.pos.z - k.z).dot(Vector2(f.x, f.z)) > -0.5): Input.action_release("jump"); down = 1
		if down >= 1 and not s.grounded:
			if s.air_time > 0.12 and down == 1: Input.action_press("brake"); down = 2
			if s.air_time > 0.5 and down == 2: Input.action_press("jump"); down = 3
			if s.flip < -4.5 and down == 3: Input.action_release("jump"); Input.action_release("brake"); down = 4
			if (n == 0 and s.flip < -1.6) or (n == 1 and s.flip < -3.6): await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s_%d.png" % [o, n]); n += 1
		if s.grounded and down >= 2 and (s.jump_info.has("trick") or s.crash_t > 0.0):
			for q in 5: await process_frame
			await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s_%d.png" % [o, n]); print("TOUCHES ", s.jump_info, " run ", m.run.get("style"), " ", s.crash_msg); break
	quit()
