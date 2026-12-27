class_name Hud
extends CanvasLayer
## 界面：顶栏（手撕日历 + 经费/口碑/已送回家卡片 + 除夕进度）、车站广播 LED 屏、
## 升级卡片列表（竖屏在底部、横屏在右侧）、⚙ 调试菜单、除夕结算页。
## 配色、字体层级、按钮/面板样式都来自 scripts/ui/ui_theme.gd。

signal speed_pressed
signal railing_pressed
signal railing_undo_pressed
signal next_year_pressed(grant: float)
signal reset_pressed
signal layout_changed
signal shake_preview(strength: float)

const T = preload("res://scripts/ui/ui_theme.gd")

var sim: StationSim
var root: Control
var top: PanelContainer
var top_box: BoxContainer
var cal_box: BoxContainer
var cal_spacer: Control
var stats_box: BoxContainer
var legend: PanelContainer
var _top_landscape := false
var upg_collapsed := false
var btn_collapse: Button
var lbl_hot: Label
var upg_title: Label
var upg_head: BoxContainer
var upg_scroll: ScrollContainer
var talents: TalentPanel
var tutorial: TutorialOverlay
var ceremony: EraCeremony
var legend_box: VBoxContainer
var _legend_era := -1
var station_area := Rect2()
var world_to_screen: Callable          # main 提供：世界坐标 → 屏幕坐标
var vol_sliders := {}
var calendar: CalendarCard
var progress: DayProgress
var lbl_money: CountLabel
var lbl_rep: CountLabel
var lbl_sent: CountLabel
var lbl_sent_of: Label
var lbl_flow: Label
var btn_gear: Button
var quick_tools: VBoxContainer
var quick_speed: Button
var shade: ColorRect
var gear_menu: PanelContainer
var btn_speed: Button
var btn_rail: Button
var btn_undo: Button
var btn_reset: Button
var led: LedBanner
var upg_panel: PanelContainer
var upg_grid: GridContainer
var upg_cards := {}        # id -> {card, icon, name, lvl, desc, tag, btn}
var settle: Control
var settle_holder: Control
var last_summary: Dictionary = {}
var pending_grant := 0.0
var reset_armed := 0.0
var refresh_timer := 0.0
var landscape := false
var vp_size := Vector2(720, 1280)
var pulse_t := 0.0


func _ready() -> void:
	layer = 10
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = T.get_theme()
	add_child(root)
	get_window().theme = T.get_theme()   # 悬停提示等弹出层也用同一套主题
	_build_top()
	_build_legend()
	_build_led()
	_build_upgrades()
	_build_gear_menu()
	_build_settlement()
	talents = TalentPanel.new()
	talents.z_index = 40
	root.add_child(talents)
	talents.visibility_changed.connect(func():
		if not talents.visible and settle.visible:
			_relayout_settlement())
	ceremony = EraCeremony.new()
	ceremony.z_index = 60
	root.add_child(ceremony)
	on_era_changed()


# ---------- 小工具 ----------
func _label(text: String, variation := "BodyLabel") -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _icon_button(kind: String, text: String, variation := "ToolButton") -> Button:
	var b := Button.new()
	b.theme_type_variation = variation
	b.focus_mode = Control.FOCUS_NONE
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	b.custom_minimum_size = Vector2(40 if text == "" else 38 + 16 * text.length() + 8, 36)
	var ic := UIIcon.new(kind, 22)
	ic.position = Vector2(8, 7)
	ic.size = Vector2(22, 22)
	if text == "":
		ic.position = Vector2(9, 7)
	b.add_child(ic)
	return b


