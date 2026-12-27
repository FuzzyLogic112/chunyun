class_name SettleBackdrop
extends Control
## 除夕结算页背景：中国红底 + 暗纹 + 灯笼 + 烟花（升空拖尾、炸开、下坠）+ 底部绿皮车开出站。

const T = preload("res://scripts/ui/ui_theme.gd")
const FW_COLORS := [Color("ffd65a"), Color("ff6b4a"), Color("fff4d6"), Color("ffb02e"), Color("ff9ad5")]

var rockets: Array = []
var sparks: Array = []
var timer := 0.3
var train_x := 260.0
var puffs: Array = []
var t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if t == 0.0:
		# 一打开就有几朵烟花
		for k in 4:
			var c: Vector2 = Vector2(randf_range(0.12, 0.88) * size.x, randf_range(0.05, 0.18) * size.y)
			var col: Color = FW_COLORS[randi() % FW_COLORS.size()]
			for j in 28:
				var a := TAU * j / 28.0
				sparks.append({"p": c, "v": Vector2(cos(a), sin(a)) * randf_range(120, 190), "c": col, "t": randf_range(0.0, 0.5)})
	t += delta
	timer -= delta
	if timer <= 0.0:
		timer = randf_range(0.18, 0.45)
		# 烟花只在上方和两侧空白处炸开，不被结算卡片挡住
		var tx := randf_range(0.06, 0.94) * size.x
		var ty := randf_range(0.04, 0.2) * size.y
		if size.x > size.y and randf() < 0.5:
			tx = randf_range(0.02, 0.12) * size.x if randf() < 0.5 else randf_range(0.88, 0.98) * size.x
			ty = randf_range(0.1, 0.6) * size.y
		rockets.append({"p": Vector2(tx + randf_range(-30, 30), size.y - 60), "ty": ty, "tx": tx,
			"c": FW_COLORS[randi() % FW_COLORS.size()], "life": 1.0, "v": Vector2.ZERO})
	for r in rockets:
		var to: Vector2 = Vector2(r["tx"], r["ty"]) - r["p"]
		r["v"] = to.normalized() * 1300.0
		r["p"] += r["v"] * delta
		if to.length() < 20.0:
			r["life"] = 0.0
	for r in rockets.filter(func(r): return r["life"] <= 0.0):
		var n := 28
		for k in n:
			var a := TAU * k / n + randf() * 0.1
			sparks.append({"p": r["p"], "v": Vector2(cos(a), sin(a)) * randf_range(120, 190), "c": r["c"], "t": 0.0})
	rockets = rockets.filter(func(r): return r["life"] > 0.0)
	for s in sparks:
		s["t"] += delta
		s["p"] += s["v"] * delta
		s["v"] *= 0.97
		s["v"].y += 70.0 * delta
	sparks = sparks.filter(func(s): return s["t"] < 2.2)
	# 绿皮车循环开出
	train_x += delta * 130.0
	if train_x > size.x + 700.0:
		train_x = -20.0
	if randf() < delta * 6.0:
		puffs.append({"p": Vector2(train_x - 18, size.y - 78), "t": 0.0})
	for p in puffs:
		p["t"] += delta
		p["p"] += Vector2(-30, -22) * delta
	puffs = puffs.filter(func(p): return p["t"] < 2.2)
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	# 红底渐变
	var bands := 24
	for i in bands:
		var k := float(i) / bands
		var c := T.RED.lerp(T.RED_DEEP, absf(k - 0.35) * 1.4)
		draw_rect(Rect2(0, h * k, w, h / bands + 1), c)
	# 暗纹“福”
	var f := T.bold()
	for row in int(h / 150.0) + 1:
		for col in int(w / 150.0) + 1:
			var p := Vector2(col * 150 + (75 if row % 2 else 0), row * 150 + 110)
			draw_string(f, p, "福", HORIZONTAL_ALIGNMENT_LEFT, -1, 64, Color(T.GOLD, 0.05))
	# 顶部挂灯笼
	for i in 2:
		var x := 50.0 if i == 0 else w - 50.0
		var sw := sin(t * 1.6 + i) * 3.0
		_lantern(Vector2(x + sw, 70), 26.0)
	# 烟花
	for r in rockets:
		draw_line(r["p"], r["p"] - r["v"] * 0.05, Color(r["c"], 0.8), 2.0)
		draw_circle(r["p"], 2.5, Color.WHITE)
	for s in sparks:
		var c: Color = s["c"]
		c.a = clampf(2.2 - s["t"], 0.0, 1.0)
		draw_line(s["p"], s["p"] - s["v"] * 0.06, c, 3.0)
		draw_circle(s["p"], 2.6, Color(1, 1, 0.9, c.a))
	# 底部：远处县城剪影 + 站台 + 开出的绿皮车
	var gy := h - 48.0
	var town := PackedVector2Array([Vector2(0, gy)])
	var x := 0.0
	var seed_h := [30, 46, 22, 58, 34, 40, 26, 50, 36, 28]
	var i := 0
	while x < w:
		var bh: float = seed_h[i % seed_h.size()]
		town.append(Vector2(x, gy - bh))
		town.append(Vector2(x + 44, gy - bh))
		x += 44
		i += 1
	town.append(Vector2(w, gy))
	draw_colored_polygon(town, Color(T.RED_DEEP, 0.75))
	draw_rect(Rect2(0, gy, w, 48), Color("2a0a0c"))
	draw_rect(Rect2(0, gy + 30, w, 3), Color("8a6a50"))
	for s in int(w / 14.0) + 1:
		draw_rect(Rect2(s * 14, gy + 33, 6, 4), Color("4a2a20"))
	for p in puffs:
		var a := clampf(1.0 - p["t"] / 2.2, 0.0, 1.0) * 0.5
		draw_circle(p["p"], 6.0 + p["t"] * 9.0, Color(1, 0.95, 0.9, a))
	_train(Vector2(train_x, gy + 30))


