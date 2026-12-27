extends Node2D
## 车站美术（全部代码绘制，配色来自 UITheme）。同一个脚本按 mode 分四层：
##   "static"  地面、铁轨、站台、墙、候车室长椅、售票亭、检票闸机、广场、横幅（只在窗口/闸机数、日子变化时重画）
##   "dynamic" 天空（黄昏到夜晚）、列车进出站、排队人数、闸机转动（每帧）——画在人群下面
##   "overlay" 黄牛 / 走失儿童标记、拖拽中的护栏、列车提示（每帧）——画在人群上面
##   "glow"    夜里的灯光（加色混合）
## 世界坐标与 sim.gd 一致（720×960，另外往上画天空、往下画入口横幅、往两边画站外地面）。

const T = preload("res://scripts/ui/ui_theme.gd")

var sim: StationSim
var mode := "static"
var overlay: bool:      # 兼容旧接口
	set(v):
		if v:
			mode = "overlay"
var drag_from := Vector2.INF
var drag_to := Vector2.INF
var railing_mode := false

var font: Font
var bold: Font
var _sig := ""
var _was_present := false
var _depart_t := -1.0
var _depart_cars := 4
var _gate_rot: Array[float] = []
var _glow_tex: Texture2D
# 点击反馈（只在 overlay 层用）：飘字 + 小纸片粒子
var popups: Array = []      # [pos, text, color, age, size]
var parts: Array = []       # [pos, vel, age, life, color, size, spin]
var _snow_a := 0.0          # 暴雪画面淡入淡出
# v0.3 打击感：被点中的售票亭 / 闸机牌 / 车门做“压扁-弹起”，外加冲击波圆环
var bounces: Array = []     # [kind, idx, age]
var rings: Array = []       # [pos, age, life, radius, color, width]

static var tex_terrazzo: ImageTexture
static var tex_paving: ImageTexture
static var tex_concrete: ImageTexture
static var tex_gravel: ImageTexture
# v0.4 时代翻新：时代二瓷砖 + 红灰广场砖，时代三抛光花岗岩
static var tex_tile2: ImageTexture
static var tex_tile3: ImageTexture
static var tex_paving2: ImageTexture
static var tex_paving3: ImageTexture
var showcase_t := -1.0      # 时代过场：新车进站展示（-1 = 不显示）

const SKY_TOP := -420.0
const SIDE_L := -760.0
const SIDE_R := 1480.0
const BANNER_Y := 966.0


func _ready() -> void:
	font = T.font()
	bold = T.bold()
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	if tex_terrazzo == null:
		_make_textures()
	if mode == "glow":
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = m
		var g := Gradient.new()
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 128
		gt.height = 128
		_glow_tex = gt


# ---------- 程序生成的地面纹理 ----------
static func _noise_img(sz: int, base: Color, jitter: float, rng: RandomNumberGenerator) -> Image:
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in sz:
		for x in sz:
			var j := rng.randf_range(-jitter, jitter)
			img.set_pixel(x, y, Color(base.r + j, base.g + j, base.b + j))
	return img


static func _make_textures() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1990
	# 水磨石：米灰底 + 彩色石子
	var tz := _noise_img(128, T.TERRAZZO, 0.015, rng)
	var chips := [Color("7c7468"), Color("a3553c"), Color("f4efe4"), Color("5f6f62"), Color("2f2b27"), Color("c9a77a")]
	for k in 380:
		var c: Color = chips[rng.randi() % chips.size()]
		var x := rng.randi() % 128
		var y := rng.randi() % 128
		var r := rng.randi() % 3
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if dx * dx + dy * dy <= r * r + rng.randi() % 2:
					tz.set_pixel((x + dx + 128) % 128, (y + dy + 128) % 128, c.lerp(T.TERRAZZO, 0.55))
	tex_terrazzo = ImageTexture.create_from_image(tz)
	# 广场：灰色方砖 + 砂浆缝
	var pv := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for ty in 2:
		for tx in 2:
			var tone := 0.0 if (tx + ty) % 2 == 0 else -0.04
			for y in 32:
				for x in 32:
					var edge := x == 0 or y == 0
					var b := Color("a9a294") if not edge else Color("7d776c")
					var j := rng.randf_range(-0.03, 0.03) + tone
					pv.set_pixel(tx * 32 + x, ty * 32 + y, Color(b.r + j, b.g + j, b.b + j))
	tex_paving = ImageTexture.create_from_image(pv)
	# 站台：水泥
	var cc := _noise_img(64, Color("bdb5a5"), 0.035, rng)
	for x in 64:
		cc.set_pixel(x, 0, Color("958d7f"))
	tex_concrete = ImageTexture.create_from_image(cc)
	# 道砟碎石
	var gv := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var stones := [Color("6e665c"), Color("595249"), Color("847b6f"), Color("4a443d"), Color("776e63")]
	for y in 64:
		for x in 64:
			gv.set_pixel(x, y, stones[(x / 2 * 7 + y / 2 * 13 + rng.randi() % 3) % stones.size()])
	tex_gravel = ImageTexture.create_from_image(gv)
	# 时代二：候车厅米白瓷砖（40px，灰缝）
	var t2 := Image.create(80, 80, false, Image.FORMAT_RGBA8)
	for y in 80:
		for x in 80:
			var edge := x % 40 == 0 or y % 40 == 0
			var base := Color("e7e2d6") if ((x / 40 + y / 40) % 2 == 0) else Color("dcd6c8")
			var j := rng.randf_range(-0.012, 0.012)
			var c := Color("b9b1a2") if edge else Color(base.r + j, base.g + j, base.b + j)
			t2.set_pixel(x, y, c)
	tex_tile2 = ImageTexture.create_from_image(t2)
	# 时代三：浅灰花岗岩大板（细碎黑白点 + 很淡的缝）
	var t3 := _noise_img(128, Color("cfd2d4"), 0.02, rng)
	for k in 900:
		var c3: Color = [Color("8d9196"), Color("f2f3f4"), Color("5d6166"), Color("b4a89a")][rng.randi() % 4]
		t3.set_pixel(rng.randi() % 128, rng.randi() % 128, c3.lerp(Color("cfd2d4"), 0.45))
	for x in 128:
		t3.set_pixel(x, 0, Color("aeb2b6"))
		t3.set_pixel(0, x, Color("aeb2b6"))
	tex_tile3 = ImageTexture.create_from_image(t3)
	# 时代二广场：红灰相间的连锁砖
	var p2 := Image.create(48, 48, false, Image.FORMAT_RGBA8)
	for y in 48:
		for x in 48:
			var row := y / 12
			var xo := (x + (6 if row % 2 == 1 else 0)) % 48
			var edge2 := y % 12 == 0 or xo % 24 == 0
			var b2 := Color("a2544a") if ((xo / 24 + row) % 3 == 0) else Color("9f9a90")
			var j2 := rng.randf_range(-0.03, 0.03)
			p2.set_pixel(x, y, Color("6f6a62") if edge2 else Color(b2.r + j2, b2.g + j2, b2.b + j2))
	tex_paving2 = ImageTexture.create_from_image(p2)
	# 时代三广场：浅色花岗岩大板 + 深色收边
	var p3 := _noise_img(96, Color("c4c2bc"), 0.025, rng)
	for x in 96:
		p3.set_pixel(x, 0, Color("8f8d88"))
		p3.set_pixel(0, x, Color("8f8d88"))
		p3.set_pixel(x, 48, Color("a9a7a1"))
	tex_paving3 = ImageTexture.create_from_image(p3)


# ---------- 每帧 ----------
func _process(_delta: float) -> void:
	if sim == null:
		return
	if mode == "static":
		var s := "%d|%d|%d|%s|%d|%.2f|%d|%d|%d|%d|%d" % [sim.window_q.size(), sim.gate_q.size(), GS.railings.size(), railing_mode, _festive_level(), sim.label_scale,
			GS.era(), GS.level("hall2"), GS.level("green"), GS.level("mother"), GS.machine_count()]
		if s != _sig:
			_sig = s
			queue_redraw()
		return
	if mode == "overlay":
		_tick_fx(_delta)
		_snow_a = move_toward(_snow_a, 1.0 if sim.snow_active else 0.0, _delta * 0.8)
	if mode == "dynamic":
		if _was_present and not sim.train_present:
			_depart_t = 0.0
			_depart_cars = sim.train_cars
		_was_present = sim.train_present
		if _depart_t >= 0.0:
			_depart_t += _delta * maxf(1.0, sim.speed_mult * 0.5)
			if _depart_t > 3.0:
				_depart_t = -1.0
		if showcase_t >= 0.0:
			showcase_t += _delta
		while _gate_rot.size() < sim.gate_q.size():
			_gate_rot.append(0.0)
		for g in sim.gate_q.size():
			var spin := 9.0 if g == sim.held_gate else (2.0 if not sim.gate_q[g].is_empty() else 0.0)
			_gate_rot[g] += _delta * spin
	queue_redraw()


func _festive_level() -> int:
	var d := sim.day_index()
	return 2 if d >= Balance.DAYS_PER_YEAR - 1 else (1 if d >= 8 else 0)


## 当天时刻（6:00–24:00）
func _hour() -> float:
	var f := fmod(GS.year_time, Balance.SECONDS_PER_DAY) / Balance.SECONDS_PER_DAY
	if GS.year_time >= sim.year_length():
		f = 0.999
	return 6.0 + f * 18.0


## 0 = 白天，1 = 深夜
static func night_factor(h: float) -> float:
	if h < 7.5:
		return clampf((7.5 - h) / 1.5, 0.0, 1.0) * 0.6
	if h < 16.0:
		return 0.0
	return clampf((h - 16.0) / 3.5, 0.0, 1.0)


## 场景整体色调（给 CanvasModulate 用），夜里偏蓝但保持可读
static func ambient(h: float) -> Color:
	var keys := [[6.0, Color(0.92, 0.86, 0.85)], [8.0, Color(1.0, 0.98, 0.95)], [15.5, Color(1.0, 0.98, 0.95)],
		[17.5, Color(1.0, 0.88, 0.78)], [19.5, Color(0.78, 0.78, 0.92)], [24.0, Color(0.72, 0.74, 0.9)]]
	return _key_color(keys, h)


static func _key_color(keys: Array, h: float) -> Color:
	for i in keys.size() - 1:
		if h <= keys[i + 1][0]:
			var a: float = keys[i][0]
			var b: float = keys[i + 1][0]
			return (keys[i][1] as Color).lerp(keys[i + 1][1], clampf((h - a) / (b - a), 0.0, 1.0))
	return keys[keys.size() - 1][1]