func _stat_card(kind: String, caption: String) -> Array:
	var card := PanelContainer.new()
	card.theme_type_variation = "StatCard"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	card.add_child(h)
	var ic := UIIcon.new(kind, 30)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ic)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -4)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(_label(caption, "CaptionLabel"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	v.add_child(row)
	var num := CountLabel.new()
	num.theme_type_variation = "NumberLabel"
	num.clip_text = false
	row.add_child(num)
	return [card, num, row]


# ---------- 顶栏 ----------
## 竖屏：横排 [日历 | 数据 | ⚙]；横屏：变成左侧竖栏 [日历 ⚙ / 三张数据卡竖排 / 进度 / 人流]
func _build_top() -> void:
	top = PanelContainer.new()
	top.theme_type_variation = "HudBar"
	top.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(top)
	top_box = BoxContainer.new()
	top_box.add_theme_constant_override("separation", 8)
	top.add_child(top_box)
	cal_box = BoxContainer.new()
	cal_box.add_theme_constant_override("separation", 8)
	top_box.add_child(cal_box)
	calendar = CalendarCard.new()
	calendar.custom_minimum_size = Vector2(80, 104)
	cal_box.add_child(calendar)
	cal_spacer = Control.new()
	cal_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cal_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cal_box.add_child(cal_spacer)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	top_box.add_child(v)
	stats_box = BoxContainer.new()
	stats_box.add_theme_constant_override("separation", 6)
	v.add_child(stats_box)
	var a := _stat_card("money", "经费")
	stats_box.add_child(a[0])
	lbl_money = a[1]
	var b := _stat_card("rep", "口碑")
	stats_box.add_child(b[0])
	lbl_rep = b[1]
	var c := _stat_card("home", "已送回家")
	c[0].size_flags_stretch_ratio = 1.35
	stats_box.add_child(c[0])
	lbl_sent = c[1]
	lbl_sent_of = _label("", "CaptionLabel")
	lbl_sent_of.size_flags_vertical = Control.SIZE_SHRINK_END
	c[2].add_child(lbl_sent_of)
	progress = DayProgress.new()
	progress.custom_minimum_size = Vector2(120, 24)
	v.add_child(progress)
	lbl_flow = _label("", "HudCaption")
	lbl_flow.clip_text = true
	lbl_flow.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(lbl_flow)
	quick_tools = VBoxContainer.new()
	quick_tools.add_theme_constant_override("separation", 6)
	top_box.add_child(quick_tools)
	btn_gear = _icon_button("gear", "")
	btn_gear.custom_minimum_size = Vector2(54, 46)
	(btn_gear.get_child(0) as Control).position = Vector2(16, 12)
	btn_gear.tooltip_text = "暂停与设置（Esc）"
	btn_gear.pressed.connect(_toggle_gear)
	quick_tools.add_child(btn_gear)
	quick_speed = Button.new()
	quick_speed.theme_type_variation = "GhostButton"
	quick_speed.focus_mode = Control.FOCUS_NONE
	quick_speed.custom_minimum_size = Vector2(54, 46)
	quick_speed.tooltip_text = "切换时间倍速（1–4）"
	quick_speed.pressed.connect(func(): speed_pressed.emit())
	quick_tools.add_child(quick_speed)


## 横屏左栏下方：围巾颜色图例（帮新玩家读懂人群）
func _build_legend() -> void:
	legend = PanelContainer.new()
	legend.theme_type_variation = "MenuPanel"
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(legend)
	legend_box = VBoxContainer.new()
	legend_box.add_theme_constant_override("separation", 3)
	legend.add_child(legend_box)
	_fill_legend()


## 图例按时代变：时代二加特殊旅客，时代三站台上的围巾颜色表示方向
func _fill_legend() -> void:
	if _legend_era == GS.era():
		return
	_legend_era = GS.era()
	for c in legend_box.get_children():
		legend_box.remove_child(c)
		c.queue_free()
	var v := legend_box
	v.add_child(_label("围巾颜色 = 旅客状态", "H2Label"))
	var names := ["", "没票，排队买票", "有票，候车厅满了在外面等", "在候车厅候车", "排队检票", "站台等车", "正在上车"]
	var rows: Array = []
	for k in range(1, 7):
		if GS.era() >= 3 and k >= 5:
			continue
		rows.append([StationSim.STATE_COLORS[k], names[k]])
	if GS.era() >= 3:
		rows.append([StationSim.DIR_COLORS[0], "站台 / 上车：北上"])
		rows.append([StationSim.DIR_COLORS[1], "站台 / 上车：南下"])
	for r in rows:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		v.add_child(row)
		var dot := ColorRect.new()
		dot.color = r[0]
		dot.custom_minimum_size = Vector2(22, 12)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(dot)
		var l := _label(r[1], "CaptionLabel")
		l.add_theme_font_size_override("font_size", 14)
		row.add_child(l)
	if GS.era() >= 2:
		var sp := _label("白发=老人 粉襁褓=抱娃 大包=民工", "CaptionLabel")
		sp.add_theme_font_size_override("font_size", 13)
		v.add_child(sp)


func _arrange_top(land: bool) -> void:
	if land == _top_landscape:
		return
	_top_landscape = land
	top_box.vertical = land
	stats_box.vertical = land
	quick_tools.get_parent().remove_child(quick_tools)
	if land:
		cal_box.add_child(quick_tools)
	else:
		top_box.add_child(quick_tools)
	cal_spacer.visible = land
	lbl_flow.text = "-\n-" if land else "-"


func _build_gear_menu() -> void:
	shade = ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.04, 0.08, 0.06, 0.63)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	shade.z_index = 32
	shade.visible = false
	root.add_child(shade)
	gear_menu = PanelContainer.new()
	gear_menu.theme_type_variation = "MenuPanel"
	gear_menu.visible = false
	gear_menu.z_index = 33
	gear_menu.custom_minimum_size.x = 406
	root.add_child(gear_menu)
	gear_menu.visibility_changed.connect(func():
		shade.visible = gear_menu.visible
		if not gear_menu.visible:
			reset_armed = 0.0
			btn_reset.text = "重置存档")
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	gear_menu.add_child(v)
	var title := _label("车站已暂停", "H2Label")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", T.GREEN_DARK)
	v.add_child(title)
	var resume := Button.new()
	resume.theme_type_variation = "BigButton"
	resume.focus_mode = Control.FOCUS_NONE
	resume.text = "继续春运"
	resume.custom_minimum_size.y = 56
	resume.pressed.connect(_toggle_gear)
	v.add_child(resume)
	for pair in [["master", "总音量"], ["music", "背景音乐"], ["sfx", "音效"]]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		v.add_child(row)
		var l := _label(pair[1], "BodyLabel")
		l.custom_minimum_size = Vector2(72, 0)
		row.add_child(l)
		var sl := HSlider.new()
		sl.min_value = 0.0
		sl.max_value = 1.0
		sl.step = 0.05
		sl.focus_mode = Control.FOCUS_NONE
		sl.custom_minimum_size = Vector2(150, 30)
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.value = float(GS.settings.get(pair[0], 0.8))
		var key: String = pair[0]
		sl.value_changed.connect(func(x: float):
			Sfx.set_volume(key, x)
			if key != "music":
				Sfx.play("click", 0.0))
		row.add_child(sl)
		vol_sliders[key] = sl
	# 手感：震屏强度（0–200%）+ 手机震动开关
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 8)
	v.add_child(srow)
	var sl_l := _label("震屏", "BodyLabel")
	sl_l.custom_minimum_size = Vector2(72, 0)
	srow.add_child(sl_l)
	var ssl := HSlider.new()
	ssl.min_value = 0.0
	ssl.max_value = 2.0
	ssl.step = 0.1
	ssl.focus_mode = Control.FOCUS_NONE
	ssl.custom_minimum_size = Vector2(150, 30)
	ssl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ssl.value = float(GS.settings.get("shake", 1.0))
	ssl.tooltip_text = "0 = 关闭，1 = 标准，2 = 加倍"
	ssl.value_changed.connect(func(x: float):
		GS.settings["shake"] = x
		shake_preview.emit(x))
	srow.add_child(ssl)
	vol_sliders["shake"] = ssl
	var vib := CheckButton.new()
	vib.text = "震动（手机）"
	vib.focus_mode = Control.FOCUS_NONE
	vib.flat = true
	vib.add_theme_color_override("font_color", UITheme.INK)
	vib.add_theme_color_override("font_pressed_color", UITheme.INK)
	vib.add_theme_color_override("font_hover_color", UITheme.INK)
	vib.add_theme_color_override("font_hover_pressed_color", UITheme.INK)
	vib.button_pressed = bool(GS.settings.get("vibrate", true))
	vib.toggled.connect(func(on: bool):
		GS.settings["vibrate"] = on
		Sfx.play("click", 0.0)
		if on:
			Sfx.vibrate(40, 0.0))
	v.add_child(vib)
	var b_tal := Button.new()
	b_tal.theme_type_variation = "GhostButton"
	b_tal.focus_mode = Control.FOCUS_NONE
	b_tal.text = "乡情天赋"
	b_tal.custom_minimum_size = Vector2(170, 38)
	b_tal.pressed.connect(func():
		gear_menu.visible = false
		open_talents())
	v.add_child(b_tal)
	var b_tut := Button.new()
	b_tut.theme_type_variation = "GhostButton"
	b_tut.focus_mode = Control.FOCUS_NONE
	b_tut.text = "重看新手教程"
	b_tut.custom_minimum_size = Vector2(170, 38)
	b_tut.pressed.connect(func():
		gear_menu.visible = false
		start_tutorial())
	v.add_child(b_tut)
	v.add_child(HSeparator.new())
	btn_speed = Button.new()
	btn_speed.theme_type_variation = "GhostButton"
	btn_speed.focus_mode = Control.FOCUS_NONE
	btn_speed.custom_minimum_size = Vector2(170, 38)
	btn_speed.pressed.connect(func(): speed_pressed.emit())
	v.add_child(btn_speed)
	btn_reset = Button.new()
	btn_reset.theme_type_variation = "GhostButton"
	btn_reset.focus_mode = Control.FOCUS_NONE
	btn_reset.text = "重置存档"
	btn_reset.custom_minimum_size = Vector2(170, 38)
	btn_reset.pressed.connect(_on_reset)
	v.add_child(btn_reset)
	var tip := _label("返回键可继续游戏" if OS.has_feature("mobile") else "Esc 暂停 / 继续　1–4 倍速　R 护栏", "CaptionLabel")
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(tip)


