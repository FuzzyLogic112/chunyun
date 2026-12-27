class_name TutorialOverlay
extends Control
## 第一次玩的引导：卖票 → 检票 → 上车 → 买第一个升级。可跳过，只出现一次（GS.tutorial_done）。
## 画一张说明卡 + 指向目标的跳动箭头和光圈。目标位置由 Hud 每帧给出（屏幕坐标）。

signal finished

const T = preload("res://scripts/ui/ui_theme.gd")

const STEPS := [
	{"title": "欢迎上任，站长！", "body": "从腊月十五到除夕，要把想回家的人都送上车。\n先学三件事：卖票 → 检票 → 上车。", "wait": "", "btn": "开始"},
	{"title": "① 卖票", "body": "点【售票1】窗口卖票：每点一下出 2 张票，赚经费。\n窗口自己也会慢慢出票。", "wait": "sell_click", "target": "window"},
	{"title": "② 检票", "body": "买到票的人进候车厅，再去检票口排队。\n点住【检票1】闸机放人进站台，按住放得更快。", "wait": "gate_click", "target": "gate"},
	{"title": "③ 上车", "body": "列车进站后，点绿皮车的车门把人塞上车。\n车门上方黄灯闪 = 门口有人在排队。（教学期间这趟车会等你）", "wait": "door_click", "target": "door"},
	{"title": "④ 升级车站", "body": "经费用来升级。亮金边的卡片就是买得起的——\n买一个试试，比如【售票员熟练度】。", "wait": "buy", "target": "upgrade"},
	{"title": "就这么简单！", "body": "之后还会遇到：黄牛（点他抓）、走失儿童（找闪光的孩子）、\n大件行李（点几下搬开）、暴雪晚点（候车厅要顶住）。\n护栏能在广场/候车厅拉出排队通道。除夕见！", "wait": "", "btn": "开始春运"},
]

var step := 0
var target_screen := Vector2.INF      # 指向的点
var target_rect := Rect2()            # 或者框住的矩形（升级卡片）
var station_area := Rect2(0, 0, 720, 800)
var card: PanelContainer
var lbl_title: Label
var lbl_body: Label
var btn_next: Button
var btn_skip: Button
var t := 0.0
var _wait_done := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	card = PanelContainer.new()
	card.theme_type_variation = "TutorialCard"
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	card.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	v.add_child(head)
	var ic := UIIcon.new("staff", 34, true)
	head.add_child(ic)
	lbl_title = Label.new()
	lbl_title.theme_type_variation = "H2Label"
	lbl_title.add_theme_font_size_override("font_size", 21)
	lbl_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(lbl_title)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	var lbl_step := Label.new()
	lbl_step.name = "Step"
	lbl_step.theme_type_variation = "CaptionLabel"
	lbl_step.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(lbl_step)
	lbl_body = Label.new()
	lbl_body.theme_type_variation = "BodyLabel"
	lbl_body.add_theme_font_size_override("font_size", 17)
	lbl_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(lbl_body)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(row)
	btn_skip = Button.new()
	btn_skip.theme_type_variation = "GhostButton"
	btn_skip.focus_mode = Control.FOCUS_NONE
	btn_skip.text = "跳过教程"
	btn_skip.custom_minimum_size = Vector2(110, 40)
	btn_skip.pressed.connect(func():
		Sfx.play("click")
		finish())
	row.add_child(btn_skip)
	btn_next = Button.new()
	btn_next.focus_mode = Control.FOCUS_NONE
	btn_next.custom_minimum_size = Vector2(130, 40)
	btn_next.pressed.connect(func():
		Sfx.play("click")
		next_step())
	row.add_child(btn_next)
	_show_step()


func _show_step() -> void:
	var s: Dictionary = STEPS[step]
	lbl_title.text = s["title"]
	lbl_body.text = s["body"]
	(card.find_child("Step", true, false) as Label).text = "%d / %d" % [step + 1, STEPS.size()]
	var waiting: bool = s.get("wait", "") != ""
	btn_next.visible = not waiting
	btn_next.text = s.get("btn", "下一步")
	btn_skip.visible = step < STEPS.size() - 1
	_wait_done = false
	place()


func current_target() -> String:
	return str(STEPS[step].get("target", ""))


func next_step() -> void:
	if step >= STEPS.size() - 1:
		finish()
		return
	step += 1
	_show_step()


## Hud 转发的玩家动作（sell_click / gate_click / door_click / buy）
func on_action(kind: String) -> void:
	if _wait_done or not visible:
		return
	if STEPS[step].get("wait", "") == kind:
		_wait_done = true
		# 稍等一下让玩家看到反馈再翻页
		get_tree().create_timer(0.7).timeout.connect(func():
			if is_inside_tree() and visible:
				next_step())


func finish() -> void:
	visible = false
	finished.emit()


func place() -> void:
	if card == null:
		return
	var w := minf(station_area.size.x - 16.0, 480.0)
	card.size = Vector2(w, 0)
	card.reset_size()
	card.size.x = w
	var h := card.get_combined_minimum_size().y
	var x := station_area.position.x + (station_area.size.x - w) * 0.5
	var y := station_area.position.y + 8.0
	# 目标在画面上半部时，把说明卡放到下面，别挡住
	var ty := target_screen.y if target_screen != Vector2.INF else (target_rect.get_center().y if target_rect.size != Vector2.ZERO else INF)
	if ty != INF and ty < station_area.position.y + station_area.size.y * 0.45:
		y = station_area.end.y - h - 8.0
	card.position = Vector2(x, y)


func _process(delta: float) -> void:
	if not visible:
		return
	t += delta
	queue_redraw()


func _draw() -> void:
	var pulse := 0.5 + 0.5 * sin(t * 5.0)
	if target_rect.size != Vector2.ZERO:
		var r := target_rect.grow(4.0 + pulse * 3.0)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(T.GOLD, 0.0)
		sb.set_corner_radius_all(12)
		sb.border_color = Color(T.GOLD, 0.75 + 0.25 * pulse)
		sb.set_border_width_all(4)
		draw_style_box(sb, r)
		_arrow(Vector2(r.get_center().x, r.position.y), true)
	elif target_screen != Vector2.INF:
		var c := target_screen
		draw_circle(c, 30.0 + pulse * 8.0, Color(T.GOLD, 0.16))
		draw_arc(c, 30.0 + pulse * 8.0, 0, TAU, 40, Color(T.GOLD, 0.9), 4.0, true)
		draw_arc(c, 42.0 + pulse * 10.0, 0, TAU, 40, Color(T.GOLD, 0.35 * (1.0 - pulse)), 3.0, true)
		_arrow(c + Vector2(0, -36), true)


## 跳动的金色大箭头，尖端指向 tip
func _arrow(tip: Vector2, down: bool) -> void:
	var bob := absf(sin(t * 4.0)) * 10.0
	var d := 1.0 if down else -1.0
	var p := tip - Vector2(0, d * bob)
	var pts := PackedVector2Array([p, p + Vector2(-18, -22 * d), p + Vector2(-7, -22 * d), p + Vector2(-7, -48 * d),
		p + Vector2(7, -48 * d), p + Vector2(7, -22 * d), p + Vector2(18, -22 * d)])
	var sh := PackedVector2Array()
	for q in pts:
		sh.append(q + Vector2(2, 3))
	draw_colored_polygon(sh, Color(0, 0, 0, 0.35))
	draw_colored_polygon(pts, T.GOLD)
	pts.append(pts[0])
	draw_polyline(pts, T.RED_DARK, 2.5, true)
