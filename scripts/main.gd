extends Node2D
## 入口：搭建世界（车站 + 人群）、相机适配竖屏/横屏、输入、护栏拖拽、年终结算。

## 镜头要装下的世界范围：车站 720×960，往上露一截天空（站名牌），往下露出入口横幅。
const WORLD_RECT := Rect2(0, -70, 720, 1070)

var sim: StationSim
var view: Node2D
var dyn_view: Node2D
var overlay: Node2D
var glow: Node2D
var ambient: CanvasModulate
var cam: Camera2D
var hud: Hud

var cam_base := Vector2.ZERO
var shake := 0.0            # “创伤值” 0–1：震屏幅度 ∝ shake²，每秒衰减 SHAKE_DECAY
const SHAKE_DECAY := 1.6
const SHAKE_MAX_PX := 22.0  # 屏幕像素，shake=1、强度 100% 时
const SHAKE_MAX_ROT := 0.035
var _shake_t := 0.0
var _hitstop_until := 0.0   # 真实时间（毫秒）
var _last_hitstop := 0.0
var railing_mode := false
var dragging := false
var drag_start := Vector2.ZERO
var selftest := false


func _ready() -> void:
	if "--export-theme" in OS.get_cmdline_user_args():
		print("THEME export: ", UITheme.export_tres())
	RenderingServer.set_default_clear_color(UITheme.BG_CLEAR)
	var SV := preload("res://scripts/station_view.gd")
	view = SV.new()
	view.mode = "static"
	add_child(view)
	dyn_view = SV.new()
	dyn_view.mode = "dynamic"
	add_child(dyn_view)
	sim = StationSim.new()
	add_child(sim)
	glow = SV.new()
	glow.mode = "glow"
	glow.z_index = 8
	add_child(glow)
	overlay = SV.new()
	overlay.mode = "overlay"
	overlay.z_index = 10
	add_child(overlay)
	for v in [view, dyn_view, glow, overlay]:
		v.sim = sim
	ambient = CanvasModulate.new()
	add_child(ambient)
	cam = Camera2D.new()
	cam.ignore_rotation = false
	add_child(cam)
	cam.make_current()

	hud = Hud.new()
	add_child(hud)
	hud.sim = sim
	hud.speed_pressed.connect(_cycle_speed)
	hud.railing_pressed.connect(_toggle_railing)
	hud.railing_undo_pressed.connect(_undo_railing)
	hud.next_year_pressed.connect(_next_year)
	hud.ceremony.train_cue.connect(_on_ceremony_train)
	hud.ceremony.sweep_cue.connect(func():
		Sfx.layer(["luggage", "thump", "stamp"], [0.0, 0.1, 0.25], 0.0)
		add_shake(0.35))
	hud.ceremony.finished.connect(_on_ceremony_done)
	hud.reset_pressed.connect(_reset)
	hud.gear_menu.visibility_changed.connect(_sync_pause)
	hud.talents.visibility_changed.connect(_sync_pause)
	GS.save_failed.connect(_on_save_failed)
	sim.toast.connect(hud.show_toast)
	sim.fx.connect(_on_fx)
	sim.year_ended.connect(_on_year_ended)
	sim.speed_mult = Balance.DEBUG_SPEEDS[GS.debug_speed_index]

	hud.upg_collapsed = bool(GS.settings.get("upg_collapsed", false))
	hud.layout_changed.connect(_layout)
	hud.shake_preview.connect(func(_x: float): add_shake(0.6))
	get_viewport().size_changed.connect(_layout)
	_layout()
	if GS.recovered_save:
		hud.show_toast("主存档无法读取，已从上次备份恢复")
	elif GS.year_time > 0.0:
		hud.show_toast("欢迎回来，站长！第 %d 年 · %s %s" % [GS.year, Balance.DAY_NAMES[sim.day_index()], sim.clock_text()])
	else:
		hud.show_toast("第 %d 年春运开始！点窗口卖票、按住闸机检票、点车门上车" % GS.year)
	hud.world_to_screen = func(wp: Vector2) -> Vector2: return get_canvas_transform() * wp

	if "--selftest" in OS.get_cmdline_user_args():
		selftest = true
		_run_selftest.call_deferred()
	elif _arg_value("--shot=") != "":
		selftest = true
		_run_screenshot.call_deferred(_arg_value("--shot="))
	elif "--tutorial-test" in OS.get_cmdline_user_args():
		selftest = true
		_run_tutorial_test.call_deferred()
	elif _arg_value("--balance=") != "":
		selftest = true
		_run_balance.call_deferred(_arg_value("--balance="))
	elif "--stress" in OS.get_cmdline_user_args():
		selftest = true
		_run_stress.call_deferred()
	elif "--load-test" in OS.get_cmdline_user_args():
		# 老存档兼容：不清档，直接看读进来的东西
		selftest = true
		print("LOADTEST year=%d era=%d era_seen=%d money=%.0f xq=%d talents=%s levels=%d tutorial_done=%s ceremony_due=%s" % [GS.year, GS.era(), GS.era_seen, GS.money, GS.xiangqing,
			JSON.stringify(GS.talents), GS.levels.size(), GS.tutorial_done, GS.era() > GS.era_seen])
		_quit.call_deferred()
	elif "--era-test" in OS.get_cmdline_user_args():
		selftest = true
		_run_era_test.call_deferred()
	elif not GS.pending_settlement().is_empty():
		sim.running = false
		hud.show_settlement(GS.pending_settlement(), false)
	elif GS.era() > GS.era_seen:
		# 老存档（v0.3 及以前）已经在时代二 / 三的年份：补放一次过场
		_play_ceremony.call_deferred(null)
	elif not GS.tutorial_done and GS.year == 1 and GS.year_time < 120.0:
		hud.start_tutorial.call_deferred()