func open_talents() -> void:
	Sfx.play("click")
	talents.open(vp_size)


# ---------- 新手教程 ----------
func start_tutorial() -> void:
	if tutorial and is_instance_valid(tutorial):
		tutorial.queue_free()
	tutorial = TutorialOverlay.new()
	tutorial.z_index = 25
	tutorial.station_area = station_area
	tutorial.finished.connect(_on_tutorial_finished)
	root.add_child(tutorial)
	set_upgrades_collapsed(false)


func _on_tutorial_finished() -> void:
	GS.tutorial_done = true
	GS.save_game()
	if sim:
		sim.hold_train = false
	show_toast("教程完成！春运开始了，祝站长一路顺风")


## 模拟事件转发给教程
func on_sim_fx(kind: String) -> void:
	if tutorial and is_instance_valid(tutorial) and tutorial.visible:
		tutorial.on_action(kind)


func _update_tutorial() -> void:
	if tutorial == null or not is_instance_valid(tutorial) or not tutorial.visible:
		return
	var tg := tutorial.current_target()
	sim.hold_train = tg == "door"
	var wp := Vector2.INF
	tutorial.target_rect = Rect2()
	match tg:
		"window":
			wp = sim.window_pos(0) + Vector2(0, -6)
		"gate":
			wp = sim.gate_pos(0)
		"door":
			if sim.train_present and sim.train_anim >= 1.0 and sim.door_q.size() > 0:
				var best := 0
				for d in sim.door_q.size():
					if sim.door_q[d].size() > sim.door_q[best].size():
						best = d
				wp = sim.door_pos(best) + Vector2(0, -28)
			else:
				wp = Vector2(360, 66)
		"upgrade":
			if upg_collapsed:
				set_upgrades_collapsed(false)
			var target_id := "clerk"
			if not GS.can_buy("clerk"):
				for u in GS.UPGRADES:
					if GS.can_buy(u["id"]):
						target_id = u["id"]
						break
			var c: Control = upg_cards[target_id]["card"]
			if c.is_visible_in_tree():
				upg_scroll.ensure_control_visible(c)
				var r := c.get_global_rect()
				var sr := upg_scroll.get_global_rect()
				tutorial.target_rect = r.intersection(sr) if r.intersects(sr) else r
	if wp != Vector2.INF and world_to_screen.is_valid():
		tutorial.target_screen = world_to_screen.call(wp)
	else:
		tutorial.target_screen = Vector2.INF
	tutorial.place()


