extends SceneTree

# Runs every radio message of the missions through the HUD: the voice has to exist, the text has to pass the whole window and the
# message has to end. With --shots=FOLDER it saves pictures of the HUD in a few states. Needs the exported assets.
var _failed := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var hud := Hud.new()
	root.add_child(hud)
	await process_frame
	var spoken: Array = []
	hud.spoken.connect(func(number: int) -> void: spoken.append(number))
	var count := 0
	for member in Assets.json("missions")["data"]:
		for e in member["events"]:
			if int(e[0]) != Mission.MESSAGE or int(e[3]) != Mission.ENGLISH:
				continue
			count += 1
			spoken.clear()
			hud.say(int(e[1]), e[2])
			var ticks := 0
			while hud._state != 0 and ticks < 3000:
				hud.tick()
				ticks += 1
			var wanted: int = Hud.MESSAGE_WAIT + 1 + Hud.MESSAGE_STAY + ceili((Hud.MESSAGE.size.x + maxf(str(e[2]).length() * 12.0 - Hud.MESSAGE.size.x, 0.0)) / Hud.MESSAGE_STEP)
			if spoken != [int(e[1])] or absi(ticks - wanted) > 2:
				_report("message %d took %d ticks instead of %d, voices %s" % [e[1], ticks, wanted, spoken])
			if not FileAccess.file_exists(Assets.path("audio/voices/radio_%02d.ogg" % int(e[1]))):
				_report("message %d has no voice" % int(e[1]))
	print(count, " messages")
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--shots="):
			await _shots(hud, argument.trim_prefix("--shots="))
	print("hud_check: ", "ok" if _failed == 0 else "%d failed" % _failed)
	quit(0 if _failed == 0 else 1)


func _shots(hud: Hud, folder: String) -> void:
	hud.say(22, "HQ to all stations, HQ to all stations.  Juvenile skaters have been spotted")
	hud.score = 12345678
	hud.ticks_left = 1799
	hud.cans = 13
	hud.health = 80
	hud.got(41)
	for i in 100:
		hud.tick()
		if i in [10, 30, 70]:
			hud.cans = 13 if i == 10 else 7
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/hud_%03d.png" % [folder, i])


func _report(text: String) -> void:
	print("   ", text)
	_failed += 1