func _draw() -> void:
	if sim == null:
		return
	match mode:
		"static": _draw_static()
		"dynamic": _draw_dynamic()
		"overlay": _draw_overlay()
		"glow": _draw_glow()


# ---------- 小工具 ----------
func _text(p: Vector2, s: String, sz: int, c: Color, f: Font = null, w := 400.0) -> void:
	draw_string(f if f else font, p - Vector2(w * 0.5, 0), s, HORIZONTAL_ALIGNMENT_CENTER, w, sz, c)


## 车站内文字字号：按 sim.label_scale 放大
func _fs(base: float) -> int:
	return int(round(base * sim.label_scale))


## 带底板的标签（站牌/售票牌）：宽度随文字走
func _plate(center: Vector2, s: String, sz: int, bg: Color, fg: Color, border: Color, bw := 2) -> void:
	var w := bold.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x + 10.0
	var h := sz + 5.0
	_box(Rect2(center.x - w * 0.5, center.y - h * 0.5, w, h), bg, 3, border, bw, 1)
	draw_string(bold, Vector2(center.x - w * 0.5, center.y + sz * 0.36), s, HORIZONTAL_ALIGNMENT_CENTER, w, sz, fg)


func _box(r: Rect2, c: Color, radius := 4, border := Color.TRANSPARENT, bw := 0, shadow := 0) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(radius)
	if bw > 0:
		s.border_color = border
		s.set_border_width_all(bw)
	if shadow > 0:
		s.shadow_color = T.SHADOW
		s.shadow_size = shadow
		s.shadow_offset = Vector2(0, 2)
	s.anti_aliasing = true
	draw_style_box(s, r)


func _chip(center: Vector2, s: String, bg := Color(0.1, 0.07, 0.05, 0.78), fg := T.CREAM, sz := 12) -> void:
	var w := bold.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x + 12.0
	_box(Rect2(center.x - w * 0.5, center.y - sz * 0.5 - 3, w, sz + 6), bg, 8)
	draw_string(bold, Vector2(center.x - w * 0.5, center.y + sz * 0.36), s, HORIZONTAL_ALIGNMENT_CENTER, w, sz, fg)


func _lantern(c: Vector2, r: float) -> void:
	draw_line(c - Vector2(0, r + 6), c - Vector2(0, r), T.GOLD_DARK, 1.0)
	draw_rect(Rect2(c.x - r * 0.5, c.y - r - 1.5, r, 2.5), T.GOLD_DARK)
	draw_circle(c, r, Color("d9262b"))
	draw_circle(c + Vector2(-r * 0.3, -r * 0.3), r * 0.45, Color(1, 0.55, 0.4, 0.35))
	draw_line(c + Vector2(0, -r), c + Vector2(0, r), Color(T.RED_DEEP, 0.5), 1.0)
	draw_rect(Rect2(c.x - r * 0.5, c.y + r - 1, r, 2.5), T.GOLD_DARK)
	draw_line(c + Vector2(0, r + 1.5), c + Vector2(0, r + 6), T.GOLD, 1.0)


# ================= 静态层 =================
func _draw_static() -> void:
	_draw_side_ground()
	# 道床 + 远处一股道
	draw_texture_rect(tex_gravel, Rect2(SIDE_L, 0, SIDE_R - SIDE_L, 104), true)
	_draw_rail_line(26.0, Color("8d8a85"))
	_draw_rail_line(97.0, Color("a7a39c"))
	# 站台
	draw_rect(Rect2(SIDE_L, 100, SIDE_R - SIDE_L, 6), Color("e9e4d8"))
	draw_texture_rect(tex_concrete, Rect2(0, 106, 720, 98), true)
	draw_rect(Rect2(0, 106, 720, 5), Color("e6c13a"))      # 安全线
	for x in range(4, 720, 10):
		draw_rect(Rect2(x, 107, 5, 3), Color("c9a326"))
	for x in [70.0, 250.0, 470.0, 650.0]:                    # 雨棚柱
		draw_rect(Rect2(x - 5, 186, 10, 10), Color(0, 0, 0, 0.18))
		draw_rect(Rect2(x - 4, 184, 8, 8), T.GREEN_DARK)
	_draw_gate_wall()
	_draw_hall()
	_draw_facade()
	_draw_plaza()
	_draw_banner()
	# 护栏
	for rr in GS.railings:
		_draw_railing(Vector2(float(rr[0]), float(rr[1])), Vector2(float(rr[2]), float(rr[3])), 1.0)
	_draw_lane_arrows()
	if railing_mode:
		for r in [StationSim.PLAZA_RECT, StationSim.HALL_RECT]:
			draw_rect(r, Color(1, 0.85, 0.2, 0.10))
			draw_rect(r, Color(T.GOLD, 0.9), false, 3.0)


func _draw_side_ground() -> void:
	# 站外：冬天的土地 + 光秃秃的树 + 院墙
	draw_rect(Rect2(SIDE_L, 104, SIDE_R - SIDE_L, 1000), Color("4d4a3c"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for k in 70:
		var left := k % 2 == 0
		var x := rng.randf_range(SIDE_L + 20, -30) if left else rng.randf_range(750, SIDE_R - 20)
		var y := rng.randf_range(130, 1060)
		draw_circle(Vector2(x + 4, y + 5), 13, Color(0, 0, 0, 0.18))
		draw_circle(Vector2(x, y), 12, Color("3d4a33"))
		draw_circle(Vector2(x - 3, y - 3), 7, Color("4f5d40"))
	for k in 160:
		var x2 := rng.randf_range(SIDE_L, SIDE_R)
		if x2 > -10 and x2 < 730:
			continue
		draw_rect(Rect2(x2, rng.randf_range(110, 1060), 2, 2), Color("5f5a48"))
	# 院墙：时代一红砖、时代二水泥白墙、时代三铁艺栏杆
	var e := GS.era()
	for x in [-10.0, 720.0]:
		if e == 1:
			draw_rect(Rect2(x, 104, 10, 900), Color("8a3b2b"))
			for y in range(104, 1004, 8):
				draw_line(Vector2(x, y), Vector2(x + 10, y), Color("6b2c20"), 1.0)
		elif e == 2:
			draw_rect(Rect2(x, 104, 10, 900), Color("d9d6ce"))
			draw_rect(Rect2(x, 104, 3, 900), Color("b5b1a7"))
		else:
			draw_rect(Rect2(x + 3, 104, 3, 900), Color("4b525a"))
			for y in range(104, 1004, 12):
				draw_rect(Rect2(x, y, 10, 2), Color("6d7480"))
	# 入口外的马路
	draw_rect(Rect2(SIDE_L, 1000, SIDE_R - SIDE_L, 120), Color("3c3a36"))
	for x in range(int(SIDE_L), int(SIDE_R), 60):
		draw_rect(Rect2(x, 1046, 30, 4), Color("d8d2c0"))


func _draw_rail_line(y: float, c: Color) -> void:
	for x in range(int(SIDE_L), int(SIDE_R), 14):
		draw_rect(Rect2(x, y + 2, 9, 5), Color("4a3626"))
	draw_rect(Rect2(SIDE_L, y - 1, SIDE_R - SIDE_L, 3), c)
	draw_rect(Rect2(SIDE_L, y - 1, SIDE_R - SIDE_L, 1), Color(1, 1, 1, 0.35))


func _draw_gate_wall() -> void:
	var e := GS.era()
	match e:
		1:
			# 墙面：下绿上奶油（跟绿皮车一个配色）
			draw_rect(Rect2(0, 204, 720, 46), T.GREEN)
			draw_rect(Rect2(0, 204, 720, 10), T.CREAM)
			draw_rect(Rect2(0, 214, 720, 2), T.GOLD_DARK)
		2:
			# 2000 年代：白瓷砖墙 + 红色腰线
			draw_rect(Rect2(0, 204, 720, 46), Color("eceae4"))
			for x in range(0, 720, 14):
				draw_line(Vector2(x, 204), Vector2(x, 250), Color("cfcac0"), 1.0)
			for y in [216.0, 230.0, 244.0]:
				draw_line(Vector2(0, y), Vector2(720, y), Color("cfcac0"), 1.0)
			draw_rect(Rect2(0, 204, 720, 5), Color("b8bcc0"))
			draw_rect(Rect2(0, 213, 720, 3), T.RED)
		_:
			# 2010 年前后：深灰玻璃幕墙 + 暖色灯带
			draw_rect(Rect2(0, 204, 720, 46), Color("3a4149"))
			for x in range(0, 720, 48):
				draw_rect(Rect2(x, 204, 2, 46), Color("596370"))
			draw_rect(Rect2(0, 204, 720, 4), Color("8b96a3"))
			draw_rect(Rect2(0, 213, 720, 2), Color(1.0, 0.75, 0.35, 0.8))
			for x in range(10, 720, 96):
				draw_line(Vector2(x, 220), Vector2(x + 26, 246), Color(1, 1, 1, 0.08), 6.0)
	draw_rect(Rect2(0, 248, 720, 4), Color(0, 0, 0, 0.25))
	var fest := _festive_level()
	for g in sim.gate_q.size():
		var gp := sim.gate_pos(g)
		# 门洞（地面通道）
		var floor_c := Color("cfc6b4") if e == 1 else (Color("dedad2") if e == 2 else Color("b9bec4"))
		draw_rect(Rect2(gp.x - 30, 216, 60, 34), floor_c)
		draw_rect(Rect2(gp.x - 30, 216, 60, 34), Color(0, 0, 0, 0.15), false, 1.0)
		_gate_plate(Vector2(gp.x, 209), g)
		# 两侧机柜
		for sx in [-1.0, 1.0]:
			var cx: float = gp.x + sx * 21.0
			var cab := Color("8f9a93") if e == 1 else (Color("c7ccd0") if e == 2 else Color("2c3138"))
			_box(Rect2(cx - 6, 222, 12, 24), cab, 2, cab.darkened(0.4), 1, 1)
			draw_rect(Rect2(cx - 4, 224, 8, 4), Color("2b302d") if e < 3 else Color("3ad17a"))
		_staff(Vector2(gp.x + 32, 246))
	if sim.has_green():
		var gp2 := sim.green_pos()
		draw_rect(Rect2(gp2.x - 22, 216, 44, 34), Color("cfe8d6"))
		draw_rect(Rect2(gp2.x - 22, 216, 44, 34), Color("2f8a55"), false, 2.0)
		_plate(Vector2(gp2.x, 209), "绿色通道", _fs(12), Color("2f8a55"), Color.WHITE, Color("1d5c37"))
		_box(Rect2(gp2.x - 4, 224, 8, 20), Color("2f8a55"), 2)
	if fest > 0:
		var n := 9 if fest == 1 else 15
		for k in n:
			var x := 720.0 * (k + 0.5) / n
			var near := false
			for g in sim.gate_q.size():
				if absf(sim.gate_pos(g).x - x) < 40.0:
					near = true
			if sim.has_green() and x < 80.0:
				near = true
			if not near:
				if e == 3:
					_knot(Vector2(x, 230), 5.0)
				else:
					_lantern(Vector2(x, 228), 5.5)


## 检票口牌子：时代一搪瓷白底蓝字；时代二绿底白字灯箱；时代三黑底橙字 LED
func _gate_plate(c: Vector2, g: int) -> void:
	match GS.era():
		1: _plate(c, "检票%d" % (g + 1), _fs(14), T.ENAMEL_WHITE, T.ENAMEL_BLUE, T.ENAMEL_BLUE)
		2: _plate(c, "检票口%d" % (g + 1), _fs(13), Color("1f7a4d"), Color.WHITE, Color("0f4a2d"))
		_: _plate(c, "检票 A%d" % (g + 1), _fs(14), Color("15181c"), Color("ffb52e"), Color("4a5058"))


## 站务员小人（制服按时代变）：90 年代藏蓝大檐帽；2000 年代藏青西装红袖标；2010 年浅蓝衬衫深色马甲
func _staff(p: Vector2) -> void:
	var e := GS.era()
	var coat := Color("23305a") if e == 1 else (Color("1d2438") if e == 2 else Color("2a3140"))
	draw_circle(p + Vector2(0.5, 1.5), 3.4, Color(0, 0, 0, 0.25))
	draw_rect(Rect2(p.x - 3, p.y - 7, 6, 7), coat)
	if e == 3:
		draw_rect(Rect2(p.x - 3, p.y - 7, 6, 2.2), Color("8fb8de"))
	if e == 2:
		draw_rect(Rect2(p.x - 3, p.y - 5.5, 1.8, 2), T.RED)
	draw_circle(p + Vector2(0, -9), 2.4, Color("e9c49a"))
	draw_rect(Rect2(p.x - 2.8, p.y - 12.2, 5.6, 2.0), coat if e < 3 else Color("1f2430"))
	draw_rect(Rect2(p.x - 3.4, p.y - 10.6, 6.8, 0.9), T.GOLD if e == 1 else Color("c9cfd6"))


## 中国结（时代三的节日装饰）
func _knot(c: Vector2, r: float) -> void:
	draw_line(c - Vector2(0, r + 5), c - Vector2(0, r), T.GOLD_DARK, 1.0)
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0)]), Color("d9262b"))
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r * 0.5), c + Vector2(r * 0.5, 0), c + Vector2(0, r * 0.5), c + Vector2(-r * 0.5, 0)]), T.RED_DARK)
	draw_line(c + Vector2(0, r), c + Vector2(0, r + 6), Color("d9262b"), 1.5)