func _toggle_gear() -> void:
	Sfx.play("click")
	gear_menu.visible = not gear_menu.visible
	if gear_menu.visible:
		# 教程在主界面之后创建，输入顺序也要让暂停层排在它前面。
		shade.move_to_front()
		gear_menu.move_to_front()
		_layout_menu()
	else:
		GS.save_game()


func _layout_menu() -> void:
	gear_menu.reset_size()
	var k := minf(1.0, (vp_size.y - 24.0) / gear_menu.size.y)
	gear_menu.scale = Vector2(k, k)
	gear_menu.position = ((vp_size - gear_menu.size * k) * 0.5).round()


# ---------- 广播 ----------
func _build_led() -> void:
	led = LedBanner.new()
	root.add_child(led)


# ---------- 升级 ----------
func _build_upgrades() -> void:
	upg_panel = PanelContainer.new()
	root.add_child(upg_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	upg_panel.add_child(v)
	upg_head = BoxContainer.new()
	upg_head.add_theme_constant_override("separation", 6)
	v.add_child(upg_head)
	btn_collapse = _icon_button("collapse", "")
	btn_collapse.tooltip_text = "收起 / 展开升级面板"
	btn_collapse.pressed.connect(func(): set_upgrades_collapsed(not upg_collapsed))
	upg_head.add_child(btn_collapse)
	upg_title = _label("车站升级", "TitleLabel")
	upg_title.add_theme_font_size_override("font_size", 21)
	upg_head.add_child(upg_title)
	lbl_hot = _label("", "CaptionLabel")
	lbl_hot.add_theme_color_override("font_color", T.RED)
	lbl_hot.add_theme_font_override("font", T.bold())
	lbl_hot.add_theme_font_size_override("font_size", 15)
	lbl_hot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	upg_head.add_child(lbl_hot)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	upg_head.add_child(sp)
	btn_rail = _icon_button("railing", "护栏")
	btn_rail.toggle_mode = true
	btn_rail.tooltip_text = "在广场/候车厅拖动画护栏（每段 %d 经费）\n护栏会把队伍引成蛇形通道，排得更多更整齐" % int(Balance.RAILING_COST)
	btn_rail.pressed.connect(func(): railing_pressed.emit())
	upg_head.add_child(btn_rail)
	btn_undo = _icon_button("undo", "撤销")
	btn_undo.tooltip_text = "拆掉最后一段护栏"
	btn_undo.pressed.connect(func(): railing_undo_pressed.emit())
	upg_head.add_child(btn_undo)
	upg_scroll = ScrollContainer.new()
	upg_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	upg_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(upg_scroll)
	upg_grid = GridContainer.new()
	upg_grid.columns = 2
	upg_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	upg_grid.add_theme_constant_override("h_separation", 8)
	upg_grid.add_theme_constant_override("v_separation", 8)
	upg_scroll.add_child(upg_grid)
	for u in GS.UPGRADES:
		_make_upgrade_card(u)
	_refresh_upgrades()


func _set_btn_text(b: Button, text: String) -> void:
	b.text = text
	b.custom_minimum_size.x = 40 if text == "" else 38 + 16 * text.length() + 8


func set_upgrades_collapsed(on: bool) -> void:
	upg_collapsed = on
	GS.settings["upg_collapsed"] = on
	layout_changed.emit()


func _make_upgrade_card(u: Dictionary) -> void:
	var id: String = u["id"]
	var card := PanelContainer.new()
	card.theme_type_variation = "UpgradeCard"
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_PASS   # 悬停显示提示，滚轮仍能滚动列表
	upg_grid.add_child(card)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	card.add_child(h)
	var ic := UIIcon.new(id, 44, true)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(ic)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	h.add_child(v)
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 6)
	v.add_child(name_row)
	var nm := _label(u["name"], "H2Label")
	nm.add_theme_font_size_override("font_size", 16)
	# 横屏右栏只有 300–340 宽：长名字（新候车楼·二层 + Lv + “新”）超出时省略号收尾，不把整个面板撑出屏幕
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.custom_minimum_size = Vector2(56, 0)
	nm.tooltip_text = u["name"]
	name_row.add_child(nm)
	var lv := _label("Lv.0", "CaptionLabel")
	lv.add_theme_color_override("font_color", T.GREEN)
	lv.add_theme_font_override("font", T.bold())
	name_row.add_child(lv)
	var newtag := _label("新", "CaptionLabel")
	newtag.add_theme_color_override("font_color", T.GOLD)
	newtag.add_theme_font_override("font", T.bold())
	newtag.add_theme_font_size_override("font_size", 12)
	var nsb := T.sb(T.RED, 6, Color.TRANSPARENT, 0, 2.0)
	nsb.content_margin_left = 5
	nsb.content_margin_right = 5
	newtag.add_theme_stylebox_override("normal", nsb)
	newtag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	newtag.visible = false
	name_row.add_child(newtag)
	var desc := _label(GS.upgrade_desc(id), "CaptionLabel")
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(90, 0)
	v.add_child(desc)
	var right := VBoxContainer.new()
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 1)
	h.add_child(right)
	var tag := _label("可升级", "CaptionLabel")
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.add_theme_color_override("font_color", T.RED)
	tag.add_theme_font_override("font", T.bold())
	tag.add_theme_font_size_override("font_size", 12)
	right.add_child(tag)
	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(80, 46)
	btn.mouse_filter = Control.MOUSE_FILTER_PASS
	btn.pressed.connect(func(): _on_buy(id))
	right.add_child(btn)
	upg_cards[id] = {"card": card, "icon": ic, "lvl": lv, "tag": tag, "btn": btn, "new": newtag, "name": nm, "era": int(u.get("era", 1))}