func _layout() -> void:
	# 横屏时把基准分辨率换成 1280×720，文字和按钮大小与竖屏一致
	var win := get_window()
	var want := Vector2i(1280, 720) if win.size.x > win.size.y else Vector2i(720, 1280)
	if win.content_scale_size != want:
		win.content_scale_size = want
		return  # 会再次触发 size_changed
	var vp := get_viewport_rect().size
	var area := hud.layout(vp)   # HUD 摆好后，返回留给车站画面的矩形（屏幕坐标）
	var wr := WORLD_RECT
	var z := minf(area.size.x / wr.size.x, area.size.y / wr.size.y)
	z = maxf(z, 0.05)
	cam.zoom = Vector2(z, z)
	var world_center := wr.get_center()
	var area_center := area.get_center()
	cam_base = world_center - (area_center - vp * 0.5) / z
	cam.position = cam_base
	# 车站里的小字（窗口/闸机编号、排队人数）按缩放补偿，保证手机上屏幕字号 ≥ 约 13px
	sim.label_scale = clampf(0.85 / z, 1.0, 1.7)


func _process(delta: float) -> void:
	# 震屏用真实时间（不受顿帧 / 倍速影响）
	var rdt := delta / maxf(Engine.time_scale, 0.001)
	if shake > 0.0:
		shake = maxf(0.0, shake - rdt * SHAKE_DECAY)
		_shake_t += rdt
		var k := shake * shake * float(GS.settings.get("shake", 1.0))
		var amp := SHAKE_MAX_PX * k / cam.zoom.x
		# 平滑噪声（几组不同频率的正弦叠加），比纯随机抖动更“重”
		var nx := sin(_shake_t * 47.0) * 0.6 + sin(_shake_t * 83.0 + 1.3) * 0.4
		var ny := sin(_shake_t * 53.0 + 2.1) * 0.6 + sin(_shake_t * 91.0 + 0.7) * 0.4
		cam.position = cam_base + Vector2(nx, ny) * amp
		cam.rotation = sin(_shake_t * 37.0 + 0.4) * SHAKE_MAX_ROT * k
	elif cam.position != cam_base or cam.rotation != 0.0:
		cam.position = cam_base
		cam.rotation = 0.0
	if _hitstop_until > 0.0 and Time.get_ticks_msec() >= _hitstop_until:
		_hitstop_until = 0.0
		Engine.time_scale = 1.0
	# 除夕前三天（廿七、廿八、除夕）换成更快更满的锣鼓版背景音乐
	Sfx.set_intense(sim.running and sim.day_index() >= Balance.DAYS_PER_YEAR - 3)
	var f := fmod(GS.year_time, Balance.SECONDS_PER_DAY) / Balance.SECONDS_PER_DAY
	if GS.year_time >= sim.year_length():
		f = 0.999
	ambient.color = view.ambient(6.0 + f * 18.0)