func _draw_hall() -> void:
	var r := StationSim.HALL_RECT
	var e := GS.era()
	var tex := tex_terrazzo if e == 1 else (tex_tile2 if e == 2 else tex_tile3)
	draw_texture_rect(tex, r, true)
	if e == 1:
		# 铜条分格
		var cell := 85.0
		var x := r.position.x + cell
		while x < r.end.x:
			draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color("b89a5e", 0.6), 1.0)
			x += cell
		var y := r.position.y + cell * 0.75
		while y < r.end.y:
			draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color("b89a5e", 0.6), 1.0)
			y += cell * 0.75
	elif e == 3:
		# 抛光地面的灯光倒影
		for x in [120.0, 360.0, 600.0]:
			draw_rect(Rect2(x - 40, r.position.y, 80, r.size.y), Color(1, 1, 1, 0.06))
	draw_rect(r, Color("8a7a5c") if e == 1 else Color("9aa0a6"), false, 2.0)
	var mother := GS.level("mother") > 0
	var hall2 := GS.level("hall2") > 0
	# 座椅：时代一木长椅（背靠背双排）、时代二蓝色连排塑料椅、时代三银灰金属排椅 + 充电桩
	for row in 5:
		var by := 296.0 + row * 54.0
		for col in 4:
			var bx := 44.0 + col * 162.0
			var br := Rect2(bx, by, 136, 20)
			if mother and br.intersects(StationSim.MOTHER_RECT.grow(4)):
				continue
			if hall2 and br.intersects(Rect2(630, 270, 90, 170)):
				continue
			if sim.has_green() and bx < 60.0 and by < 470.0:
				br = Rect2(bx + 34, by, 102, 20)
			match e:
				1: _bench(br)
				2: _seats(br, Color("2f63b5"), Color("9aa3ad"))
				_: _seats(br, Color("8f979f"), Color("4b525a"), true)
	# 柱子
	for px in [205.0, 515.0]:
		for py in [330.0, 492.0]:
			draw_rect(Rect2(px - 9, py - 7, 20, 20), Color(0, 0, 0, 0.18))
			match e:
				1: _box(Rect2(px - 10, py - 10, 20, 20), Color("e8e0cc"), 3, Color("b2a68a"), 2)
				2:
					_box(Rect2(px - 10, py - 10, 20, 20), Color("f4f3ef"), 2, Color("aeb4ba"), 2)
					draw_rect(Rect2(px - 10, py - 2, 20, 3), Color("2f63b5"))
				_:
					draw_circle(Vector2(px, py), 11, Color("4b525a"))
					draw_circle(Vector2(px - 3, py - 3), 4, Color(1, 1, 1, 0.18))
	# 钟 / 大屏
	if e == 1:
		draw_circle(Vector2(670, 276), 13, Color("3b2f22"))
		draw_circle(Vector2(670, 276), 11, T.ENAMEL_WHITE)
		draw_line(Vector2(670, 276), Vector2(670, 268), T.INK, 1.5)
		draw_line(Vector2(670, 276), Vector2(676, 278), T.INK, 1.5)
	elif e == 2:
		# 大屏放在检票口排队人数气泡下面、第一排座椅上面，免得被气泡盖住
		_box(Rect2(260, 275, 200, 19), Color("101410"), 3, Color("6d7480"), 2)
		_text(Vector2(360, 289), "车次  开往  检票口  状态", 12, Color("ff4a3a"), bold, 200)
	else:
		_box(Rect2(220, 275, 280, 19), Color("0f1318"), 3, Color("6d7480"), 2)
		_text(Vector2(318, 289), "K1201 北上 A1 · T3307 南下 A2", 10, Color("ffb52e"), bold, 190)
		_text(Vector2(458, 289), "正在检票", 10, Color("3ad17a"), bold, 80)
		_text(Vector2(430, 283), "候车", 11, Color("9fc6ff"), bold, 100)
	# 时代二：新候车楼二层（右侧自动扶梯 + 顶上的二层回廊）
	if hall2:
		draw_rect(Rect2(20, 252, 680, 14), Color(0.2, 0.24, 0.28, 0.35))
		for x in range(24, 700, 22):
			draw_line(Vector2(x, 252), Vector2(x, 266), Color(0.85, 0.9, 0.95, 0.6), 1.0)
		draw_line(Vector2(20, 266), Vector2(700, 266), Color("c9cfd6"), 2.0)
		var esc := Rect2(646, 290, 46, 130)
		_box(esc, Color("aab2ba"), 4, Color("6d7480"), 2, 2)
		_box(Rect2(esc.position.x + 8, esc.position.y + 4, esc.size.x - 16, esc.size.y - 8), Color("4b525a"), 2)
		for k in 14:
			var yy := esc.position.y + 8 + k * 8.5
			draw_line(Vector2(esc.position.x + 9, yy), Vector2(esc.end.x - 9, yy), Color("8b939b"), 1.0)
		_plate(Vector2(669, 280), "↑ 二楼候车", _fs(11), Color("2f63b5") if GS.era() == 2 else Color("15181c"), Color.WHITE, Color("1d3f78"))
	# 时代二：母婴候车室
	if mother:
		var m := StationSim.MOTHER_RECT
		_box(m, Color("f8e4e8"), 6, Color("d98ca0"), 3, 2)
		for k in 3:
			var cx := m.position.x + 22 + k * 36
			_box(Rect2(cx - 12, m.end.y - 26, 24, 14), Color("ffffff"), 4, Color("e3a9b6"), 2)
			draw_circle(Vector2(cx, m.end.y - 19), 3.0, Color("f2b8c4"))
		_plate(Vector2(m.get_center().x, m.position.y + 10), "母婴候车室", _fs(11), Color("e07a92"), Color.WHITE, Color("b4516a"))
	# 绿色通道：地面绿色引导带
	if sim.has_green():
		draw_rect(Rect2(28, 252, 36, 210), Color(0.25, 0.7, 0.42, 0.22))
		for yy in range(270, 460, 26):
			var c := Vector2(46, yy)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -6), c + Vector2(7, 2), c + Vector2(0, -1), c + Vector2(-7, 2)]), Color(0.18, 0.55, 0.32, 0.55))


## 时代二 / 三：连排座椅（椅面颜色 seat，钢梁 beam）
func _seats(r: Rect2, seat: Color, beam: Color, charging := false) -> void:
	draw_rect(Rect2(r.position + Vector2(2, 3), r.size), Color(0, 0, 0, 0.14))
	draw_rect(Rect2(r.position.x, r.position.y + 8, r.size.x, 4), beam)
	var n := int(r.size.x / 13.0)
	var w := r.size.x / n
	for k in n:
		var x := r.position.x + k * w
		_box(Rect2(x + 1, r.position.y, w - 2, 7), seat, 2)
		_box(Rect2(x + 1, r.position.y + 13, w - 2, 7), seat, 2)
	if charging:
		draw_rect(Rect2(r.end.x - 4, r.position.y - 4, 5, 28), Color("2c3138"))
		draw_rect(Rect2(r.end.x - 3, r.position.y - 2, 3, 3), Color("3ad17a"))


func _bench(r: Rect2) -> void:
	draw_rect(Rect2(r.position + Vector2(2, 3), r.size), Color(0, 0, 0, 0.16))
	draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 7), T.WOOD)
	draw_rect(Rect2(r.position.x, r.position.y + 13, r.size.x, 7), T.WOOD)
	draw_rect(Rect2(r.position.x, r.position.y + 8, r.size.x, 4), T.WOOD_DARK)
	for k in 3:
		draw_line(Vector2(r.position.x, r.position.y + 2 + k * 2), Vector2(r.end.x, r.position.y + 2 + k * 2), Color(T.WOOD_DARK, 0.35), 0.6)
	for ex in [r.position.x, r.end.x - 4]:
		draw_rect(Rect2(ex, r.position.y - 1, 4, 22), Color("4a2f18"))