## 升级面板标题：横屏右栏窄，用紧凑写法和小一号字，免得把护栏 / 撤销按钮挤出面板
func _set_upg_title() -> void:
	var e := GS.era()
	if landscape:
		upg_title.text = "车站升级" if e == 1 else "升级·时代%s" % Balance.ERA_NUM[e]
		upg_title.add_theme_font_size_override("font_size", 17)
		for id in upg_cards:
			(upg_cards[id]["name"] as Label).add_theme_font_size_override("font_size", 15)
			(upg_cards[id]["new"] as Control).visible = false
	else:
		upg_title.text = "车站升级" if e == 1 else "升级 · 时代%s" % Balance.ERA_NUM[e]
		upg_title.add_theme_font_size_override("font_size", 21)
		for id in upg_cards:
			(upg_cards[id]["name"] as Label).add_theme_font_size_override("font_size", 16)
			(upg_cards[id]["new"] as Control).visible = e > 1 and int(upg_cards[id]["era"]) == e


## 进新时代：本时代的升级排到最前面、标“新”；没解锁的时代的升级藏起来
func on_era_changed() -> void:
	var e := GS.era()
	if upg_title:
		_set_upg_title()
	var order: Array = []
	for era_k in range(e, 0, -1):
		for u in GS.UPGRADES:
			if int(u.get("era", 1)) == era_k:
				order.append(u["id"])
	var i := 0
	for id in order:
		upg_grid.move_child(upg_cards[id]["card"], i)
		i += 1
	for id in upg_cards:
		var c: Dictionary = upg_cards[id]
		(c["card"] as Control).visible = int(c["era"]) <= e
		(c["new"] as Control).visible = e > 1 and int(c["era"]) == e and not landscape   # 横屏太窄：本时代升级本来就排在最前，不再标“新”
	if legend_box:
		_fill_legend()
	_refresh_upgrades()


func play_era_ceremony(era: int, year: int, tex: Texture2D) -> void:
	gear_menu.visible = false
	talents.visible = false
	ceremony.play(era, year, tex, station_area, vp_size)


func _refresh_upgrades() -> void:
	var hot := 0
	for u in GS.UPGRADES:
		if int(u.get("era", 1)) <= GS.era() and GS.can_buy(u["id"]):
			hot += 1
	if lbl_hot:
		if landscape:
			lbl_hot.text = str(hot) if hot > 0 else ""
			lbl_hot.tooltip_text = "%d 项可以升级" % hot
		else:
			lbl_hot.text = ("%d 项可升级" % hot) if hot > 0 else ""
	for u in GS.UPGRADES:
		if int(u.get("era", 1)) > GS.era():
			continue
		var id: String = u["id"]
		var c: Dictionary = upg_cards[id]
		var b: Button = c["btn"]
		var lv := GS.level(id)
		(c["lvl"] as Label).text = "Lv.%d" % lv
		var tip := GS.upgrade_tooltip(id)
		if (c["card"] as Control).tooltip_text != tip:
			(c["card"] as Control).tooltip_text = tip
			b.tooltip_text = tip
		var maxed := GS.is_maxed(id)
		var can := GS.can_buy(id)
		if maxed:
			b.text = "满级"
			b.disabled = true
		else:
			b.text = "¥ " + Fmt.num(GS.cost(id))
			b.disabled = not can
		(c["card"] as PanelContainer).theme_type_variation = "UpgradeCardMax" if maxed else ("UpgradeCardHot" if can else "UpgradeCard")
		var need_req := not GS.req_met(id)
		if need_req and not maxed:
			b.text = "未解锁"
			b.disabled = true
		(c["tag"] as Label).text = "满级" if maxed else ("先买" + str(GS.get_upgrade(str(GS.get_upgrade(id)["req"]))["name"]) if need_req else ("可升级" if can else "差 " + Fmt.num(GS.cost(id) - GS.money)))
		(c["tag"] as Label).add_theme_color_override("font_color", T.RED if can else T.DISABLED_TEXT)
		var ic: UIIcon = c["icon"]
		var dim := not can and not maxed
		if ic.dim != dim:
			ic.dim = dim
			ic.queue_redraw()