func _to_world(screen_pos: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * screen_pos


func _cancel_gesture() -> void:
	sim.release()
	dragging = false
	overlay.drag_from = Vector2.INF
	overlay.drag_to = Vector2.INF


func _sync_pause() -> void:
	var paused := hud.gear_menu.visible or hud.talents.visible
	sim.set_process(not paused)
	if paused:
		_cancel_gesture()
		Engine.time_scale = 1.0
		_hitstop_until = 0.0


func _back() -> void:
	if hud.talents.visible:
		hud.talents.visible = false
	elif sim.running:
		hud._toggle_gear()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_back()
		get_viewport().set_input_as_handled()
	# 即使松手时指针在 HUD 上，仍须结束按住检票和护栏预览。
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		if dragging and not event.canceled and hud.station_area.has_point(event.position):
			_place_railing(drag_start, _to_world(event.position))
		_cancel_gesture()


func _unhandled_input(event: InputEvent) -> void:
	if not sim.running or not sim.is_processing():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var wp := _to_world(event.position)
		if event.pressed:
			if railing_mode and not _event_target_hit(wp):
				if StationSim.PLAZA_RECT.has_point(wp) or StationSim.HALL_RECT.has_point(wp):
					dragging = true
					drag_start = wp
					overlay.drag_from = wp
					overlay.drag_to = wp
				return
			sim.press(wp)
	elif event is InputEventMouseMotion and dragging:
		overlay.drag_to = _to_world(event.position)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1: _set_speed(0)
			KEY_2: _set_speed(1)
			KEY_3: _set_speed(2)
			KEY_4: _set_speed(3)
			KEY_R: _toggle_railing()


## 震屏：叠加“创伤值”（0–1），实际幅度还要乘 ⚙ 里的震屏强度
func add_shake(amount: float) -> void:
	shake = clampf(maxf(shake, amount) + amount * 0.25, 0.0, 1.0)


## 顿帧：成功点击时整个画面冻住几十毫秒（Engine.time_scale 压到 0.02），制造“打中了”的重量感。
## 普通点击 0.25 秒内最多顿一次，避免狂点时把时间拖慢；自测 / 平衡模拟时不顿帧。
func hitstop(sec: float, routine := true) -> void:
	if selftest and not ("--shot-juice" in OS.get_cmdline_user_args()):
		return
	var now := Time.get_ticks_msec()
	if routine and now - _last_hitstop < 250.0:
		return
	_last_hitstop = now
	_hitstop_until = maxf(_hitstop_until, now + sec * 1000.0)
	Engine.time_scale = 0.02


func _nearest(kind: String, at: Vector2) -> int:
	var best := -1
	var bd := INF
	var n: int = sim.window_q.size() if kind == "booth" else (sim.gate_q.size() if kind == "gate" else sim.door_q.size())
	for i in n:
		var p: Vector2 = sim.window_pos(i) if kind == "booth" else (sim.gate_pos(i) if kind == "gate" else Vector2(sim.door_pos(i).x, 60))
		var d := p.distance_to(at)
		if d < bd:
			bd = d
			best = i
	return best


## 模拟里发生的事 → 音效（多层叠加）+ 飘字/纸片/冲击波 + 弹跳 + 震屏 + 顿帧 + 手机震动（+ 教程推进）
func _on_fx(kind: String, at: Vector2, amount: float) -> void:
	match kind:
		"sell_click":
			overlay.add_bounce("booth", _nearest("booth", at - Vector2(42, 4)))
			if amount < 0.0:
				# 取票（订好票的人）/ 退票：没进账
				Sfx.layer(["stamp", "thump"], [0.0, 0.0], 0.0)
				overlay.add_popup(at, "取票", Color("bfe3ff"), 17.0)
				overlay.add_ring(at - Vector2(42, -10), 40.0, Color("bfe3ff"), 0.28, 3.5)
				add_shake(0.15)
				hitstop(0.04)
				Sfx.vibrate(10, 0.08)
			elif amount > 0.0:
				Sfx.layer(["stamp", "thump", "coin"], [0.0, 0.0, 0.05], 2.0)
				overlay.add_popup(at, "+¥" + _mtxt(amount), UITheme.GOLD, 19.0)
				overlay.add_burst(at, 12, [Color("f0d9a0"), Color("e9b44c"), Color("f7f1dc"), UITheme.RED], 150.0, 5.0)
				overlay.add_ring(at - Vector2(42, -10), 46.0, UITheme.GOLD, 0.3, 4.0)
				add_shake(0.22)
				hitstop(0.045)
				Sfx.vibrate(12, 0.08)
			else:
				Sfx.play("stamp", 0.08, -4.0)
				overlay.add_popup(at, "窗口前没人", UITheme.CREAM, 13.0)
		"gate_click":
			overlay.add_bounce("gate", _nearest("gate", at))
			Sfx.layer(["beep", "thump"], [0.0, 0.0], -2.0)
			overlay.add_popup(at + Vector2(40, 0), "滴", Color("9fe7ff"), 17.0)
			overlay.add_ring(at + Vector2(0, -20), 36.0, Color("9fe7ff"), 0.28, 3.0)
			overlay.add_burst(at + Vector2(0, -16), 6, [Color("9fe7ff"), Color.WHITE], 110.0, 3.5)
			add_shake(0.12)
			hitstop(0.035)
			Sfx.vibrate(10, 0.08)
		"gate_pass":
			Sfx.play("beep", 0.0, -3.0)
		"door_click":
			overlay.add_bounce("door", _nearest("door", at))
			if amount > 0.0:
				Sfx.layer(["board", "thump", "coin"], [0.0, 0.0, 0.06])
				overlay.add_popup(at, "+%d人" % int(amount), Color("fff3c4"), 18.0)
				overlay.add_burst(at + Vector2(0, 14), 10, [Color("ffe08a"), Color("ffffff"), UITheme.RED], 130.0, 4.0)
				overlay.add_ring(at + Vector2(0, 10), 34.0, Color("ffe08a"), 0.3, 3.5)
				add_shake(0.25)
				hitstop(0.05)
				Sfx.vibrate(14, 0.08)
			else:
				Sfx.play("board", 0.1, -5.0)
		"money_pop":
			overlay.add_popup(at, "+¥" + _mtxt(amount), UITheme.GOLD, 16.0)
		"train_arrive":
			Sfx.layer(["horn", "thump"], [0.0, 0.0], 2.0)
			add_shake(0.8)
			Sfx.vibrate(120, 0.0)
			overlay.add_burst(Vector2(360, 96), 24, [Color("d9d2c0"), Color("a59e8c"), Color("ffffff")], 120.0, 5.0)
		"train_depart":
			Sfx.layer(["whistle", "thump"], [0.0, 0.25])
			add_shake(0.55)
			Sfx.vibrate(60, 0.0)
			overlay.add_burst(Vector2(660, 96), 16, [Color("d9d2c0"), Color("a59e8c")], 110.0, 5.0)
		"alert":
			Sfx.play("alert", 0.0)
			Sfx.vibrate(30, 0.0)
		"chime":
			Sfx.play("chime", 0.0)
		"good":   # 抓到黄牛 / 找到孩子
			Sfx.layer(["good", "thump", "coin", "firecrackers"], [0.0, 0.0, 0.08, 0.05], 0.0)
			overlay.add_burst(at, 30, [UITheme.GOLD, UITheme.RED, Color.WHITE, Color("ff7a4a")], 230.0, 5.0, true)
			overlay.add_ring(at, 70.0, UITheme.GOLD, 0.45, 6.0)
			overlay.add_ring(at, 44.0, UITheme.RED, 0.3, 4.0)
			add_shake(0.7)
			hitstop(0.12, false)
			Sfx.vibrate(70, 0.0)
			if amount > 0.0:
				overlay.add_popup(at + Vector2(0, -10), "+¥" + _mtxt(amount), UITheme.GOLD, 21.0)
		"luggage_hit":
			Sfx.layer(["luggage", "thump"], [0.0, 0.0], 1.0)
			overlay.add_burst(at, 14, [Color("c9b99a"), Color("8f826c"), Color("e2d6bd")], 140.0, 4.5, true)
			overlay.add_ring(at, 40.0, Color("e2d6bd"), 0.28, 4.0)
			add_shake(0.35)
			hitstop(0.06, false)
			Sfx.vibrate(25, 0.0)
		"luggage_clear":
			if amount > 0.0:
				Sfx.layer(["good", "thump", "coin", "luggage"], [0.0, 0.0, 0.06, 0.0])
				overlay.add_popup(at + Vector2(0, -10), "+¥" + _mtxt(amount), UITheme.GOLD, 21.0)
				overlay.add_burst(at, 26, [Color("c9b99a"), UITheme.GOLD, UITheme.RED, Color.WHITE], 220.0, 5.0, true)
				overlay.add_ring(at, 64.0, UITheme.GOLD, 0.42, 6.0)
				add_shake(0.75)
				hitstop(0.1, false)
				Sfx.vibrate(80, 0.0)
		"snow_start":
			Sfx.layer(["chime", "thump"], [0.0, 0.0])
			add_shake(0.5)
			Sfx.vibrate(50, 0.0)
		"snow_end":
			Sfx.play("chime", 0.0)
		"rush_start":
			Sfx.layer(["alert", "chime"], [0.0, 0.2], 0.0)
			add_shake(0.4)
			Sfx.vibrate(40, 0.0)
		"rush_hit":
			Sfx.layer(["beep", "thump"], [0.0, 0.0], 0.0)
			overlay.add_ring(at, 50.0, Color("9fe7ff"), 0.3, 4.0)
			overlay.add_burst(at, 10, [Color("9fe7ff"), Color.WHITE, UITheme.GOLD], 150.0, 4.0, true)
			add_shake(0.3)
			hitstop(0.05, false)
			Sfx.vibrate(20, 0.0)
		"call_train":
			Sfx.layer(["horn", "good", "thump"], [0.0, 0.1, 0.0], 0.0)
			overlay.add_ring(at, 60.0, UITheme.GOLD, 0.4, 5.0)
			overlay.add_popup(at + Vector2(0, -16), "临客来了！", UITheme.GOLD, 19.0)
			add_shake(0.5)
			Sfx.vibrate(50, 0.0)
		"call_deny":
			Sfx.play("deny")
			var why := "今天的临客用完了" if sim.calls_left <= 0 else ("站台上有车" if sim.train_present else ("暴雪停运" if sim.snow_active else "离正点车太近"))
			overlay.add_popup(at + Vector2(0, -16), why, UITheme.CREAM, 15.0)
		"dir_toggle":
			Sfx.layer(["click", "beep"], [0.0, 0.0], 0.0)
			overlay.add_bounce("dir", 0)
			overlay.add_popup(at + Vector2(0, -18), "下一趟 " + StationSim.DIR_NAMES[sim.next_dir], StationSim.DIR_COLORS[sim.next_dir], 17.0)
	hud.on_sim_fx(kind)


static func _mtxt(v: float) -> String:
	return str(int(round(v))) if absf(v - roundf(v)) < 0.05 or v >= 10.0 else "%.1f" % v


func _event_target_hit(wp: Vector2) -> bool:
	return sim.event_hit(wp)


func _place_railing(a: Vector2, b: Vector2) -> void:
	b = a + (b - a).limit_length(Balance.RAILING_MAX_LEN)
	if a.distance_to(b) < 20.0:
		return
	if GS.railings.size() >= Balance.MAX_RAILINGS:
		hud.show_toast("护栏最多 %d 段" % Balance.MAX_RAILINGS)
		return
	if GS.money < Balance.RAILING_COST:
		hud.show_toast("经费不够，护栏每段 %d" % int(Balance.RAILING_COST))
		return
	GS.money -= Balance.RAILING_COST
	GS.railings.append([snappedf(a.x, 0.1), snappedf(a.y, 0.1), snappedf(b.x, 0.1), snappedf(b.y, 0.1)])
	sim.recompute_railing_bonus()
	hud.show_toast("放好一段护栏。广场护栏让排队更有序：售票 +%d%%" % int(sim.railing_bonus * 100))


func _toggle_railing() -> void:
	_cancel_gesture()
	railing_mode = not railing_mode
	view.railing_mode = railing_mode
	hud.set_railing_mode(railing_mode)
	if railing_mode:
		hud.show_toast("护栏模式：在广场/候车厅里拖动画护栏（每段 %d 经费）" % int(Balance.RAILING_COST))


func _undo_railing() -> void:
	if not GS.railings.is_empty():
		GS.railings.pop_back()
		sim.recompute_railing_bonus()
		hud.show_toast("拆掉了一段护栏")


func _set_speed(i: int) -> void:
	GS.debug_speed_index = clampi(i, 0, Balance.DEBUG_SPEEDS.size() - 1)
	sim.speed_mult = Balance.DEBUG_SPEEDS[GS.debug_speed_index]


func _cycle_speed() -> void:
	_set_speed((GS.debug_speed_index + 1) % Balance.DEBUG_SPEEDS.size())


func _on_year_ended(stranded: int) -> void:
	_cancel_gesture()
	var cards := Stories.pick(3, GS.year_children_found, sim.scalpers_caught, GS.era())
	var summary := GS.settle_year(stranded, cards)
	GS.save_game()
	hud.show_settlement(summary)
	if selftest:
		print("SELFTEST settlement: ", JSON.stringify(summary))


func _next_year(grant: float) -> void:
	var old_tex: Texture2D = null
	var ceremony := GS.era() < Balance.era_of(GS.year + 1) and Balance.era_of(GS.year + 1) > GS.era_seen
	if ceremony and _ceremony_allowed():
		# 先把结算页收起来，截一张翻新前的车站，过场里让新车站从它下面“扫”出来
		hud.hide_settlement()
		await RenderingServer.frame_post_draw
		old_tex = _capture_station()
	GS.start_next_year(grant)
	sim.reset_for_new_year()
	hud.hide_settlement()
	hud.on_era_changed()
	if ceremony:
		GS.era_seen = GS.era()
		GS.save_game()
		if _ceremony_allowed():
			_play_ceremony(old_tex)
			return
	_year_start_toast()


func _year_start_toast() -> void:
	hud.show_toast("第 %d 年春运开始！今年预计 %s 人要回家" % [GS.year, Fmt.num(GS.year_demand())])


func _ceremony_allowed() -> bool:
	return not selftest or "--shot-ceremony" in OS.get_cmdline_user_args() or _arg_value("--shot-ceremony=") != ""


## 截下车站那一块画面（过场动画用）
func _capture_station() -> Texture2D:
	var img := get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		return null
	var vr := get_viewport_rect().size
	var k := float(img.get_width()) / maxf(1.0, vr.x)
	var a := hud.station_area
	var r := Rect2i(Vector2i(a.position * k), Vector2i(a.size * k)).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	if r.size.x < 4 or r.size.y < 4:
		return null
	return ImageTexture.create_from_image(img.get_region(r))


func _play_ceremony(old_tex: Texture2D) -> void:
	GS.era_seen = GS.era()
	GS.save_game()
	sim.running = false
	hud.on_era_changed()
	hud.play_era_ceremony(GS.era(), GS.year, old_tex)


func _on_ceremony_train() -> void:
	dyn_view.showcase_t = 0.0
	Sfx.layer(["horn", "thump"], [0.0, 0.0], 2.0)
	add_shake(0.8)
	Sfx.vibrate(120, 0.0)


func _on_ceremony_done() -> void:
	dyn_view.end_showcase()
	sim.running = true
	if hud.tutorial == null and not GS.tutorial_done and GS.year == 1:
		hud.start_tutorial()
	_year_start_toast()


func _reset() -> void:
	_cancel_gesture()
	railing_mode = false
	view.railing_mode = false
	hud.set_railing_mode(false)
	GS.reset_all()
	sim.reset_for_new_year()
	GS.year_spawned = 0
	sim.recompute_railing_bonus()
	hud.hide_settlement()
	hud.on_era_changed()
	hud.upg_scroll.scroll_vertical = 0
	hud.show_toast("存档已重置，从第 1 年重新开始")


func _on_save_failed() -> void:
	hud.show_toast("存档失败，请检查剩余空间和写入权限")


func _notification(what: int) -> void:
	if not is_node_ready() or sim == null or hud == null:
		return
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_back()
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		Engine.time_scale = 1.0
		_hitstop_until = 0.0
		_cancel_gesture()
		if not selftest and sim.running and not hud.gear_menu.visible and not hud.talents.visible:
			hud._toggle_gear()
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		GS.save_game()
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		Sfx.stop_all()


## 先停掉声音、等两帧让音频线程放手，再退出（避免退出时报资源泄漏）
func _quit() -> void:
	Sfx.stop_all()
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().quit()


func _arg_value(prefix: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(prefix):
			return a.substr(prefix.length())
	return ""


## 截图（开发用）：--shot=/path.png [--shot-settle]
func _run_screenshot(path: String) -> void:
	if _arg_value("--shot-tutorial=") != "":
		await _shot_tutorial(path, int(_arg_value("--shot-tutorial=")))
		return
	if _arg_value("--shot-ceremony=") != "":
		await _shot_ceremony(path, _arg_value("--shot-ceremony="))
		return
	GS.reset_all()
	if not ("--shot-collapsed" in OS.get_cmdline_user_args()):
		hud.set_upgrades_collapsed(false)
	GS.year = int(_arg_value("--shot-year=")) if _arg_value("--shot-year=") != "" else 2
	GS.era_seen = GS.era()
	GS.money = 2000
	_shot_levels()
	sim.reset_for_new_year()
	hud.on_era_changed()
	var day_f := float(_arg_value("--shot-day=")) if _arg_value("--shot-day=") != "" else 11.5
	GS.year_time = Balance.SECONDS_PER_DAY * day_f
	sim._rush_day = int(day_f)   # 截图里抢票高峰由下面手动触发
	GS.year_spawned = sim.demand_until(GS.year_time) - 2600
	if not ("--shot-juice" in OS.get_cmdline_user_args()):
		GS.settings["shake"] = 0.0   # 截图别被震屏晃歪
	sim.snow_times = sim.snow_times.filter(func(t): return t > GS.year_time)   # 跳到年中截图时，别把已经“过期”的暴雪一下子补出来（要雪用 --shot-snow）
	GS.year_sent = int(sim.demand_until(GS.year_time) * 0.55)   # 截图里顶栏的“已送回家”别是 0
	GS.reputation = 88.0
	sim.speed_mult = 3.0
	_place_railing(Vector2(120, 760), Vector2(120, 900))
	_place_railing(Vector2(600, 760), Vector2(600, 900))
	if "--shot-lanes" in OS.get_cmdline_user_args():
		# 护栏通道截图：第 1 年中午、人不多，看队伍顺着护栏排成蛇形
		GS.reset_all()
		GS.money = 500
		sim.reset_for_new_year()
		GS.year_time = Balance.SECONDS_PER_DAY * 10.4
		GS.year_spawned = sim.demand_until(GS.year_time) - 700
		_place_railing(Vector2(150, 690), Vector2(150, 850))
		_place_railing(Vector2(230, 690), Vector2(230, 850))
		_place_railing(Vector2(500, 690), Vector2(500, 850))
		_place_railing(Vector2(300, 330), Vector2(300, 470))
		sim.speed_mult = 2.0
		sim.next_scalper = 999.0
	await get_tree().create_timer(6.0).timeout
	if not sim.child_active:
		sim.next_child = 0.0
	if not sim.scalper_active:
		sim.next_scalper = 0.0
	await get_tree().create_timer(1.0).timeout
	if "--shot-settle" in OS.get_cmdline_user_args():
		# 结算页截图按所选年份计算人数，保留 240 人滞留的示例。
		sim.running = false
		GS.year_cancelled = 0
		GS.year_sent = GS.year_demand() - 240
		GS.reputation = 96.0
		GS.year_stats = {"tickets": GS.year_sent + 186, "trains": 49, "peak": 812, "scalpers": 5, "children": 3, "luggage": 4, "snow": 1}
		var summary := GS.settle_year(240, Stories.pick(3, 3, 5, GS.era()))
		hud.show_settlement(summary)
		await get_tree().create_timer(1.5).timeout
	if "--shot-menu" in OS.get_cmdline_user_args():
		hud._toggle_gear()
		await get_tree().create_timer(0.3).timeout
	if "--shot-talents" in OS.get_cmdline_user_args():
		GS.xiangqing = 23
		GS.talents["laozhan"] = 2
		GS.talents["jianpiao"] = 1
		GS.talents["shoupiao"] = 1
		hud.open_talents()
		await get_tree().create_timer(0.3).timeout
	if "--shot-collapsed" in OS.get_cmdline_user_args():
		hud.set_upgrades_collapsed(true)
		await get_tree().create_timer(0.3).timeout
	if GS.era() >= 2 and not ("--shot-settle" in OS.get_cmdline_user_args()):
		# 时代二 / 三截图：叫一趟临客，让黄牛团伙 / 抢票高峰 / 退改签都露个脸
		sim.snow_active = false
		sim.snow_times.clear()
		sim.next_scalper = 0.0
		if GS.era() >= 3:
			sim.rush_active = true
			sim.rush_timer = 14.0
			sim.rush_taps = 4
			sim.next_refund = 0.0
		await get_tree().create_timer(0.6).timeout
		if not sim.train_present:
			sim.call_train()
		await get_tree().create_timer(2.6).timeout
	if "--shot-snow" in OS.get_cmdline_user_args():
		sim.snow_active = true
		sim.snow_timer = 30.0
		sim.next_luggage = 0.0
		await get_tree().create_timer(2.0).timeout
	if "--shot-juice" in OS.get_cmdline_user_args():
		sim.fx.emit("good", Vector2(360, 760), 40.0)
		await get_tree().create_timer(0.1).timeout
		for k in 2:
			sim.press(sim.window_pos(0))
			sim.press(sim.window_pos(1))
			await get_tree().create_timer(0.08).timeout
		sim.press(sim.gate_pos(0))
		await get_tree().create_timer(0.06).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("SHOT saved ", path, " active=", sim.active_count, " time_scale=", Engine.time_scale, " shake=", snappedf(shake, 0.01))
	GS.reset_all()
	_quit()


## 截图用：按年份把各时代的关键升级先买上（看得到二层候车楼、绿色通道、母婴室、取票机……）
func _shot_levels() -> void:
	var e := GS.era()
	if e == 1 and GS.year >= 2:
		for kv in [["windows", 2], ["clerk", 3], ["gates", 1], ["autogate", 2], ["hall", 1], ["cars", 2], ["staff", 2]]:
			GS.levels[kv[0]] = kv[1]
	if e >= 2:
		for kv in [["windows", 4], ["clerk", 6], ["gates", 3], ["autogate", 4], ["hall", 4], ["cars", 4], ["extra_train", 1], ["staff", 5],
				["hall2", 1], ["green", 1], ["mother", 1], ["dispatch", 2], ["aircar", 2], ["netsell", 2]]:
			GS.levels[kv[0]] = kv[1]
	if e >= 3:
		for kv in [["windows", 6], ["gates", 5], ["phone", 2], ["online", 1], ["machine", 2], ["cars", 6]]:
			GS.levels[kv[0]] = kv[1]


## 时代过场截图：--shot-ceremony=<秒数> 或 =intro（第 3 年结束 → 第 4 年进入时代二；加 --shot-year=6 看时代三）
func _shot_ceremony(path: String, when: String) -> void:
	GS.reset_all()
	GS.year = int(_arg_value("--shot-year=")) if _arg_value("--shot-year=") != "" else 3
	GS.era_seen = GS.era()
	_shot_levels()
	sim.reset_for_new_year()
	hud.on_era_changed()
	GS.year_time = Balance.SECONDS_PER_DAY * 12.3
	GS.year_spawned = sim.demand_until(GS.year_time) - 1800
	sim.speed_mult = 3.0
	await get_tree().create_timer(4.0).timeout
	await RenderingServer.frame_post_draw
	var old := _capture_station()
	sim.running = false
	GS.start_next_year(500.0)
	_shot_levels()
	sim.reset_for_new_year()
	hud.on_era_changed()
	_play_ceremony(old)
	if when == "intro":
		await get_tree().create_timer(1.0).timeout
		hud.ceremony.show_intro()
		await get_tree().create_timer(0.5).timeout
	else:
		await get_tree().create_timer(float(when)).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("SHOT saved ", path, " ceremony t=", hud.ceremony.t, " era=", GS.era())
	GS.reset_all()
	_quit()


## 教程截图：第一年开头，停在第 step 步（0 起）
func _shot_tutorial(path: String, step: int) -> void:
	GS.reset_all()
	sim.reset_for_new_year()
	GS.year_time = 4.0
	GS.year_spawned = 0
	sim.speed_mult = 2.0
	hud.start_tutorial()
	await get_tree().create_timer(0.2).timeout
	for k in step:
		hud.tutorial.next_step()
	await get_tree().create_timer(6.0 if step >= 3 else 3.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("SHOT saved ", path, " tutorial step=", hud.tutorial.step)
	GS.reset_all()
	_quit()


## 教程自测：按教程指示依次点窗口 → 闸机 → 车门 → 买升级，确认能走完并记住“已看过”
func _run_tutorial_test() -> void:
	GS.reset_all()
	GS.tutorial_done = false
	sim.reset_for_new_year()
	hud.start_tutorial()
	await get_tree().process_frame
	var tut: TutorialOverlay = hud.tutorial
	tut.next_step()   # 欢迎页 → 第 1 步
	var last := -1
	for f in 3000:
		await get_tree().process_frame
		if not tut.visible:
			break
		if tut.step != last:
			last = tut.step
			print("TUTORIAL step=%d %s target=%s train_hold=%s" % [tut.step, tut.STEPS[tut.step]["title"], tut.current_target(), sim.hold_train])
		if f % 20 != 0:
			continue
		match tut.current_target():
			"window": sim.press(sim.window_pos(0))
			"gate":
				sim.press(sim.gate_pos(0))
				sim.release()
			"door":
				if sim.train_present and sim.train_anim >= 1.0:
					sim.press(sim.door_pos(0) + Vector2(0, -20))
			"upgrade":
				hud._on_buy("clerk")
			"":
				if tut.step == tut.STEPS.size() - 1:
					tut.next_step()
	print("TUTORIAL finished=%s tutorial_done=%s hold_train=%s clerk=%d" % [not tut.visible, GS.tutorial_done, sim.hold_train, GS.level("clerk")])
	GS.reset_all()
	_quit()


## 压力测试：第 6 年人流、不点不升级，看 2,400 人同屏时一帧耗时
func _run_stress() -> void:
	GS.reset_all()
	GS.year = 6
	sim.reset_for_new_year()
	GS.money = 9999
	# 带上 8 段护栏，顺便测“绕护栏寻路 + 通道排队”的开销
	for k in (0 if "--norails" in OS.get_cmdline_user_args() else 4):
		_place_railing(Vector2(90 + k * 180, 700), Vector2(90 + k * 180, 860))
		_place_railing(Vector2(60 + k * 180, 330), Vector2(140 + k * 180, 330))
	GS.year_time = Balance.SECONDS_PER_DAY * 11
	GS.year_spawned = 0
	sim.speed_mult = 1.0
	var t0 := Time.get_ticks_usec()
	var worst := 0
	for f in 900:
		var f0 := Time.get_ticks_usec()
		sim._process(1.0 / 60.0)
		worst = maxi(worst, Time.get_ticks_usec() - f0)
		if f % 150 == 0:
			print("  frame=%d active=%d backlog=%d" % [f, sim.active_count, sim.backlog])
	print("STRESS active=%d avg_ms=%.2f worst_ms=%.2f" % [sim.active_count, (Time.get_ticks_usec() - t0) / 900000.0, worst / 1000.0])
	GS.reset_all()
	_quit()


# ---------- 无界面自测：godot --headless -- --selftest ----------
func _run_selftest() -> void:
	print("SELFTEST start, year=", GS.year, " demand=", GS.year_demand(), " sfx_streams=", Sfx.streams.size(), " bgm=", Sfx.music.stream != null)
	GS.reset_all()
	sim.reset_for_new_year()
	sim.speed_mult = 10.0
	var frames := 0
	var t0 := Time.get_ticks_usec()
	var worst := 0
	while sim.running and frames < 20000:
		var f0 := Time.get_ticks_usec()
		# 模拟玩家：每帧随机点一下窗口 / 闸机 / 车门 / 事件目标
		if frames % 3 == 0:
			sim.press(sim.window_pos(randi() % sim.window_q.size()))
		if frames % 4 == 0:
			sim.press(sim.gate_pos(randi() % sim.gate_q.size()))
			sim.release()
		if sim.train_present and sim.train_anim >= 1.0 and sim.door_q.size() > 0:
			sim.press(sim.door_pos(randi() % sim.door_q.size()) + Vector2(0, -20))
		if sim.scalper_active and frames % 120 == 0:
			sim.press(sim.scalper_pos)
		if sim.child_active and frames % 200 == 0:
			sim.press(sim.child_pos)
		if sim.luggage_active and frames % 10 == 0:
			sim.press(sim.luggage_pos)
		if frames % 300 == 0:
			for u in GS.UPGRADES:
				GS.buy(u["id"])
		sim._process(1.0 / 30.0)
		worst = maxi(worst, Time.get_ticks_usec() - f0)
		frames += 1
		if frames % 600 == 0:
			print("  t=%.0fs day=%s active=%d backlog=%d sent=%d money=%.0f rep=%.1f" % [GS.year_time, Balance.DAY_NAMES[sim.day_index()], sim.active_count, sim.backlog, GS.year_sent, GS.money, GS.reputation])
	var total_ms := (Time.get_ticks_usec() - t0) / 1000.0
	print("SELFTEST frames=%d avg_ms=%.2f worst_ms=%.2f" % [frames, total_ms / frames, worst / 1000.0])
	_place_railing(Vector2(100, 700), Vector2(200, 700))
	GS.save_game()
	print("SELFTEST save exists=", FileAccess.file_exists(GS.save_path))
	if not sim.running:
		_next_year(100.0)
		print("SELFTEST next year=", GS.year, " demand=", GS.year_demand())
	print("SELFTEST done")
	_quit()



# ---------- 平衡测试：godot --headless -- --balance=average [--years=5] [--seed=7] ----------
func _run_balance(profile: String) -> void:
	var years := int(_arg_value("--years=")) if _arg_value("--years=") != "" else 5
	var seed_v := int(_arg_value("--seed=")) if _arg_value("--seed=") != "" else 7
	seed(seed_v)
	GS.reset_all()
	if GS.has_method("mark_tutorial_done"):
		GS.mark_tutorial_done()
	sim.reset_for_new_year()
	sim.speed_mult = 10.0
	var bot := BalanceBot.new(profile, sim, seed_v)
	var verbose := "--verbose-bal" in OS.get_cmdline_user_args()
	for y in years:
		var frames := 0
		var acc := [0, 0, 0, 0, 0, 0, 0]
		var samples := 0
		while sim.running and frames < 40000:
			bot.step(1.0 / 30.0 * sim.speed_mult)
			sim._process(1.0 / 30.0)
			frames += 1
			if verbose and frames % 180 == 0:
				print("    y%d t=%.0f sent=%d back=%d winQ/out/hall/gateQ/plat/door=%d/%d/%d/%d/%d/%d snow=%s lug=%s train=%s cap=%d clock=%.0f" % [GS.year, GS.year_time, GS.year_sent, sim.backlog,
					sim.count_by_state[1], sim.count_by_state[2], sim.count_by_state[3], sim.count_by_state[4], sim.count_by_state[5], sim.count_by_state[6], sim.snow_active, sim.luggage_active, sim.train_present, sim.train_cap_left, GS.train_clock])
			if frames % 30 == 0:
				samples += 1
				var wq := 0
				for q in sim.window_q:
					wq += q.size()
				acc[0] += sim.backlog
				acc[1] += wq
				acc[2] += sim.count_by_state[StationSim.S_WAIT_OUT]
				acc[3] += sim.count_by_state[StationSim.S_HALL]
				acc[4] += sim.count_by_state[StationSim.S_GATE_Q]
				acc[5] += sim.count_by_state[StationSim.S_PLATFORM]
				acc[6] += sim.count_by_state[StationSim.S_DOOR_Q]
		var avg := []
		for a in acc:
			avg.append(str(int(a / maxi(1, samples))))
		print("  avg backlog/winQ/out/hall/gateQ/plat/door = ", "/".join(avg))
		var s: Dictionary = GS.history[GS.history.size() - 1]
		var lv := []
		for u in GS.UPGRADES:
			if GS.upgrade_unlocked(u["id"]):
				lv.append("%s%d" % [str(u["id"]).substr(0, 4), GS.level(u["id"])])
		var stt: Dictionary = s.get("stats", {})
		print("BAL %s seed=%d year=%d era=%d demand=%d sent=%d pct=%.1f stranded=%d cancel=%d rep=%.0f money=%.0f grant=%.0f clicks=%d xq=%s ev=call%d/rush%d-%d/ref%d/tr%d lv=%s" % [
			profile, seed_v, int(s["year"]), GS.era(), int(s["demand"]), int(s["sent"]), GS.sent_pct(s),
			int(s["stranded"]), int(s.get("cancelled", 0)), float(s["reputation"]), GS.money, float(s["grant"]), bot.clicks,
			str(s.get("xiangqing", "-")), int(stt.get("called", 0)), int(stt.get("rush", 0)), int(stt.get("rush_fixed", 0)),
			int(stt.get("refund_waves", 0)), int(stt.get("transfer", 0)), " ".join(lv)])
		bot.clicks = 0
		if y < years - 1:
			bot.buy_talents()
			_next_year(float(s["grant"]))
	GS.reset_all()
	_quit()


# ---------- 多年自测（跨三个时代）：godot --headless -- --era-test [--years=9] ----------
## 用“老练玩家”脚本一口气打 9 年，检查：时代按年份切换、每个时代的新机制真的发生了、过场动画和介绍页能走完、
## 存档能存能读、没有一年崩到 40% 以下。最后打印 ERATEST PASS / FAIL。
func _run_era_test() -> void:
	var years := int(_arg_value("--years=")) if _arg_value("--years=") != "" else 9
	var seed_v := int(_arg_value("--seed=")) if _arg_value("--seed=") != "" else 3
	seed(seed_v)
	GS.reset_all()
	GS.mark_tutorial_done()
	sim.reset_for_new_year()
	sim.speed_mult = 10.0
	var bot := BalanceBot.new(_arg_value("--profile=") if _arg_value("--profile=") != "" else "optimal", sim, seed_v)
	var fails: Array[String] = []
	var seen := {}
	var max_special := 0
	for y in years:
		var frames := 0
		while sim.running and frames < 40000:
			bot.step(1.0 / 30.0 * sim.speed_mult)
			sim._process(1.0 / 30.0)
			frames += 1
			if frames % 60 == 0:
				var sp := 0
				for i in StationSim.N:
					if sim.st[i] != StationSim.S_FREE and sim.kind_of(i) != StationSim.K_NORMAL:
						sp += 1
				max_special = maxi(max_special, sp)
				if sim.up_list.size() > 0:
					seen["upstairs"] = true
				if sim.scalpers.size() > 1:
					seen["gang_live"] = true
		var s: Dictionary = GS.history[GS.history.size() - 1]
		var stt: Dictionary = s.get("stats", {})
		for k in stt:
			seen[k] = int(seen.get(k, 0)) + int(stt[k])
		var want_era := Balance.era_of(y + 1)
		if GS.era() != want_era or int(s.get("era", 0)) != want_era:
			fails.append("第 %d 年时代应为 %d，实际 %d" % [y + 1, want_era, GS.era()])
		var pct := GS.sent_pct(s)
		if pct < 40.0:
			fails.append("第 %d 年送达率只有 %.1f%%" % [y + 1, pct])
		print("ERATEST year=%d era=%d demand=%d sent=%d pct=%.1f cancel=%d rep=%.0f stats=%s" % [y + 1, GS.era(), int(s["demand"]), int(s["sent"]), pct, int(s.get("cancelled", 0)), float(s["reputation"]), JSON.stringify(stt)])
		if y == 4:
			# 年中存档 / 读档往返
			GS.save_game()
			var lv_before := GS.level("hall2")
			GS.load_game()
			if GS.level("hall2") != lv_before or GS.era_seen != 2:
				fails.append("存档往返后数据不一致")
		if y < years - 1:
			bot.buy_talents()
			var era_before := GS.era()
			_next_year(float(s["grant"]))
			if GS.era() != era_before:
				# 过场：无界面走一遍（没有截图），跳到介绍页再点开始
				print("ERATEST ceremony era=%d year=%d era_seen=%d" % [GS.era(), GS.year, GS.era_seen])
				_play_ceremony(null)
				for f in 20:
					await get_tree().process_frame
				hud.ceremony.show_intro()
				await get_tree().process_frame
				if hud.ceremony.intro == null or not hud.ceremony.visible:
					fails.append("时代 %d 介绍页没有出现" % GS.era())
				hud.ceremony.visible = false
				hud.ceremony.finished.emit()
				if not sim.running:
					fails.append("过场结束后模拟没有恢复")
				seen["ceremony%d" % GS.era()] = true
	# 每个时代的机制都要真的发生过
	if years >= 6:
		for k in ["called", "green", "gang", "upstairs", "ceremony2"]:
			if not seen.has(k):
				fails.append("时代二机制没触发：" + k)
		if max_special <= 0:
			fails.append("没有出现特殊旅客")
	if years >= 9:
		for k in ["rush", "refund_waves", "transfer", "pickup", "ceremony3"]:
			if not seen.has(k):
				fails.append("时代三机制没触发：" + k)
	print("ERATEST seen=", JSON.stringify(seen), " max_special_on_screen=", max_special)
	if fails.is_empty():
		print("ERATEST PASS")
	else:
		for f in fails:
			print("ERATEST FAIL: ", f)
	GS.reset_all()
	_quit()