func _draw_facade() -> void:
	var e := GS.era()
	match e:
		1:
			# 站房正面：瓦檐 + 奶油墙 + 绿墙裙
			draw_rect(Rect2(0, 570, 720, 8), Color("4c5a52"))
			for x in range(0, 720, 8):
				draw_line(Vector2(x, 570), Vector2(x, 578), Color("39443e"), 1.0)
			draw_rect(Rect2(0, 578, 720, 46), T.CREAM)
			draw_rect(Rect2(0, 620, 720, 12), T.GREEN)
			draw_rect(Rect2(0, 620, 720, 2), T.GOLD_DARK)
		2:
			# 白瓷砖墙 + 蓝玻璃带 + 不锈钢雨棚
			draw_rect(Rect2(0, 570, 720, 8), Color("b8bcc0"))
			draw_rect(Rect2(0, 578, 720, 46), Color("efede7"))
			for x in range(0, 720, 12):
				draw_line(Vector2(x, 578), Vector2(x, 624), Color("dad6cc"), 1.0)
			draw_rect(Rect2(0, 620, 720, 12), Color("2f63b5"))
			draw_rect(Rect2(0, 620, 720, 2), Color("c9cfd6"))
		_:
			# 玻璃幕墙 + 铝合金竖框
			draw_rect(Rect2(0, 570, 720, 8), Color("8b96a3"))
			draw_rect(Rect2(0, 578, 720, 46), Color("33404d"))
			for x in range(0, 720, 30):
				draw_rect(Rect2(x, 578, 2, 46), Color("6b7886"))
			draw_rect(Rect2(0, 600, 720, 1), Color("6b7886"))
			draw_rect(Rect2(0, 620, 720, 12), Color("4b525a"))
			draw_rect(Rect2(0, 620, 720, 2), Color(1.0, 0.75, 0.35, 0.8))
	var fest := _festive_level()
	var n := sim.window_q.size()
	for w in n:
		_window_art(sim.window_pos(w), w)
	if fest > 0:
		for w in n + 1:
			var x := 20.0 + 680.0 * float(w) / n
			if e == 3:
				_knot(Vector2(clampf(x, 14, 706), 590), 6.0)
			else:
				_lantern(Vector2(clampf(x, 14, 706), 590), 6.0)


## 售票处：时代一木头售票亭；时代二铝合金玻璃柜台 + 红色灯箱；时代三人工窗口是玻璃柜台、换成取票机的是蓝白自助机
func _window_art(wp: Vector2, idx: int) -> void:
	match GS.era():
		1: _booth(wp, idx)
		2: _counter(wp, idx, 2)
		_:
			if sim.is_machine(idx):
				_kiosks(wp, idx)
			else:
				_counter(wp, idx, 3)


func _counter(wp: Vector2, idx: int, e: int) -> void:
	var x := wp.x
	var frame := Color("c9ccce") if e == 2 else Color("d9dde1")
	_box(Rect2(x - 31, 579, 62, 44), frame, 2, frame.darkened(0.35), 2, 2)
	draw_rect(Rect2(x - 26, 593, 52, 21), Color("a9c8d6") if e == 2 else Color("c3dbe6"))
	draw_rect(Rect2(x - 26, 593, 52, 5), Color(1, 1, 1, 0.35))
	# 售票员（制服按时代）
	draw_circle(Vector2(x + 9, 601), 3.2, Color("3a2c22"))
	draw_rect(Rect2(x + 4, 604, 10, 8), Color("1d2438") if e == 2 else Color("8fb8de"))
	if e == 2:
		# 显示器
		draw_rect(Rect2(x - 20, 600, 12, 9), Color("d8d4c8"))
		draw_rect(Rect2(x - 19, 601, 10, 6), Color("2a4a6a"))
	else:
		draw_rect(Rect2(x - 21, 601, 14, 9), Color("1f2430"))
		draw_rect(Rect2(x - 20, 602, 12, 6), Color("5fa8e8"))
	draw_rect(Rect2(x - 29, 613, 58, 6), frame.darkened(0.25))
	draw_rect(Rect2(x - 29, 613, 58, 1.5), Color(1, 1, 1, 0.3))
	if e == 2:
		_plate(Vector2(x, 584), "售票%d" % (idx + 1), _fs(15), Color("f4f1ea"), T.RED, T.RED)
	else:
		_plate(Vector2(x, 584), "%d 人工售票" % (idx + 1) if sim.window_q.size() <= 4 else "人工%d" % (idx + 1), _fs(13), Color("15181c"), Color("ffb52e"), Color("4a5058"))


func _kiosks(wp: Vector2, idx: int) -> void:
	var x := wp.x
	draw_rect(Rect2(x - 32, 580, 64, 43), Color(0.1, 0.12, 0.15, 0.35))
	for sx in [-15.0, 15.0]:
		var kx: float = x + sx
		_box(Rect2(kx - 11, 584, 22, 38), Color("f4f6f8"), 4, Color("2f63b5"), 2, 2)
		draw_rect(Rect2(kx - 8, 588, 16, 11), Color("1e5fb0") if not sim.rush_active else Color("b3201c"))
		draw_rect(Rect2(kx - 7, 589, 14, 3), Color(1, 1, 1, 0.3))
		draw_rect(Rect2(kx - 6, 603, 12, 2), Color("2c3138"))
		draw_rect(Rect2(kx - 9, 610, 18, 8), Color("2f63b5"))
	_plate(Vector2(x, 584), "取票机", _fs(13), Color("1e5fb0"), Color.WHITE, Color("123e75"))


func _booth(wp: Vector2, idx: int) -> void:
	var x := wp.x
	_box(Rect2(x - 31, 579, 62, 44), T.WOOD, 3, T.WOOD_DARK, 2, 2)
	draw_rect(Rect2(x - 25, 596, 50, 18), Color("b9cdd0"))
	draw_rect(Rect2(x - 25, 596, 50, 4), Color(1, 1, 1, 0.35))
	# 售票员剪影
	draw_circle(Vector2(x + 9, 603), 3.2, Color("3a2c22"))
	draw_rect(Rect2(x + 4, 606, 10, 8), Color("2f4f6f"))
	# 半圆小窗口
	draw_circle(Vector2(x - 7, 612), 6.0, Color("2a211b"))
	draw_rect(Rect2(x - 13, 612, 12, 2), Color("2a211b"))
	draw_rect(Rect2(x - 29, 613, 58, 6), T.WOOD_DARK)
	draw_rect(Rect2(x - 29, 613, 58, 1.5), Color(1, 1, 1, 0.2))
	# 红底金字售票牌（放大，压在屋檐上）
	_plate(Vector2(x, 584), "售票%d" % (idx + 1), _fs(15), T.RED, T.GOLD, T.RED_DARK)


func _draw_plaza() -> void:
	var r := StationSim.PLAZA_RECT
	var e := GS.era()
	var tex := tex_paving if e == 1 else (tex_paving2 if e == 2 else tex_paving3)
	draw_texture_rect(tex, Rect2(0, 632, 720, 370), true)
	draw_rect(Rect2(0, 632, 720, 6), Color(0, 0, 0, 0.18))
	# 花坛
	for fx in [28.0, 692.0]:
		var edge := Color("7a6b55") if e == 1 else (Color("b7b2a8") if e == 2 else Color("6d7480"))
		_box(Rect2(fx - 18, 780, 36, 70), edge, 4, edge.darkened(0.25), 2)
		for k in 6:
			draw_circle(Vector2(fx - 8 + (k % 2) * 16, 792 + (k / 2) * 22), 6, Color("4f6b3a"))
			draw_circle(Vector2(fx - 8 + (k % 2) * 16, 790 + (k / 2) * 22), 2.2, Color("d94a3a") if e != 3 else Color("f2c230"))
	# 路灯
	for lp in _plaza_lamps():
		_lamp_post(lp)
	_text(Vector2(360, 948), "站 前 广 场", 15, Color(1, 1, 1, 0.35), bold)
	draw_rect(r, Color(0, 0, 0, 0), false)


func _plaza_lamps() -> Array:
	return [Vector2(14, 690), Vector2(706, 690), Vector2(14, 900), Vector2(706, 900)]


func _platform_lamps() -> Array:
	return [Vector2(160, 190), Vector2(360, 190), Vector2(560, 190)]


func _lamp_post(p: Vector2) -> void:
	draw_circle(p + Vector2(3, 4), 6, Color(0, 0, 0, 0.25))
	draw_circle(p, 5, Color("2e3a34"))
	draw_circle(p, 3.2, T.LAMP)


func _draw_banner() -> void:
	var y := BANNER_Y
	var e := GS.era()
	if e == 3:
		# 2010 年前后：LED 横幅屏
		for px in [26.0, 694.0]:
			draw_rect(Rect2(px - 3, y - 6, 6, 40), Color("4b525a"))
		_box(Rect2(26, y - 2, 668, 32), Color("0f1318"), 3, Color("6d7480"), 2)
		for xx in range(30, 690, 3):
			draw_line(Vector2(xx, y + 1), Vector2(xx, y + 27), Color(1, 1, 1, 0.03), 1.0)
		_text(Vector2(360, y + 21), "温馨春运 · 网上购票 · 平安回家 —— 县城站祝您新春快乐", 17, Color("ff4a3a"), bold, 660)
		return
	for px in [26.0, 694.0]:
		draw_rect(Rect2(px - 3, y - 6, 6, 40), Color("8c1a1f") if e == 1 else Color("aab2ba"))
		draw_circle(Vector2(px, y - 7), 4, T.GOLD)
	var cloth := PackedVector2Array([Vector2(30, y), Vector2(690, y), Vector2(690, y + 26), Vector2(360, y + 29), Vector2(30, y + 26)])
	draw_colored_polygon(cloth, T.RED)
	draw_rect(Rect2(30, y, 660, 3), T.RED_DARK)
	draw_line(Vector2(30, y + 26), Vector2(360, y + 29), T.RED_DARK, 2.0)
	draw_line(Vector2(360, y + 29), Vector2(690, y + 26), T.RED_DARK, 2.0)
	var msg := "欢度春节 · 平安回家 · 县城站全体职工祝您一路顺风" if e == 1 else "春运春运 情暖旅途 · 严厉打击倒票 · 县城站祝您新春愉快"
	_text(Vector2(360, y + 21), msg, 17, T.GOLD, bold, 660)