func _on_buy(id: String) -> void:
	if not GS.can_buy(id):
		Sfx.play("deny")
		return
	if GS.buy(id):
		Sfx.play("buy")
		on_sim_fx("buy")
		show_toast("升级：%s → Lv.%d" % [GS.get_upgrade(id)["name"], GS.level(id)])
		_refresh_upgrades()
		var card: Control = upg_cards[id]["card"]
		card.pivot_offset = card.size * 0.5
		card.scale = Vector2(1.04, 1.04)
		create_tween().tween_property(card, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK)


# ---------- 摆放 ----------
## 摆放 HUD，返回给车站画面留出的屏幕矩形
func layout(vp: Vector2) -> Rect2:
	landscape = vp.x > vp.y
	vp_size = vp
	var m := 8.0
	var led_h := 38.0
	_arrange_top(landscape)
	var col: UIIcon = btn_collapse.get_child(0)
	var area: Rect2
	if landscape:
		# 左栏（顶栏竖排 + 广播 + 图例）| 车站 | 右侧升级面板（可收起成一条窄边）
		var left_w := clampf(vp.x * 0.22, 270.0, 320.0)
		var side_w := 66.0 if upg_collapsed else clampf(vp.x * 0.25, 300.0, 340.0)
		top.position = Vector2(m, m)
		top.size = Vector2(left_w, 0)
		top.size = Vector2(left_w, top.get_combined_minimum_size().y)
		var y := m + top.size.y + 6
		led.position = Vector2(m, y)
		led.size = Vector2(left_w, led_h)
		y += led_h + 8
		legend.position = Vector2(m, y)
		legend.size = Vector2(left_w, 0)
		legend.visible = vp.y - y - m >= legend.get_combined_minimum_size().y
		upg_grid.columns = 1      # 先改列数，再定尺寸（否则会被旧的最小宽度撑大）
		upg_head.vertical = upg_collapsed
		upg_title.visible = not upg_collapsed
		_set_upg_title()
		_set_btn_text(btn_rail, "")    # 横屏右栏窄：护栏/撤销只留图标（悬停有提示）
		_set_btn_text(btn_undo, "")
		upg_scroll.visible = not upg_collapsed
		col.set_kind("chev_l" if upg_collapsed else "chev_r")
		upg_panel.position = Vector2(vp.x - side_w - m, m)
		upg_panel.size = Vector2(side_w, vp.y - m * 2)
		area = Rect2(left_w + m * 2, m, vp.x - left_w - side_w - m * 4, vp.y - m * 2)
	else:
		legend.visible = false
		top.position = Vector2(m, m)
		top.size = Vector2(vp.x - m * 2, 0)
		top.size = Vector2(vp.x - m * 2, top.get_combined_minimum_size().y)
		var y1 := m + top.size.y + 6
		led.position = Vector2(m, y1)
		led.size = Vector2(vp.x - m * 2, led_h)
		y1 += led_h + 4
		upg_head.vertical = false
		upg_title.visible = true
		_set_upg_title()
		_set_btn_text(btn_rail, "护栏：开" if btn_rail.button_pressed else "护栏")
		_set_btn_text(btn_undo, "撤销")
		upg_scroll.visible = not upg_collapsed
		col.set_kind("chev_u" if upg_collapsed else "chev_d")
		upg_grid.columns = 2 if vp.x >= 560 else 1
		var bottom_h := 0.0
		if upg_collapsed:
			upg_panel.size = Vector2(vp.x - m * 2, 0)
			bottom_h = upg_panel.get_combined_minimum_size().y
		else:
			bottom_h = clampf(vp.y * 0.26, 250.0, 400.0)
		upg_panel.position = Vector2(m, vp.y - bottom_h - m)
		upg_panel.size = Vector2(vp.x - m * 2, bottom_h)
		area = Rect2(m, y1, vp.x - m * 2, vp.y - bottom_h - m * 2 - y1)
	station_area = area
	_relayout_settlement()
	_relayout_overlays()
	if ceremony and ceremony.visible:
		ceremony.relayout(vp, area)
	return area


## 教程/天赋面板等浮层跟着布局走（子类化前先留空）
func _relayout_overlays() -> void:
	if gear_menu.visible:
		_layout_menu()
	if tutorial and is_instance_valid(tutorial):
		tutorial.station_area = station_area
		tutorial.place()
	if talents and talents.visible:
		talents.open(vp_size)


