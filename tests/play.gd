extends Node
## Run in a dedicated save slot. Exercise the real scene and GUI event dispatch.

const MAIN := preload("res://scenes/main.tscn")
var failures := 0


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		print("PLAYTEST FAIL: ", message)


func _ready() -> void:
	if not "--regression-test" in OS.get_cmdline_user_args() or GS.save_path == GS.SAVE_PATH:
		get_tree().quit(1)
		return
	run.call_deferred()


func run() -> void:
	# 无窗口后端可能忽略 --resolution，显式设置并验证实际的逻辑画布。
	var landscape := "--landscape" in OS.get_cmdline_user_args()
	var expected := Vector2i(1280, 720) if landscape else Vector2i(720, 1280)
	get_window().size = expected
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	get_window().content_scale_size = expected
	GS.reset_all()
	GS.tutorial_done = true
	GS.year = 7
	GS.era_seen = 3
	GS.year_time = 450.0
	GS.year_sent = 1200
	GS.year_cancelled = 35
	GS.levels["dispatch"] = 2
	GS.save_game()
	GS.load_game()
	var game = MAIN.instantiate()
	add_child(game)
	check(GS.year_spawned == 1235, "cancelled passengers returned after loading")
	await get_tree().process_frame
	await get_tree().process_frame
	var hud: Hud = game.hud
	var sim: StationSim = game.sim
	print("PLAYTEST viewport=", hud.vp_size)
	check(hud.vp_size == Vector2(expected), "wrong layout size")
	check(not sim.rush_active, "replayed the morning rush after loading")
	GS.train_clock = sim.dwell_time() + 0.1
	sim.train_present = false
	check(sim.call_train(), "test dispatch unavailable")
	check(not sim.call_train() and sim.calls_left == 1, "double tap spent two dispatches")
	GS.save_game()
	game.free()
	GS.load_game()
	game = MAIN.instantiate()
	add_child(game)
	hud = game.hud
	sim = game.sim
	await get_tree().process_frame
	await get_tree().process_frame
	check(sim.calls_left == 1, "reloading restored spent dispatches")
	hud.quick_speed.pressed.emit()
	check(sim.speed_mult == 2.0, "quick speed button")
	sim.press(sim.gate_pos(0))
	check(sim.held_gate == 0, "cannot start holding gate")
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = hud.top.get_global_rect().get_center()
	get_viewport().push_input(up, true)
	check(sim.held_gate == -1, "gate stuck when released over HUD")
	sim.press(sim.gate_pos(0))
	game.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(sim.held_gate == -1, "gate stuck after focus loss")
	check(hud.gear_menu.visible, "focus loss did not pause")
	if not hud.gear_menu.visible:
		hud._toggle_gear()
	var t := GS.year_time
	await get_tree().process_frame
	await get_tree().process_frame
	check(GS.year_time == t, "clock advanced in settings")
	game.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await get_tree().process_frame
	check(GS.year_time > t, "did not resume")
	hud.open_talents()
	t = GS.year_time
	await get_tree().process_frame
	check(GS.year_time == t, "clock advanced during talent selection")
	game.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	check(not hud.talents.visible and sim.is_processing(), "back from talents")
	GS.year_time = sim.year_length()
	sim._end_year()
	var xq := GS.xiangqing
	var sent := GS.total_sent_home
	var rep := GS.reputation
	game.free()
	GS.history = []
	GS.load_game()
	game = MAIN.instantiate()
	add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame
	check(game.hud.settle.visible and not game.sim.running, "settlement not restored")
	check(GS.xiangqing == xq, "repeated reward %d / %d" % [GS.xiangqing, xq])
	check(GS.total_sent_home == sent, "repeated passengers")
	check(is_equal_approx(GS.reputation, rep), "incorrect reputation %.8f / %.8f" % [GS.reputation, rep])
	check(GS.history.size() == 1, "year settled twice")
	var summary: Control = game.hud.settle_holder.get_child(0)
	check(game.hud.vp_size == Vector2(expected), "settlement layout size")
	check(Rect2(Vector2.ZERO, game.hud.vp_size).encloses(summary.get_global_rect()),
			"settlement overflows the viewport")
	check(is_equal_approx(GS.sent_pct(GS.history.back()), 100.0 * 1200 / (GS.year_demand() - 35)),
			"cancelled passengers counted in delivery rate")
	game._next_year(game.hud.pending_grant)
	check(GS.year == 8 and game.sim.running, "cannot advance from restored settlement")
	check(game.sim.active_count == 0 and game.sim.render_limit == 0, "stale crowd after year change")
	game._toggle_railing()
	game._reset()
	check(not game.railing_mode and not game.hud.upg_cards["dispatch"]["card"].visible,
			"era or railing controls survived reset")
	game.free()
	GS.money = 456
	GS.save_game()
	GS.money = 789
	GS.save_game()
	var broken := FileAccess.open(GS.save_path, FileAccess.WRITE)
	broken.store_string("{")
	broken.close()
	GS.load_game()
	check(GS.recovered_save and GS.money == 456, "damaged save did not recover")
	GS.save_game()
	GS.load_game()
	check(not GS.recovered_save and GS.money == 456, "recovered data not saved")
	var malformed := FileAccess.open(GS.save_path, FileAccess.WRITE)
	malformed.store_string('{"year":7,"settings":{"music":[]}}')
	malformed.close()
	GS.load_game()
	check(GS.recovered_save and GS.money == 456, "invalid settings did not trigger recovery")
	Sfx.stop_all()
	await get_tree().process_frame
	print("PLAYTEST PASS" if failures == 0 else "PLAYTEST failures=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)