## 护栏通道的地面引导箭头（指向窗口/闸机方向）
func _draw_lane_arrows() -> void:
	var col := Color(T.GOLD, 0.55)
	for key in sim.lanes:
		var L: PackedVector2Array = sim.lanes[key]
		var k := 6
		while k < L.size():
			var a := L[k]
			var b := L[k - 2]
			var d := (b - a).normalized()
			if d != Vector2.ZERO:
				var n := d.orthogonal()
				var tip := a + d * 3.5
				draw_colored_polygon(PackedVector2Array([tip, a - d * 2.5 + n * 3.0, a - d * 0.5, a - d * 2.5 - n * 3.0]), col)
			k += 8


func _draw_railing(a: Vector2, b: Vector2, alpha: float) -> void:
	var dir := (b - a).normalized()
	draw_line(a + Vector2(1, 2), b + Vector2(1, 2), Color(0, 0, 0, 0.25 * alpha), 4.0)
	draw_line(a, b, Color(T.GOLD, alpha), 3.0)
	var n := int(a.distance_to(b) / 12.0)
	for k in n + 1:
		var p := a.lerp(b, float(k) / maxf(1.0, n))
		draw_circle(p, 2.6, Color("3b3b3b", alpha))
		if k < n:
			var q := p + dir * 6.0
			draw_line(q - dir * 2.0, q + dir * 2.0, Color(0.1, 0.1, 0.1, 0.8 * alpha), 3.0)


# ================= 动态层（人群下面） =================
func _draw_dynamic() -> void:
	_draw_sky()
	_draw_train()
	for g in sim.gate_q.size():
		_turnstile(sim.gate_pos(g), g)


## 排队人数、候车室容量：画在人群上面，保证看得清
func _draw_counters() -> void:
	var nw := sim.window_q.size()
	var fs := _fs(13)
	for w in nw:
		var n: int = sim.window_q[w].size()
		if n > 0:
			var txt := ("排队 %d" % n) if nw <= 4 else str(n)
			_chip(sim.window_pos(w) + Vector2(0, -30 - fs * 0.6), txt, Color(0.1, 0.07, 0.05, 0.85), T.CREAM, fs)
	for g in sim.gate_q.size():
		var n2: int = sim.gate_q[g].size()
		if n2 > 0:
			_chip(sim.gate_pos(g) + Vector2(0, 30 + fs * 0.5), "%d" % n2, Color(T.ENAMEL_BLUE, 0.92), T.ENAMEL_WHITE, fs)
	var cap := GS.hall_capacity()
	var cur := sim.hall_occ()
	var full := float(cur) / maxf(1.0, cap)
	var col := T.ENAMEL_BLUE if full < 0.9 else T.RED
	var txt := "候车室 %d / %d" % [cur, cap]
	if GS.level("hall2") > 0:
		txt = "候车 %d / %d（二楼 %d）" % [cur, cap, sim.up_list.size()]
	_plate(Vector2(360, 548 - fs * 0.3), txt, _fs(14), Color(T.ENAMEL_WHITE, 0.95), col, col)
	if sim.has_green() and not sim.green_q.is_empty():
		_chip(sim.green_pos() + Vector2(0, 30 + fs * 0.5), "%d" % sim.green_q.size(), Color("2f8a55"), Color.WHITE, fs)


func _draw_sky() -> void:
	var h := _hour()
	var top_keys := [[6.0, Color("6c7fb0")], [8.5, Color("8fb0cf")], [15.0, Color("8aa9c9")], [17.0, Color("4a4f8a")],
		[18.5, Color("2a2d5e")], [20.0, Color("10163a")], [24.0, Color("0b1030")]]
	var hor_keys := [[6.0, Color("f6c59a")], [8.5, Color("f3dfb8")], [15.0, Color("f1d9a8")], [17.0, Color("f39a5a")],
		[18.5, Color("e0704a")], [20.0, Color("33385f")], [24.0, Color("262a50")]]
	var ct := _key_color(top_keys, h)
	var ch := _key_color(hor_keys, h)
	var y0 := SKY_TOP
	var y1 := 0.0
	var bands := 18
	for i in bands:
		var k := float(i) / (bands - 1)
		draw_rect(Rect2(SIDE_L, lerpf(y0, y1, k), SIDE_R - SIDE_L, (y1 - y0) / bands + 1), ct.lerp(ch, pow(k, 1.6)))
	var night := night_factor(h)
	# 星星 + 月亮 / 太阳
	if night > 0.3:
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		for k in 60:
			var sp := Vector2(rng.randf_range(SIDE_L, SIDE_R), rng.randf_range(SKY_TOP, -40))
			var tw := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 400.0 + k)
			draw_circle(sp, 1.0, Color(1, 1, 0.9, (night - 0.3) * tw))
		draw_circle(Vector2(600, -66), 9, Color(1, 0.96, 0.8, night))
		draw_circle(Vector2(604, -69), 8, ct)
	else:
		var sun_y := lerpf(-80.0, -12.0, clampf((h - 13.0) / 5.0, 0.0, 1.0))
		draw_circle(Vector2(120, sun_y), 14, Color(1, 0.85, 0.55, 0.35))
		draw_circle(Vector2(120, sun_y), 10, Color(1, 0.9, 0.7))
	# 远山
	var hill := PackedVector2Array([Vector2(SIDE_L, 0)])
	for i in 25:
		var x := SIDE_L + (SIDE_R - SIDE_L) * i / 24.0
		hill.append(Vector2(x, -26 - 16 * sin(i * 1.3) - 8 * sin(i * 0.47)))
	hill.append(Vector2(SIDE_R, 0))
	draw_colored_polygon(hill, ct.lerp(Color("2b3b3a"), 0.65))
	# 县城剪影 + 亮灯的窗户
	var bc := ct.lerp(Color("1c2226"), 0.8)
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 11
	var x2 := SIDE_L
	var era_h: float = [0.0, 30.0, 46.0, 62.0][GS.era()]   # 县城越盖越高
	while x2 < SIDE_R:
		var bw := rng2.randf_range(26, 56)
		var bh := rng2.randf_range(10, era_h)
		if x2 > 440 and x2 < 700:
			bh = minf(bh, 12)
		draw_rect(Rect2(x2, -bh, bw - 2, bh), bc)
		for wy in range(int(-bh + 4), -3, 6):
			for wx in range(int(x2 + 4), int(x2 + bw - 6), 7):
				if rng2.randf() < 0.35 * night:
					draw_rect(Rect2(wx, wy, 3, 3), Color(1, 0.82, 0.45, 0.9))
		x2 += bw
	# 电线杆
	for px in range(int(SIDE_L) + 40, int(SIDE_R), 180):
		draw_line(Vector2(px, 0), Vector2(px, -46), Color("2a2622"), 2.0)
		draw_line(Vector2(px - 8, -42), Vector2(px + 8, -42), Color("2a2622"), 2.0)
	draw_line(Vector2(SIDE_L, -40), Vector2(SIDE_R, -40), Color(0.1, 0.1, 0.1, 0.5), 1.0)
	# 站名牌：时代一白底蓝字搪瓷；时代二屋顶红字灯箱；时代三深灰 LED 条 + 时钟
	match GS.era():
		1:
			_box(Rect2(455, -62, 170, 44), Color("143e29"), 3)
			_box(Rect2(459, -58, 162, 36), T.ENAMEL_WHITE, 3, T.ENAMEL_BLUE, 3)
			_text(Vector2(540, -36), "县 城 站", 19, T.ENAMEL_BLUE, bold)
			_text(Vector2(540, -25), "XIANCHENG", 8, T.ENAMEL_BLUE, font)
		2:
			_box(Rect2(445, -64, 190, 46), Color("e9e6df"), 4, Color("9b9b9b"), 2)
			_text(Vector2(540, -35), "县城火车站", 22, T.RED, bold, 190)
			_text(Vector2(540, -23), "XIANCHENG RAILWAY STATION", 7, T.RED_DARK, font, 190)
		_:
			_box(Rect2(440, -64, 200, 46), Color("23272d"), 5, Color("6d7480"), 2)
			_text(Vector2(512, -34), "县 城 站", 20, Color("f4f6f8"), bold, 130)
			draw_rect(Rect2(578, -58, 1.5, 34), Color("6d7480"))
			_text(Vector2(609, -40), "%02d:%02d" % [int(_hour()), int(fmod(_hour(), 1.0) * 60.0)], 13, Color("ffb52e"), bold, 60)
			_text(Vector2(609, -26), "XIANCHENG", 7, Color("9fc6ff"), font, 60)
	draw_rect(Rect2(470, -18, 4, 18), Color("2a2622"))
	draw_rect(Rect2(606, -18, 4, 18), Color("2a2622"))
	# 信号灯
	draw_rect(Rect2(40, -40, 4, 40), Color("2a2622"))
	_box(Rect2(34, -54, 16, 22), Color("1b1b1b"), 3)
	draw_circle(Vector2(42, -48), 3.5, Color("ff4a3a") if not sim.train_present else Color("3a1a1a"))
	draw_circle(Vector2(42, -38), 3.5, Color("4aff8a") if sim.train_present else Color("1a3a2a"))


func _draw_train() -> void:
	var ox := 0.0
	var cars := sim.train_cars
	if showcase_t >= 0.0:
		# 时代过场：新涂装的列车进站展示
		var k := clampf(showcase_t / 2.2, 0.0, 1.0)
		ox = lerpf(-900.0, 0.0, 1.0 - pow(1.0 - k, 3.0))
		cars = GS.car_count()
	elif sim.train_present:
		ox = sim.train_offset_x()
	elif _depart_t >= 0.0:
		ox = pow(_depart_t / 3.0, 2.0) * 1500.0
		cars = _depart_cars
	else:
		if not sim.snow_active:   # 暴雪时由叠加层显示倒计时
			_chip(Vector2(360, 66), "下一趟车 %.0f 秒后进站" % sim.next_train_in(), Color(0.1, 0.07, 0.05, 0.7), T.CREAM, _fs(15))
		return
	if cars <= 0:
		return
	var cw := StationSim.TRAIN_RECT.size.x / float(cars)
	var night := night_factor(_hour())
	var filled := 0.0
	if sim.train_present and cars > 0 and showcase_t < 0.0:
		filled = 1.0 - float(sim.train_cap_left) / float(cars * GS.seats_per_car())
	for c in cars:
		var r := Rect2(StationSim.TRAIN_RECT.position + Vector2(ox + c * cw + 2, 0), Vector2(cw - 4, StationSim.TRAIN_RECT.size.y))
		_car(r, c, night, filled)
	# 车头（在右边，朝前开）
	var lx := StationSim.TRAIN_RECT.end.x + ox + 2
	_loco(Rect2(lx, 38, 96, 58))
	# 车门
	if sim.train_present and sim.train_anim >= 1.0 and showcase_t < 0.0:
		for d in sim.door_q.size():
			var dp := sim.door_pos(d)
			if not sim.door_q[d].is_empty():
				var a := 0.6 + 0.4 * sin(Time.get_ticks_msec() / 150.0)
				draw_circle(Vector2(dp.x, 40), 3.0, Color(1, 0.85, 0.3, a))