func _process(delta: float) -> void:
	if sim == null:
		return
	var day := sim.day_index()
	calendar.set_day(Balance.DAY_NAMES[day], sim.clock_text(), GS.year)
	progress.set_progress(GS.year_time / sim.year_length(), Balance.DAYS_PER_YEAR - 1 - day)
	lbl_money.set_value(GS.money)
	lbl_rep.set_value(roundf(GS.reputation))
	lbl_sent.set_value(GS.year_sent)
	lbl_sent_of.text = "/" + Fmt.num(GS.year_demand() - GS.year_cancelled)
	var waiting_out := sim.count_by_state[StationSim.S_WAIT_OUT]
	var sep := "\n" if landscape else " · "
	var extra := ""
	if GS.level("hall2") > 0:
		extra += " · 二楼 %d" % sim.up_list.size()
	if GS.era() >= 3 and sim.rush_active:
		extra += " · 系统繁忙"
	lbl_flow.text = ("站内 %d 人 · 站外排队 %s" + sep + "门外候车 %d · 站台 %d%s") % [sim.active_count, Fmt.num(sim.backlog), waiting_out, sim.count_by_state[StationSim.S_PLATFORM] + sim.count_by_state[StationSim.S_DOOR_Q], extra]
	var speed := "×%d" % int(Balance.DEBUG_SPEEDS[GS.debug_speed_index])
	quick_speed.text = speed
	btn_speed.text = "时间倍速  " + speed
	if reset_armed > 0.0:
		reset_armed -= delta
		if reset_armed <= 0.0:
			btn_reset.text = "重置存档"
	# “可升级”标签轻轻呼吸
	pulse_t += delta
	var a := 0.75 + 0.25 * sin(pulse_t * 4.0)
	for id in upg_cards:
		var c: Dictionary = upg_cards[id]
		if (c["card"] as PanelContainer).theme_type_variation == &"UpgradeCardHot":
			(c["tag"] as Label).modulate.a = a
		else:
			(c["tag"] as Label).modulate.a = 1.0
	_update_tutorial()
	refresh_timer -= delta
	if refresh_timer <= 0.0:
		refresh_timer = 0.25
		_refresh_upgrades()


func _on_reset() -> void:
	if reset_armed > 0.0:
		reset_armed = 0.0
		btn_reset.text = "重置存档"
		gear_menu.visible = false
		reset_pressed.emit()
	else:
		reset_armed = 3.0
		btn_reset.text = "再点一次确认清档"


func set_railing_mode(on: bool) -> void:
	btn_rail.button_pressed = on
	if not landscape:
		_set_btn_text(btn_rail, "护栏：开" if on else "护栏")


func show_toast(text: String) -> void:
	led.push(text)


# ---------- 除夕结算 ----------
func _build_settlement() -> void:
	settle = Control.new()
	settle.set_anchors_preset(Control.PRESET_FULL_RECT)
	settle.visible = false
	settle.z_index = 30
	root.add_child(settle)
	var bg := SettleBackdrop.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	settle.add_child(bg)
	settle_holder = Control.new()
	settle_holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	settle_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	settle.add_child(settle_holder)


func _stat_row(grid: GridContainer, caption: String, value: String, color := T.INK, big := false) -> void:
	var c := _label(caption, "BodyLabel")
	c.add_theme_color_override("font_color", T.INK_SOFT)
	grid.add_child(c)
	var v := _label(value, "NumberLabel" if big else "H2Label")
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_color_override("font_color", color)
	if big:
		v.add_theme_font_size_override("font_size", 30)
	grid.add_child(v)


func show_settlement(s: Dictionary, celebrate := true) -> void:
	last_summary = s
	pending_grant = float(s["grant"])
	gear_menu.visible = false
	_relayout_settlement()
	settle.visible = true
	settle.modulate.a = 0.0
	create_tween().tween_property(settle, "modulate:a", 1.0, 0.5)
	if celebrate:
		Sfx.celebrate()