func _lantern(c: Vector2, r: float) -> void:
	draw_line(c - Vector2(0, r + 60), c - Vector2(0, r), T.GOLD_DARK, 2.0)
	draw_rect(Rect2(c.x - r * 0.45, c.y - r - 4, r * 0.9, 6), T.GOLD_DARK)
	draw_circle(c, r, Color("e02a2a"))
	draw_circle(c + Vector2(-r * 0.25, -r * 0.25), r * 0.5, Color(1, 0.6, 0.4, 0.25))
	for k in [-0.55, 0.0, 0.55]:
		draw_line(c + Vector2(r * k, -r * 0.9), c + Vector2(r * k, r * 0.9), Color(T.RED_DEEP, 0.5), 1.5)
	draw_rect(Rect2(c.x - r * 0.45, c.y + r - 2, r * 0.9, 6), T.GOLD_DARK)
	for k in 5:
		draw_line(c + Vector2(-6 + k * 3, r + 4), c + Vector2(-6 + k * 3, r + 22), T.GOLD, 1.5)


## 绿皮车：车头在右（往右开），后面拖 6 节
func _train(front: Vector2) -> void:
	var car_w := 92.0
	var car_h := 30.0
	for k in 7:
		var x := front.x - 70 - k * (car_w + 4) + 4.0
		if x + car_w < 0:
			break
		if k == 0:
			var loco := StyleBoxFlat.new()
			loco.bg_color = Color("2a6b47")
			loco.corner_radius_top_right = 14
			loco.corner_radius_top_left = 4
			draw_style_box(loco, Rect2(front.x - 70, front.y - car_h - 4, 70, car_h))
			draw_rect(Rect2(front.x - 70, front.y - 16, 70, 4), T.CREAM)
			draw_rect(Rect2(front.x - 24, front.y - car_h + 2, 16, 9), Color("ffe6a0"))
			draw_circle(Vector2(front.x - 4, front.y - 10), 3.0, Color("fff2b0"))
			continue
		var r := Rect2(x, front.y - car_h - 4, car_w, car_h)
		var s := StyleBoxFlat.new()
		s.bg_color = T.GREEN
		s.corner_radius_top_left = 6
		s.corner_radius_top_right = 6
		draw_style_box(s, r)
		draw_rect(Rect2(r.position.x, r.position.y - 3, r.size.x, 4), Color("3c4440"))
		for wi in 6:
			draw_rect(Rect2(r.position.x + 6 + wi * 14.5, r.position.y + 5, 10, 8), Color("ffd98a"))
		draw_rect(Rect2(r.position.x, r.position.y + 17, r.size.x, 3), T.CREAM)
		draw_circle(Vector2(r.position.x + 14, front.y - 2), 3.5, Color("1a1a1a"))
		draw_circle(Vector2(r.end.x - 14, front.y - 2), 3.5, Color("1a1a1a"))