func end_showcase() -> void:
	if showcase_t >= 0.0:
		showcase_t = -1.0
		_depart_t = 0.0
		_depart_cars = GS.car_count()


## 列车涂装：时代一绿皮车；时代二 25G 空调红皮车（酱红 + 黄色腰线）；时代三白车身蓝腰带（新涂装）
func _livery() -> Dictionary:
	match GS.era():
		2:
			return {"body": Color("8c2b25"), "roof": Color("5a5f63"), "band": Color("f1d08a"), "low": Color("5e1a17"),
				"door": Color("6e201c"), "glass": Color("7f9ea6"), "plate": "空调硬座", "win": 20.0}
		3:
			return {"body": Color("eef1f4"), "roof": Color("9aa3ad"), "band": Color("1f4f9a"), "low": Color("c8cdd3"),
				"door": Color("d5dade"), "glass": Color("6f93a8"), "plate": "", "win": 22.0}
	return {"body": T.GREEN, "roof": Color("4a5650"), "band": T.CREAM, "low": T.GREEN_DARK,
		"door": T.GREEN_DARK, "glass": Color("8fb2b8"), "plate": "硬座", "win": 15.0}


func _car(r: Rect2, idx: int, night: float, filled: float) -> void:
	var x := r.position.x
	var w := r.size.x
	var L := _livery()
	var e := GS.era()
	# 车顶
	_box(Rect2(x, r.position.y, w, 10), L["roof"], 5)
	draw_rect(Rect2(x + 4, r.position.y + 2, w - 8, 1.5), Color(1, 1, 1, 0.2))
	if e >= 2:
		# 空调机组
		_box(Rect2(x + w * 0.5 - 12, r.position.y - 2, 24, 6), (L["roof"] as Color).lightened(0.2), 2)
	# 车身
	draw_rect(Rect2(x, r.position.y + 7, w, 46), L["body"])
	if e == 3:
		draw_rect(Rect2(x, r.position.y + 13, w, 20), L["band"])
		draw_rect(Rect2(x, r.position.y + 36, w, 2), Color("c62f2f"))
	else:
		draw_rect(Rect2(x, r.position.y + 9, w, 1.5), L["band"])
		draw_rect(Rect2(x, r.position.y + 35, w, 4 if e == 1 else 3), L["band"])
	draw_rect(Rect2(x, r.position.y + 50, w, 4), L["low"])
	# 车窗
	var step_w: float = L["win"]
	var nwin := maxi(3, int((w - 16) / step_w))
	var step := (w - 12) / nwin
	var glass := (L["glass"] as Color).lerp(Color("ffd98a"), night)
	var doors := [x - 2 + (w + 4) * 0.25, x - 2 + (w + 4) * 0.75]
	for k in nwin:
		var wx := x + 6 + k * step
		# 车门位置不画窗
		if absf(wx + step * 0.5 - 2 - doors[0]) < step * 0.5 + 6 or absf(wx + step * 0.5 - 2 - doors[1]) < step * 0.5 + 6:
			continue
		var frame_c := Color("1d2a24") if e == 1 else (Color("3a1210") if e == 2 else Color("163a74"))
		draw_rect(Rect2(wx, r.position.y + 16, step - 4, 14), frame_c)
		draw_rect(Rect2(wx + 1, r.position.y + 17, step - 6, 12), glass)
		draw_rect(Rect2(wx + 1, r.position.y + 17, step - 6, 3), Color(1, 1, 1, 0.25))
		if e >= 2:
			draw_line(Vector2(wx + step * 0.5 - 2, r.position.y + 17), Vector2(wx + step * 0.5 - 2, r.position.y + 29), Color(0, 0, 0, 0.25), 1.0)
		if fmod(k * 0.37 + idx * 0.21, 1.0) < filled:
			draw_circle(Vector2(wx + step * 0.5 - 2, r.position.y + 26), 2.6, Color("2a1f18"))
	# 车门（与 sim.door_pos 对齐：每节两个门，位于 1/4、3/4）
	for dx in doors:
		draw_rect(Rect2(dx - 6, r.position.y + 14, 12, 38), L["door"])
		draw_rect(Rect2(dx - 4, r.position.y + 17, 8, 9), glass.darkened(0.2))
		draw_rect(Rect2(dx - 6, r.position.y + 14, 12, 38), (L["door"] as Color).darkened(0.5), false, 1.0)
	# 车厢牌
	_box(Rect2(x + w * 0.5 - 18, r.position.y + 41, 36, 9), T.ENAMEL_WHITE if e < 3 else Color("1f2430"), 2)
	var plate := "%s %02d" % [L["plate"], idx + 1] if L["plate"] != "" else "%02d 车" % (idx + 1)
	_text(Vector2(x + w * 0.5, r.position.y + 48.5), plate, 7 if e < 2 else 6, T.INK if e < 3 else Color("ffb52e"), bold, 44)
	# 转向架
	for bx in [x + 16.0, x + w - 16.0]:
		draw_rect(Rect2(bx - 12, r.position.y + 53, 24, 4), Color("222222"))
		draw_circle(Vector2(bx - 6, r.position.y + 58), 3.6, Color("1a1a1a"))
		draw_circle(Vector2(bx + 6, r.position.y + 58), 3.6, Color("1a1a1a"))
		draw_circle(Vector2(bx - 6, r.position.y + 58), 1.2, Color("777777"))
		draw_circle(Vector2(bx + 6, r.position.y + 58), 1.2, Color("777777"))
	# 车厢连接处
	draw_rect(Rect2(r.end.x, r.position.y + 14, 4, 34), Color("1a1a1a"))


func _loco(r: Rect2) -> void:
	var x := r.position.x
	var e := GS.era()
	var s := StyleBoxFlat.new()
	s.bg_color = Color("2a6b47") if e == 1 else (Color("d4562a") if e == 2 else Color("c62f2f"))
	s.corner_radius_top_right = 18 if e < 3 else 10
	s.corner_radius_top_left = 4
	s.anti_aliasing = true
	draw_style_box(s, Rect2(x, r.position.y + 2, r.size.x, 50))
	if e == 1:
		draw_rect(Rect2(x, r.position.y + 34, r.size.x, 5), T.CREAM)
		draw_rect(Rect2(x, r.position.y + 39, r.size.x, 3), T.RED)
	elif e == 2:
		draw_rect(Rect2(x, r.position.y + 26, r.size.x, 6), Color("f2efe6"))
		draw_rect(Rect2(x, r.position.y + 36, r.size.x, 3), Color("2f63b5"))
	else:
		draw_rect(Rect2(x, r.position.y + 2, r.size.x - 10, 16), Color("eef1f4"))
		draw_rect(Rect2(x, r.position.y + 38, r.size.x, 3), Color("eef1f4"))
		# 受电弓
		draw_line(Vector2(x + 30, r.position.y + 2), Vector2(x + 44, r.position.y - 12), Color("3a3f45"), 2.0)
		draw_line(Vector2(x + 44, r.position.y - 12), Vector2(x + 58, r.position.y + 2), Color("3a3f45"), 2.0)
		draw_line(Vector2(x + 36, r.position.y - 12), Vector2(x + 52, r.position.y - 12), Color("3a3f45"), 2.5)
		draw_line(Vector2(-800, r.position.y - 13), Vector2(x + 200, r.position.y - 13), Color(0.15, 0.15, 0.15, 0.5), 1.0)
	draw_rect(Rect2(x + r.size.x - 30, r.position.y + 10, 22, 14), Color("ffe6a0").lerp(Color("9fc1c6"), 0.5))
	for k in 4:
		draw_rect(Rect2(x + 8 + k * 12, r.position.y + 12 + (6 if e == 3 else 0), 8, 10 if e == 3 else 16), Color("1e4f34") if e == 1 else Color("2a2f36"))
	draw_circle(Vector2(x + r.size.x - 4, r.position.y + 44), 3.0, Color("fff2b0"))
	var name := "东风" if e == 1 else ("东风11" if e == 2 else "电力机车")
	_text(Vector2(x + 40, r.position.y + 49), name, 8, T.GOLD if e < 3 else Color.WHITE, bold, 50)
	for bx in [x + 22.0, x + r.size.x - 24.0]:
		draw_rect(Rect2(bx - 14, r.position.y + 51, 28, 4), Color("222222"))
		for wx in [-8.0, 0.0, 8.0]:
			draw_circle(Vector2(bx + wx, r.position.y + 57), 3.4, Color("1a1a1a"))


func _turnstile(gp: Vector2, g: int) -> void:
	var held := g == sim.held_gate
	var rot: float = _gate_rot[g] if g < _gate_rot.size() else 0.0
	var hub := Vector2(gp.x, 234)
	for k in 3:
		var a := rot + TAU * k / 3.0
		var tip := hub + Vector2(cos(a) * 14.0, sin(a) * 5.0)
		draw_line(hub, tip, Color("d7d2c4"), 2.5)
	draw_circle(hub, 3.2, T.GOLD)
	var lamp := Color("4aff8a") if held or sim.gate_q[g].is_empty() == false else Color("ffb52e")
	for sx in [-1.0, 1.0]:
		draw_rect(Rect2(gp.x + sx * 21.0 - 2, 225, 4, 2), lamp)
	if held:
		draw_rect(Rect2(gp.x - 32, 201, 64, 50), Color(T.GOLD, 0.25))
		draw_rect(Rect2(gp.x - 32, 201, 64, 50), T.GOLD, false, 2.0)


# ================= 叠加层（人群上面） =================
func _draw_overlay() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	if sim.train_present and sim.train_anim >= 1.0:
		var head := "临客 · " if sim.train_called else ""
		if GS.era() >= 3:
			head += StationSim.DIR_NAMES[sim.train_dir] + " · "
		var chip_bg := Color(T.RED_DARK, 0.92)
		if GS.era() >= 3:
			chip_bg = Color(StationSim.DIR_COLORS[sim.train_dir].darkened(0.45), 0.94)
		_chip(Vector2(360, 24), head + "点车门塞人上车 · 余座 %d" % sim.train_cap_left, chip_bg, T.GOLD if GS.era() < 3 else Color.WHITE, _fs(15))
	_draw_counters()
	_draw_era_controls(t)
	for sc in sim.scalpers:
		_draw_scalper(sc["pos"], t, float(sc["timer"]))
	if sim.child_active:
		_draw_child(sim.child_pos, t)
	if sim.luggage_active:
		_draw_luggage(sim.luggage_pos, t)
	if _snow_a > 0.01:
		_draw_snow(t)
	_draw_fx()
	if drag_from != Vector2.INF and drag_to != Vector2.INF:
		var b := drag_from + (drag_to - drag_from).limit_length(Balance.RAILING_MAX_LEN)
		_draw_railing(drag_from, b, 0.6)