func _relayout_settlement() -> void:
	if settle_holder == null or last_summary.is_empty():
		return
	for c in settle_holder.get_children():
		settle_holder.remove_child(c)
		c.queue_free()
	var s := last_summary
	var box: BoxContainer = HBoxContainer.new() if landscape else VBoxContainer.new()
	box.add_theme_constant_override("separation", 22 if landscape else 12)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	settle_holder.add_child(box)
	var col_w := 460.0 if landscape else 600.0
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(col_w, 0)
	left.add_theme_constant_override("separation", 8)
	box.add_child(left)
	var title := _label("第 %d 年 · 除夕夜" % int(s["year"]), "DisplayLabel")
	if landscape:
		title.add_theme_font_size_override("font_size", 36)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left.add_child(title)
	var sub := _label("%s · 爆竹声里，最后一趟车开出了站台" % GS.era_name() if int(s.get("era", 1)) > 1 else "爆竹声里，最后一趟车开出了站台", "LightBody")
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left.add_child(sub)
	var panel := PanelContainer.new()
	panel.theme_type_variation = "StatsPanel"
	left.add_child(panel)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("v_separation", 2)
	panel.add_child(grid)
	_stat_row(grid, "送回家", "%s 人" % Fmt.num(float(s["sent"])), T.GREEN, true)
	var cancelled := int(s.get("cancelled", 0))
	_stat_row(grid, "今年要回家的人" if cancelled == 0 else "出行人数（已扣退票 %d）" % cancelled, Fmt.num(float(s["demand"]) - cancelled))
	_stat_row(grid, "滞留车站", "%s 人" % Fmt.num(float(s["stranded"])), T.RED if int(s["stranded"]) > 0 else T.INK)
	_stat_row(grid, "口碑", "%d / 100" % int(s["reputation"]))
	_stat_row(grid, "明年拨款", "+¥ %s" % Fmt.num(pending_grant), T.GOLD_DARK)
	_stat_row(grid, "明年要回家的人", "%s 人" % Fmt.num(float(Balance.demand_for(int(s["year"]) + 1))))
	var ne := Balance.era_of(int(s["year"]) + 1)
	if ne > Balance.era_of(int(s["year"])):
		_stat_row(grid, "明年进入新时代", "时代%s「%s」" % [Balance.ERA_NUM[ne], Balance.ERA_NAMES[ne]], T.RED)
	_stat_row(grid, "获得乡情（永久）", "+%d" % int(s.get("xiangqing", 0)), T.RED)
	# 年度数据小格子
	var st: Dictionary = s.get("stats", {})
	var pct := GS.sent_pct(s)
	var tiles := [
		["送达率", "%d%%" % int(round(pct))], ["售出车票", Fmt.num(float(st.get("tickets", 0)))], ["发车", "%d 趟" % int(st.get("trains", 0))],
		["站内高峰", "%s 人" % Fmt.num(float(st.get("peak", 0)))], ["抓黄牛 / 找孩子", "%d / %d" % [int(st.get("scalpers", 0)), int(st.get("children", 0))]],
		["搬行李 / 暴雪", "%d / %d" % [int(st.get("luggage", 0)), int(st.get("snow", 0))]],
	]
	var se := int(s.get("era", 1))
	if se >= 2:
		tiles.append(["加开临客", "%d 趟" % int(st.get("called", 0))])
		tiles.append(["走绿色通道", "%s 人" % Fmt.num(float(st.get("green", 0)))])
		tiles.append(["黄牛团伙", "%d 伙" % int(st.get("gang", 0))])
	if se >= 3:
		tiles.append(["取票（已订票）", Fmt.num(float(st.get("pickup", 0)))])
		tiles.append(["抢票高峰扛住", "%d / %d" % [int(st.get("rush_fixed", 0)), int(st.get("rush", 0))]])
		tiles.append(["退票转卖", "%s 张" % Fmt.num(float(st.get("resold", 0)))])
	var sep := HSeparator.new()
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 6)
	panel.remove_child(grid)
	panel.add_child(outer)
	outer.add_child(grid)
	outer.add_child(sep)
	var cap := _label("年度数据", "CaptionLabel")
	outer.add_child(cap)
	var tg := GridContainer.new()
	tg.columns = 3
	tg.add_theme_constant_override("h_separation", 6)
	tg.add_theme_constant_override("v_separation", 6)
	outer.add_child(tg)
	for tl in tiles:
		var tile := PanelContainer.new()
		tile.theme_type_variation = "StatCard"
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tg.add_child(tile)
		var tv := VBoxContainer.new()
		tv.add_theme_constant_override("separation", -3)
		tile.add_child(tv)
		var vv := _label(tl[1], "H2Label")
		vv.add_theme_font_size_override("font_size", 17)
		tv.add_child(vv)
		tv.add_child(_label(tl[0], "CaptionLabel"))
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(col_w if not landscape else 520.0, 0)
	right.add_theme_constant_override("separation", 8)
	box.add_child(right)
	var head := _label("返乡故事", "HudTitle")
	head.add_theme_color_override("font_color", T.GOLD)
	head.add_theme_font_size_override("font_size", 22)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if not landscape else HORIZONTAL_ALIGNMENT_LEFT
	right.add_child(head)
	var i := 0
	for card in s["cards"]:
		right.add_child(TicketCard.make(str(card), i))
		i += 1
	var b := Button.new()
	b.theme_type_variation = "BigButton"
	b.focus_mode = Control.FOCUS_NONE
	b.text = "迎接第 %d 年春运" % (int(s["year"]) + 1)
	b.custom_minimum_size = Vector2(0, 60)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(func():
		Sfx.play("click")
		next_year_pressed.emit(pending_grant))
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 8)
	var bt := Button.new()
	bt.theme_type_variation = "GhostButton"
	bt.focus_mode = Control.FOCUS_NONE
	bt.text = "乡情天赋 · %d" % GS.xiangqing
	bt.add_theme_font_size_override("font_size", 18)
	bt.custom_minimum_size = Vector2(170, 60)
	bt.pressed.connect(func(): open_talents())
	brow.add_child(bt)
	brow.add_child(b)
	right.add_child(brow)
	# 故事换行和新时代统计项都会改变高度，底部的下一年按钮始终留在屏内。
	box.minimum_size_changed.connect(_fit_summary.bind(box))
	_fit_summary(box)


func _fit_summary(box: BoxContainer) -> void:
	box.reset_size()
	var available := vp_size - Vector2(40, 40)
	var k := minf(1.0, minf(available.x / box.size.x, available.y / box.size.y))
	box.scale = Vector2(k, k)
	box.position = ((vp_size - box.size * k) * 0.5).round()


func hide_settlement() -> void:
	settle.visible = false
	last_summary = {}