## 时代二 / 三的点击目标：加开临客按钮、方向切换、抢票高峰“系统繁忙”、退改签专窗；还有哭闹的小宝宝
func _draw_era_controls(t: float) -> void:
	var ls := sim.label_scale
	if sim.show_call_btn():
		var can := sim.can_call_train()
		var r := sim.call_btn_rect()
		var bg := Color("c9952b") if can else Color(0.25, 0.22, 0.2, 0.85)
		if can:
			bg = bg.lerp(Color("f7c948"), 0.5 + 0.5 * sin(t * 4.0))
		_box(r, bg, 10, Color(1, 1, 1, 0.85) if can else Color(0.6, 0.6, 0.6, 0.6), 2, 2)
		var label := "加开临客 ×%d" % sim.calls_left
		if sim.calls_left <= 0:
			label = "今天临客用完"
		draw_string(bold, Vector2(r.position.x, r.get_center().y + 6 * ls), label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, int(16 * ls), T.RED_DEEP if can else Color(1, 1, 1, 0.7))
	if sim.show_dir_btn():
		var r2 := sim.dir_btn_rect()
		var smart := GS.level("smartscreen") > 0
		var dc: Color = StationSim.DIR_COLORS[sim.next_dir]
		_box(r2, Color(0.08, 0.1, 0.13, 0.9), 10, dc, 3, 2)
		var cnt := [0, 0]
		for id in sim.platform_list:
			cnt[sim.dir_of(id)] += 1
		for id in sim.prio_list:
			cnt[sim.dir_of(id)] += 1
		var lab := ("智能 · 下一趟 %s" if smart else "下一趟 %s ⇄") % StationSim.DIR_NAMES[sim.next_dir]
		draw_string(bold, Vector2(r2.position.x, r2.get_center().y + 1 * ls), lab, HORIZONTAL_ALIGNMENT_CENTER, r2.size.x, int(15 * ls), dc)
		draw_string(bold, Vector2(r2.position.x, r2.get_center().y + 15 * ls), "站台 北%d · 南%d" % [cnt[0], cnt[1]], HORIZONTAL_ALIGNMENT_CENTER, r2.size.x, int(11 * ls), Color(1, 1, 1, 0.75))
	if sim.rush_active:
		var p := StationSim.RUSH_POS
		var pulse := 0.5 + 0.5 * sin(t * 9.0)
		draw_circle(p, (34 + pulse * 6) * ls, Color(0.9, 0.15, 0.1, 0.22))
		_countdown_ring(p, 30.0 * ls, sim.rush_timer / maxf(1.0, GS.rush_duration()), Color(1, 0.35, 0.25))
		# 服务器机柜
		_box(Rect2(p.x - 12 * ls, p.y - 16 * ls, 24 * ls, 32 * ls), Color("23272d"), 3, Color("6d7480"), 2)
		for k in 4:
			draw_rect(Rect2(p.x - 9 * ls, p.y + (-12 + k * 7) * ls, 18 * ls, 4 * ls), Color("3a4149"))
			draw_circle(Vector2(p.x + 6 * ls, p.y + (-10 + k * 7) * ls), 1.4 * ls, Color("ff4a3a") if fmod(t * 6.0 + k, 2.0) < 1.0 else Color("ffb52e"))
		_bubble(p + Vector2(0, -26 * ls), "系统繁忙！点 %d 下扩容" % sim.rush_taps, Color("b3201c"), Color.WHITE)
	if not sim.refund_ids.is_empty():
		var q := StationSim.REFUND_POS
		var pulse2 := 0.5 + 0.5 * sin(t * 6.0)
		draw_circle(q, (34 + pulse2 * 5) * ls, Color(0.2, 0.45, 0.95, 0.2))
		_box(Rect2(q.x - 22 * ls, q.y - 14 * ls, 44 * ls, 28 * ls), Color("f4f6f8"), 4, Color("2f63b5"), 2, 2)
		draw_string(bold, Vector2(q.x - 22 * ls, q.y + 5 * ls), "退", HORIZONTAL_ALIGNMENT_CENTER, 22 * ls, int(15 * ls), T.RED)
		draw_string(bold, Vector2(q.x, q.y + 5 * ls), "改", HORIZONTAL_ALIGNMENT_CENTER, 22 * ls, int(15 * ls), Color("2f63b5"))
		_bubble(q + Vector2(0, -22 * ls), "退改签 %d 人 · 点我开专窗" % sim.refund_ids.size(), Color("2f63b5"), Color.WHITE)
	# 没有母婴候车室：排队久了的小宝宝会哭（画几个“哇~”）
	if sim.babies_waiting > 0 and GS.level("mother") <= 0:
		var shown := 0
		var i := (sim.frame / 90) % 37
		while i < StationSim.N and shown < 3:
			if sim.st[i] == StationSim.S_HALL or sim.st[i] == StationSim.S_GATE_Q:
				if sim.kind_of(i) == StationSim.K_BABY:
					var bp: Vector2 = sim.pos[i] + Vector2(0, -12 - 2.0 * sin(t * 8.0 + i))
					draw_string_outline(bold, bp - Vector2(20, 0), "哇~", HORIZONTAL_ALIGNMENT_CENTER, 40, int(12 * ls), 3, Color(1, 1, 1, 0.9))
					draw_string(bold, bp - Vector2(20, 0), "哇~", HORIZONTAL_ALIGNMENT_CENTER, 40, int(12 * ls), Color("d63a5e"))
					shown += 1
			i += 37


func _countdown_ring(c: Vector2, r: float, frac: float, col: Color) -> void:
	draw_arc(c, r, 0, TAU, 32, Color(0, 0, 0, 0.35), 3.0)
	draw_arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * clampf(frac, 0.0, 1.0), 32, col, 3.0)


func _bubble(anchor: Vector2, s: String, bg: Color, fg: Color) -> void:
	var w := bold.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 14.0
	var r := Rect2(anchor.x - w * 0.5, anchor.y - 24, w, 20)
	_box(r, bg, 8, Color(1, 1, 1, 0.9), 2, 2)
	draw_colored_polygon(PackedVector2Array([Vector2(anchor.x - 4, anchor.y - 5), Vector2(anchor.x + 4, anchor.y - 5), Vector2(anchor.x, anchor.y + 1)]), bg)
	draw_string(bold, Vector2(r.position.x, anchor.y - 9), s, HORIZONTAL_ALIGNMENT_CENTER, w, 13, fg)


func _draw_scalper(p: Vector2, t: float, timer: float) -> void:
	var pulse := 0.5 + 0.5 * sin(t * 7.0)
	draw_circle(p + Vector2(0, 2), 16 + pulse * 3, Color(0.9, 0.1, 0.1, 0.18))
	_countdown_ring(p, 15.0, timer / Balance.SCALPER_DURATION, Color(1, 0.3, 0.25))
	# 小人：黑皮夹克 + 墨镜 + 一把车票
	var bob := sin(t * 10.0) * 0.8
	var q := p + Vector2(0, bob)
	draw_rect(Rect2(q.x - 4.5, q.y - 4, 9, 9), Color("161616"))
	draw_rect(Rect2(q.x - 4.5, q.y - 4, 9, 2), Color("3a3a3a"))
	draw_circle(q + Vector2(0, -7), 3.6, Color("e8c39a"))
	draw_rect(Rect2(q.x - 3.6, q.y - 10.8, 7.2, 2.4), Color("161616"))
	draw_rect(Rect2(q.x - 3.4, q.y - 7.8, 6.8, 1.8), Color("101010"))
	for k in 3:
		var a := -0.5 + k * 0.35 + sin(t * 3.0) * 0.1
		var tp := q + Vector2(7, -1)
		draw_set_transform(tp, a, Vector2.ONE)
		draw_rect(Rect2(-1.5, -5, 3.5, 6), Color("f0c070") if k != 1 else Color("e86a5a"))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_bubble(p + Vector2(0, -20), "黄牛！%.0f秒" % maxf(0.0, timer), Color("b3201c"), Color.WHITE)


func _draw_child(p: Vector2, t: float) -> void:
	var strong := 1.0 + 0.25 * GS.level("broadcast")
	var urgency := 1.0 - clampf(sim.child_timer / Balance.CHILD_DURATION, 0.0, 1.0)
	var a := (0.35 + 0.5 * urgency) * (0.6 + 0.4 * sin(t * 5.0))
	draw_circle(p, (13.0 + 4.0 * sin(t * 4.0)) * strong, Color(1, 0.9, 0.2, clampf(a, 0.15, 1.0) * 0.35))
	_countdown_ring(p, 12.0 * strong, sim.child_timer / Balance.CHILD_DURATION, Color(1, 0.85, 0.2, clampf(a + 0.3, 0.4, 1.0)))
	# 星星绕圈
	for k in 4:
		var ang := t * 2.2 + TAU * k / 4.0
		_star(p + Vector2(cos(ang), sin(ang)) * 15.0 * strong, 2.8, Color(1, 0.95, 0.4, 0.9))
	# 小孩：红棉袄 + 黄帽子
	var bob := absf(sin(t * 9.0)) * 1.0
	var q := p - Vector2(0, bob)
	draw_rect(Rect2(q.x - 3, q.y - 2, 6, 6), Color("d63a2e"))
	draw_circle(q + Vector2(0, -4.5), 2.8, Color("f0cfa6"))
	draw_rect(Rect2(q.x - 3, q.y - 8, 6, 2.5), Color("f2c230"))
	if urgency > 0.25 or fmod(t, 2.0) < 1.4:
		_bubble(p + Vector2(0, -16), "妈妈？", Color("f2c230"), T.RED_DEEP)


func _star(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 10:
		var a := -PI * 0.5 + TAU * k / 10.0
		var rr := r if k % 2 == 0 else r * 0.45
		pts.append(c + Vector2(cos(a), sin(a)) * rr)
	draw_colored_polygon(pts, col)


# ================= 灯光（加色） =================
func _draw_glow() -> void:
	var night := night_factor(_hour())
	if night <= 0.02:
		return
	var warm := Color(1.0, 0.72, 0.35)
	for lp in _plaza_lamps():
		_glow(lp, 70.0, warm, 0.35 * night)
	for lp in _platform_lamps():
		_glow(lp, 60.0, warm, 0.22 * night)
	for w in sim.window_q.size():
		_glow(sim.window_pos(w) + Vector2(0, 6), 46.0, warm, 0.3 * night)
	for gx in [120.0, 360.0, 600.0]:
		for gy in [320.0, 480.0]:
			_glow(Vector2(gx, gy), 110.0, Color(1.0, 0.85, 0.6), 0.12 * night)
	if sim.train_present:
		var ox := sim.train_offset_x()
		_glow(Vector2(StationSim.TRAIN_RECT.end.x + ox + 98, 82), 60.0, Color(1, 0.95, 0.7), 0.4 * night)
		var cw := StationSim.TRAIN_RECT.size.x / maxf(1.0, sim.train_cars)
		for c in sim.train_cars:
			_glow(Vector2(StationSim.TRAIN_RECT.position.x + ox + (c + 0.5) * cw, 64), cw * 0.6, warm, 0.16 * night)
	_glow(Vector2(360, BANNER_Y + 12), 200.0, Color(1, 0.3, 0.2), 0.08 * night)


func _glow(c: Vector2, r: float, col: Color, a: float) -> void:
	draw_texture_rect(_glow_tex, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(col, a))


# ================= 新事件：大件行李 / 暴雪 =================
func _draw_luggage(p: Vector2, t: float) -> void:
	var sh := sin(t * 60.0) * 2.5 * (sim.luggage_shake / 0.25)
	var q := p + Vector2(sh, 0)
	var frac := sim.luggage_timer / maxf(1.0, GS.luggage_auto_time())
	draw_circle(q + Vector2(0, 3), 26, Color(0.9, 0.5, 0.1, 0.16 + 0.08 * sin(t * 6.0)))
	_countdown_ring(q, 24.0, frac, Color(1, 0.6, 0.2))
	# 超大蛇皮袋：红白蓝条纹 + 扎口
	draw_rect(Rect2(q.x - 17, q.y - 9, 36, 22), Color(0, 0, 0, 0.25))
	var body := Rect2(q.x - 18, q.y - 12, 36, 22)
	_box(body, Color("f1f1ec"), 6, Color("5a5a5a"), 1)
	for k in 4:
		var y := body.position.y + 3 + k * 5
		draw_rect(Rect2(body.position.x + 2, y, body.size.x - 4, 2), Color("c8322b") if k % 2 == 0 else Color("2d5aa8"))
	draw_rect(Rect2(q.x + 15, q.y - 6, 8, 8), Color("e8e4da"))
	draw_line(Vector2(q.x + 17, q.y - 6), Vector2(q.x + 21, q.y + 2), Color("444444"), 1.5)
	_bubble(q + Vector2(0, -16), "大件行李！点 %d 下" % sim.luggage_hits, Color("d9822b"), Color.WHITE)


func _draw_snow(t: float) -> void:
	var a := _snow_a
	# 铁轨、站台积雪
	draw_rect(Rect2(SIDE_L, 0, SIDE_R - SIDE_L, 104), Color(0.95, 0.97, 1.0, 0.45 * a))
	draw_rect(Rect2(0, 106, 720, 98), Color(0.95, 0.97, 1.0, 0.22 * a))
	draw_rect(Rect2(0, 632, 720, 330), Color(0.95, 0.97, 1.0, 0.12 * a))
	# 雪花（按时间确定位置，不用存状态）
	for k in 220:
		var sx := fmod(k * 137.5, 900.0) - 90.0
		var speed := 38.0 + fmod(k * 13.7, 30.0)
		var sy := fmod(k * 71.3 + t * speed, 1080.0) - 70.0
		var drift := sin(t * 1.3 + k) * 10.0
		var r := 1.2 + fmod(k * 0.37, 1.6)
		draw_circle(Vector2(sx + drift, sy), r, Color(1, 1, 1, 0.75 * a))
	if sim.snow_active:
		var msg := "暴雪晚点 · 列车停运 %d 秒" % int(ceilf(sim.snow_timer))
		if sim.train_present:
			msg = "暴雪！这趟车开走后停运 %d 秒" % int(ceilf(sim.snow_timer))
		_chip(Vector2(360, 66 if not sim.train_present else 150), msg, Color(0.12, 0.2, 0.35, 0.92 * a), Color(1, 1, 1, a), _fs(16))


# ================= 点击反馈 =================
func add_popup(at: Vector2, text: String, col: Color, sz := 16.0) -> void:
	popups.append([at, text, col, 0.0, sz])
	if popups.size() > 24:
		popups.pop_front()


func add_burst(at: Vector2, n: int, cols: Array, speed := 70.0, size := 3.0, full_circle := false) -> void:
	for k in n:
		var ang := randf_range(-PI, PI) if full_circle else randf_range(-PI * 0.95, -PI * 0.05)
		var v := Vector2(cos(ang), sin(ang)) * randf_range(speed * 0.4, speed)
		parts.append([at, v, 0.0, randf_range(0.55, 1.0), cols[randi() % cols.size()], size * randf_range(0.7, 1.3), randf_range(-10, 10)])
	while parts.size() > 360:
		parts.pop_front()


## 冲击波圆环（点中时从目标中心扩散）
func add_ring(at: Vector2, radius := 40.0, col := Color(1, 0.9, 0.6), life := 0.35, width := 4.0) -> void:
	rings.append([at, 0.0, life, radius, col, width])
	if rings.size() > 16:
		rings.pop_front()


## kind: "booth" / "gate" / "door"；idx 是窗口 / 闸机 / 车门序号
func add_bounce(kind: String, idx: int) -> void:
	for b in bounces:
		if b[0] == kind and b[1] == idx:
			b[2] = 0.0
			return
	bounces.append([kind, idx, 0.0])


const BOUNCE_LIFE := 0.42


## 弹簧曲线：一下子放大到 1+amp，然后衰减振荡回 1（压扁-拉伸）
static func _spring(age: float, amp := 0.32) -> Vector2:
	var e := exp(-age * 10.0) * cos(age * 30.0)
	var sx := maxf(0.96, 1.0 + amp * e)
	var sy := maxf(0.96, 1.0 - amp * 0.55 * e)
	if age < 0.05:   # 前 50ms 先压扁再弹
		var k := age / 0.05
		sx = lerpf(1.0 + amp * 0.6, sx, k)
		sy = lerpf(1.0 - amp * 0.5, sy, k)
	return Vector2(sx, sy)


func _pivot_xf(pivot: Vector2, sc: Vector2) -> void:
	draw_set_transform_matrix(Transform2D(0.0, sc, 0.0, pivot) * Transform2D(0.0, -pivot))


func _draw_bounces() -> void:
	for b in bounces:
		var age: float = b[2]
		var sc := _spring(age)
		var idx: int = b[1]
		var flash := clampf(1.0 - age / 0.18, 0.0, 1.0)
		match b[0]:
			"booth":
				if idx >= sim.window_q.size():
					continue
				var wp := sim.window_pos(idx)
				var pv := Vector2(wp.x, 604)
				_pivot_xf(pv, sc)
				_window_art(wp, idx)
				if flash > 0.0:
					draw_rect(Rect2(wp.x - 33, 572, 66, 53), Color(1, 0.95, 0.75, 0.45 * flash))
			"gate":
				if idx >= sim.gate_q.size():
					continue
				var gp := sim.gate_pos(idx)
				var pv2 := Vector2(gp.x, 209)
				_pivot_xf(pv2, sc * 1.08)
				_gate_plate(pv2, idx)
				if flash > 0.0:
					draw_rect(Rect2(gp.x - 34, 199, 68, 22), Color(0.75, 0.95, 1.0, 0.5 * flash))
			"door":
				if idx >= sim.door_q.size() or not sim.train_present:
					continue
				var dp := sim.door_pos(idx)
				var y0 := StationSim.TRAIN_RECT.position.y + 14
				var pv3 := Vector2(dp.x, y0 + 38)
				_pivot_xf(pv3, Vector2(sc.x * 1.15, sc.y))
				draw_rect(Rect2(dp.x - 6, y0, 12, 38), _livery()["door"])
				draw_rect(Rect2(dp.x - 4, y0 + 3, 8, 9), Color("ffe6a0"))
				draw_rect(Rect2(dp.x - 6, y0, 12, 38), T.GOLD, false, 1.5)
				if flash > 0.0:
					draw_rect(Rect2(dp.x - 8, y0 - 2, 16, 42), Color(1, 1, 0.8, 0.55 * flash))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_rings() -> void:
	for r in rings:
		var k: float = r[1] / r[2]
		var rad: float = float(r[3]) * sim.label_scale * (0.25 + 0.75 * (1.0 - pow(1.0 - k, 3.0)))
		var c: Color = r[4]
		draw_arc(r[0], rad, 0.0, TAU, 40, Color(c, (1.0 - k) * 0.9), float(r[5]) * (1.0 - k * 0.6), true)


func _tick_fx(dt: float) -> void:
	for pp in popups:
		pp[3] += dt
	popups = popups.filter(func(pp): return pp[3] < 1.0)
	for q in parts:
		q[2] += dt
		q[1] += Vector2(0, 160.0) * dt
		q[0] += q[1] * dt
	parts = parts.filter(func(q): return q[2] < q[3])
	for b in bounces:
		b[2] += dt
	bounces = bounces.filter(func(b): return b[2] < BOUNCE_LIFE)
	for r in rings:
		r[1] += dt
	rings = rings.filter(func(r): return r[1] < r[2])


func _draw_fx() -> void:
	_draw_bounces()
	_draw_rings()
	for q in parts:
		var a: float = 1.0 - q[2] / q[3]
		var c: Color = q[4]
		var sz: float = q[5] * sim.label_scale
		draw_set_transform(q[0], q[6] * q[2], Vector2.ONE)
		draw_rect(Rect2(-sz * 0.5, -sz * 0.35, sz, sz * 0.7), Color(c, a))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for pp in popups:
		var age: float = pp[3]
		var a2 := clampf(1.6 - age * 1.6, 0.0, 1.0)
		var rise := 34.0 * (1.0 - pow(1.0 - minf(age, 1.0), 2.0))
		var sz := int(round(float(pp[4]) * sim.label_scale * (1.0 + 0.25 * maxf(0.0, 0.15 - age) / 0.15)))
		var p: Vector2 = pp[0] - Vector2(0, rise)
		var txt: String = pp[1]
		var w := 200.0
		draw_string_outline(bold, p - Vector2(w * 0.5, 0), txt, HORIZONTAL_ALIGNMENT_CENTER, w, sz, 4, Color(0.12, 0.07, 0.03, 0.85 * a2))
		draw_string(bold, p - Vector2(w * 0.5, 0), txt, HORIZONTAL_ALIGNMENT_CENTER, w, sz, Color(pp[2], a2))
