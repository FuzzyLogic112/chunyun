class_name StationSim
extends Node2D
## 车站模拟：旅客（MultiMesh 渲染的海量小人）、排队、列车、事件。
## 人群底座思路参考 Loethor/boids-godot（MIT）：数据放 Packed 数组 + 空间网格分区 + 一个 MultiMesh 一次画完；
## 这里把“鸟群三规则”换成了“走向排队位 + 近邻分离”，并改成链表式网格以减少 GDScript 开销。

signal toast(text: String)
signal year_ended(stranded: int)
## 给音效 / 点击反馈 / 教程用的事件：kind 见 _fx 调用处，amount 是数量（钱、人数）
signal fx(kind: String, at: Vector2, amount: float)

# ---------- 布局（世界坐标，竖屏 720×960） ----------
const W := 720.0
const H := 960.0
const TRAIN_RECT := Rect2(20, 36, 680, 60)
const DOOR_Y := 100.0
const PLATFORM_RECT := Rect2(20, 110, 680, 92)
const GATE_Y := 226.0
const HALL_RECT := Rect2(20, 252, 680, 318)
const WINDOW_Y := 600.0
const PLAZA_RECT := Rect2(20, 632, 680, 318)

# ---------- 旅客状态 ----------
const S_FREE := 0
const S_WINDOW_Q := 1   # 排队买票
const S_WAIT_OUT := 2   # 有票，候车厅满了，在广场等
const S_HALL := 3       # 候车厅
const S_GATE_Q := 4     # 检票排队
const S_PLATFORM := 5   # 站台等车
const S_DOOR_Q := 6     # 车门排队
const S_UP := 7         # 二层候车楼（时代二，坐扶梯上去后不画出来）

# 旅客种类（look 的高 2 位）：时代二起出现特殊旅客
const K_NORMAL := 0
const K_ELDER := 1      # 老人：走得慢，普通闸机检票慢
const K_BABY := 2       # 抱娃：检票慢，排队久了会哭（扣口碑），可走绿色通道
const K_BIG := 3        # 民工大包：占两个座位、候车厅占两个位置（托运后变普通）
# 旅客标记（flags）
const F_BOOKED := 1     # 时代三：已经电话/网上订好票，只需取票
const F_PRIO := 2       # 走过绿色通道：上车优先
const F_SOUTH := 4      # 时代三：去南下方向（否则北上）
const F_REFUND := 8     # 时代三：要退改签，排在窗口办退票

const STATE_COLORS: Array[Color] = [
	Color(0, 0, 0, 0),
	Color(0.62, 0.70, 0.82),   # 没票：灰蓝
	Color(0.95, 0.62, 0.30),   # 在外面等：橙
	Color(0.45, 0.80, 0.50),   # 候车：绿
	Color(0.35, 0.85, 0.75),   # 检票：青
	Color(0.92, 0.88, 0.55),   # 站台：米黄
	Color(1.0, 0.95, 0.80),    # 上车：亮
	Color(0, 0, 0, 0),         # 二楼（不画）
]
## 时代三：站台 / 上车的人围巾显示方向
const DIR_COLORS: Array[Color] = [Color(0.36, 0.66, 1.0), Color(1.0, 0.45, 0.30)]
const DIR_NAMES: PackedStringArray = ["北上", "南下"]
## 时代二/三的点击目标（世界坐标）
const CALL_BTN := Vector2(104, 160)
const DIR_BTN := Vector2(612, 160)
const RUSH_POS := Vector2(170, 688)
const REFUND_POS := Vector2(550, 688)
const GREEN_X := 46.0
const ESCALATOR := Vector2(668, 300)
const MOTHER_RECT := Rect2(22, 472, 120, 96)

const N := Balance.MAX_AGENTS
const CELL := 8.0
const GRID_W := 92
const GRID_H := 122

var pos := PackedVector2Array()
var tgt := PackedVector2Array()
var spd := PackedFloat32Array()
var st := PackedByteArray()
var free_ids: Array[int] = []
# 2D 变换占 8 个浮点数，另 4 个传给着色器。颜色由着色器根据围巾编号计算。
const STRIDE := 12
var buffer := PackedFloat32Array()
var render_limit := 0
var look := PackedByteArray()   # 外观：低 4 位外套颜色，4–5 位行李种类，6–7 位旅客种类（K_*）
var flags := PackedByteArray()  # F_* 标记
var mm_inst: MultiMeshInstance2D
var grid_head := PackedInt32Array()
var grid_next := PackedInt32Array()

var window_q: Array = []   # Array[Array[int]]
var gate_q: Array = []
var door_q: Array = []
var window_acc: Array[float] = []
var gate_acc: Array[float] = []
var door_acc: Array[float] = []
var hall_list: Array[int] = []
var out_list: Array[int] = []
var platform_list: Array[int] = []
var prio_list: Array[int] = []    # 站台上走过绿色通道的（上车优先）
var up_list: Array[int] = []      # 二楼候车
var green_q: Array[int] = []      # 绿色通道排队
var green_acc := 0.0
var _up_flip := false

var count_by_state: Array[int] = [0, 0, 0, 0, 0, 0, 0, 0]
var babies_waiting := 0     # 在排队/候车的抱娃旅客（没有母婴室会哭）
var big_in_hall := 0        # 候车厅里的民工大包（多占一个位置）
var active_count := 0
var backlog := 0            # 站外排队（还没进画面的人）
var speed_mult := 1.0
var running := true
var frame := 0

# 列车
var train_present := false
var train_index := -1
var train_cap_left := 0
var train_cars := 0
var train_anim := 0.0       # 0..1 进站动画；离站时 >1

# 交互
var held_gate := -1
var label_scale := 1.0      # 车站内文字的放大倍数（由 main 按镜头缩放设置）
var railing_bonus := 0.0

# 事件
## 黄牛（时代二起成伙出现）：每个 {pos, tgt, timer, steal, auto}
var scalpers: Array = []
var scalper_active: bool:
	get: return not scalpers.is_empty()
var scalper_pos: Vector2:
	get: return scalpers[0]["pos"] if not scalpers.is_empty() else Vector2.ZERO
var scalper_timer: float:
	get: return float(scalpers[0]["timer"]) if not scalpers.is_empty() else 0.0
var next_scalper := 40.0
var scalpers_caught := 0
var child_active := false
var child_pos := Vector2.ZERO
var child_tgt := Vector2.ZERO
var child_timer := 0.0
var child_auto := -1.0
var next_child := 70.0
var autosave_timer := 0.0
# 大件行李（堵住一个检票口）
var luggage_active := false
var luggage_pos := Vector2.ZERO
var luggage_gate := -1
var luggage_hits := 0
var luggage_timer := 0.0
var luggage_shake := 0.0
var next_luggage := 60.0
# 暴雪晚点（列车时刻表停走）
var snow_active := false
var snow_timer := 0.0
var snow_times: Array[float] = []
# 教程：拿住列车不让它开走
var hold_train := false
# 时代二：手动加开临客
var calls_left := 0
var called_left := 0.0       # >0：现在站台上是手动加开的临客，还能停多少秒
var clock_debt := 0.0        # 临客停站时时刻表等了多少秒（之后在空档里补回来）
var train_called := false
var _last_day := -1
var _last_charges := 0
# 时代三：抢票高峰 / 退改签 / 方向
var rush_active := false
var rush_timer := 0.0
var rush_taps := 0
var rush_pull := 0.0         # 抢票高峰让人潮提前涌来的人数（从后面几天借过来）
var _rush_day := -1
var refund_ids: Array[int] = []
var refund_auto := -1.0
var next_refund := 90.0
var train_dir := 0           # 本趟车方向（0 北上 / 1 南下）
var next_dir := 0
# 护栏通道：key "w0"/"g1" -> 排队位（沿护栏的蛇形通道）
var lanes := {}
var lane_bonus := {}        # key -> 加成
var via := PackedVector2Array()   # 绕开护栏的临时路点（INF = 没有）
var window_lanes: Array = []      # qi -> PackedVector2Array（没有通道就是空的）
var gate_lanes: Array = []
var rail_a := PackedVector2Array()  # 护栏端点缓存（每帧不用再从存档数组转换）
var rail_b := PackedVector2Array()
var rail_box: Array[Rect2] = []


func _ready() -> void:
	pos.resize(N)
	tgt.resize(N)
	spd.resize(N)
	st.resize(N)
	buffer.resize(N * STRIDE)
	look.resize(N)
	flags.resize(N)
	via.resize(N)
	via.fill(Vector2.INF)
	grid_head.resize(GRID_W * GRID_H)
	grid_next.resize(N)
	for i in N:
		st[i] = S_FREE
		pos[i] = Vector2(-9999, -9999)
		var o := i * STRIDE
		buffer[o] = 1.0 if (i & 1) == 0 else -1.0
		buffer[o + 5] = 1.0
		buffer[o + 3] = pos[i].x
		buffer[o + 7] = pos[i].y
		spd[i] = randf_range(0.8, 1.2)
	for i in range(N - 1, -1, -1):
		free_ids.append(i)
	_init_multimesh()
	_sync_structures()
	recompute_railing_bonus()
	# 年中读档：场内的人没有存下来，让他们重新从广场进站
	GS.year_spawned = GS.year_sent + GS.year_cancelled
	# 已过放票时刻的当天不重复触发抢票高峰。
	if fmod(GS.year_time, Balance.SECONDS_PER_DAY) >= _rush_start_t():
		_rush_day = day_index()
	next_scalper = randf_range(Balance.SCALPER_INTERVAL.x, Balance.SCALPER_INTERVAL.y) * 0.5
	next_child = randf_range(Balance.CHILD_INTERVAL.x, Balance.CHILD_INTERVAL.y) * 0.6
	next_luggage = randf_range(Balance.LUGGAGE_INTERVAL.x, Balance.LUGGAGE_INTERVAL.y) * 0.5
	next_refund = randf_range(Balance.REFUND_INTERVAL.x, Balance.REFUND_INTERVAL.y) * 0.6
	_schedule_snow()
	GS.changed.connect(_sync_structures)


func _fx(kind: String, at := Vector2.ZERO, amount := 0.0) -> void:
	fx.emit(kind, at, amount)


## 每年暴雪的时间点（腊月十八 ~ 廿五之间随机，不压在最后几天的高峰上，免得一场雪决定一整年）；年中读档时只保留还没到的
func _schedule_snow() -> void:
	snow_times.clear()
	for k in Balance.snow_count(GS.year):
		var t := randf_range(3.5, 10.5) * Balance.SECONDS_PER_DAY
		if t > GS.year_time:
			snow_times.append(t)
	snow_times.sort()


func _init_multimesh() -> void:
	# 小人：脚下影子 + 行李 + 外套身体 + 围巾（颜色=状态）+ 头。UV.x 标记部位，着色器按部位上色。
	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var k := 0.85
	var add_poly := func(pts: Array, part: float, y0: float, y1: float) -> void:
		for i in range(1, pts.size() - 1):
			for q in [pts[0], pts[i], pts[i + 1]]:
				var v: Vector2 = q * k
				verts.append(v)
				uvs.append(Vector2(part, clampf((q.y - y0) / (y1 - y0), 0.0, 1.0)))
	var ellipse := func(c: Vector2, rx: float, ry: float, n: int) -> Array:
		var pts: Array = []
		for i in n:
			var a := TAU * i / n
			pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
		return pts
	add_poly.call(ellipse.call(Vector2(0.4, 1.9), 3.4, 1.3, 10), 4.0, 0.0, 3.2)
	add_poly.call([Vector2(2.3, -1.6), Vector2(5.8, -1.6), Vector2(5.8, 2.2), Vector2(2.3, 2.2)], 2.0, -1.6, 2.2)
	add_poly.call([Vector2(-1.6, -4.7), Vector2(1.6, -4.7), Vector2(2.5, -3.5), Vector2(2.8, 1.7), Vector2(-2.8, 1.7), Vector2(-2.5, -3.5)], 0.0, -4.7, 1.7)
	add_poly.call([Vector2(-2.4, -4.8), Vector2(2.4, -4.8), Vector2(2.4, -3.6), Vector2(-2.4, -3.6)], 3.0, -4.8, -3.6)
	add_poly.call(ellipse.call(Vector2(0, -6.4), 2.0, 2.0, 10), 1.0, -8.4, -4.4)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = N
	mm.visible_instance_count = 0
	mm_inst = MultiMeshInstance2D.new()
	mm_inst.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/crowd.gdshader")
	mm_inst.material = mat
	mm_inst.z_index = 5
	add_child(mm_inst)
	mat.set_shader_parameter("era", GS.era())


## 升级后扩充窗口/闸机数组
func _sync_structures() -> void:
	while window_q.size() < GS.window_count():
		window_q.append([])
		window_acc.append(0.0)
	while gate_q.size() < GS.gate_count():
		gate_q.append([])
		gate_acc.append(0.0)
	if mm_inst:
		(mm_inst.material as ShaderMaterial).set_shader_parameter("era", GS.era())
	# 买了临客调度台：当天就多给次数
	var ch := GS.call_charges()
	if ch > _last_charges:
		calls_left += ch - _last_charges
	_last_charges = ch
	_build_lanes()
	_retarget_all_queues()


func recompute_railing_bonus() -> void:
	_build_lanes()
	_retarget_all_queues()
	var tot := 0.0
	for w in window_q.size():
		tot += float(lane_bonus.get("w%d" % w, 0.0))
	railing_bonus = tot / maxf(1.0, float(window_q.size()))


# ---------- 护栏通道 ----------
## 每段护栏归给离它最近的窗口（广场）或闸机（候车厅），沿护栏两侧排出一条蛇形队：
## 队头在窗口/闸机口 → 顺着护栏一侧往外 → 绕过护栏末端 → 另一侧往回 → 下一段护栏……
func _build_lanes() -> void:
	lanes.clear()
	lane_bonus.clear()
	rail_a.clear()
	rail_b.clear()
	rail_box.clear()
	for r in GS.railings:
		var ra := Vector2(float(r[0]), float(r[1]))
		var rb := Vector2(float(r[2]), float(r[3]))
		rail_a.append(ra)
		rail_b.append(rb)
		rail_box.append(Rect2(ra, Vector2.ZERO).expand(rb).grow(6.0))
	window_lanes.resize(window_q.size())
	gate_lanes.resize(gate_q.size())
	for i in window_lanes.size():
		window_lanes[i] = PackedVector2Array()
	for i in gate_lanes.size():
		gate_lanes[i] = PackedVector2Array()
	if window_q.is_empty() or gate_q.is_empty():
		return
	var groups := {}
	for r in GS.railings:
		var a := Vector2(float(r[0]), float(r[1]))
		var b := Vector2(float(r[2]), float(r[3]))
		var mid := (a + b) * 0.5
		var key := ""
		if PLAZA_RECT.grow(8).has_point(mid):
			var best := 0
			for w in window_q.size():
				if absf(window_pos(w).x - mid.x) < absf(window_pos(best).x - mid.x):
					best = w
			key = "w%d" % best
		elif HALL_RECT.grow(8).has_point(mid):
			var bestg := 0
			for g in gate_q.size():
				if absf(gate_pos(g).x - mid.x) < absf(gate_pos(bestg).x - mid.x):
					bestg = g
			key = "g%d" % bestg
		if key == "":
			continue
		if not groups.has(key):
			groups[key] = []
		groups[key].append([a, b])
	for key in groups:
		var is_w: bool = key.begins_with("w")
		var idx := int(key.substr(1))
		var front := window_pos(idx) + Vector2(0, 26) if is_w else gate_pos(idx) + Vector2(0, 24)
		var region := PLAZA_RECT.grow(-3) if is_w else HALL_RECT.grow(-3)
		var rails: Array = groups[key]
		var path := PackedVector2Array([front])
		var cur := front
		var left := rails.duplicate()
		while not left.is_empty():
			# 先接离当前位置最近的那段护栏
			var bi := 0
			var bd := INF
			for i in left.size():
				var d := minf(cur.distance_to(left[i][0]), cur.distance_to(left[i][1]))
				if d < bd:
					bd = d
					bi = i
			var seg: Array = left.pop_at(bi)
			var s0: Vector2 = seg[0]
			var e0: Vector2 = seg[1]
			if cur.distance_to(e0) < cur.distance_to(s0):
				var tmp := s0
				s0 = e0
				e0 = tmp
			var dir := (e0 - s0).normalized()
			var n := dir.orthogonal()
			if (cur - s0).dot(n) < 0.0:
				n = -n
			var off := 7.0
			path.append(s0 - dir * 6.0 + n * off)
			path.append(e0 + n * off)
			path.append(e0 + dir * 8.0)
			path.append(e0 - n * off)
			path.append(s0 - n * off)
			cur = s0 - n * off
		var slots := PackedVector2Array()
		var step := 7.5
		var carry := 0.0
		for i in range(path.size() - 1):
			var p0 := path[i]
			var p1 := path[i + 1]
			var L := p0.distance_to(p1)
			var t := carry
			while t <= L:
				var q := p0.lerp(p1, t / maxf(L, 0.001))
				if region.has_point(q):
					slots.append(q)
				t += step
			carry = t - L
		lanes[key] = slots
		if is_w:
			window_lanes[idx] = slots
		else:
			gate_lanes[idx] = slots
		lane_bonus[key] = minf(Balance.LANE_BONUS * rails.size(), Balance.LANE_BONUS_MAX)


# ---------- 位置 ----------
func window_pos(i: int) -> Vector2:
	var n := window_q.size()
	return Vector2(PLAZA_RECT.position.x + PLAZA_RECT.size.x * (i + 0.5) / n, WINDOW_Y)

func gate_pos(i: int) -> Vector2:
	var n := gate_q.size()
	var x0 := HALL_RECT.position.x + (54.0 if has_green() else 0.0)
	return Vector2(x0 + (HALL_RECT.end.x - x0) * (i + 0.5) / n, GATE_Y)

func green_pos() -> Vector2:
	return Vector2(GREEN_X, GATE_Y)

func has_green() -> bool:
	return GS.level("green") > 0

## 第 w 个窗口是不是自助取票机（时代三：从右往左换）
func is_machine(w: int) -> bool:
	return w >= window_q.size() - GS.machine_count()

func kind_of(id: int) -> int:
	return look[id] >> 6

func dir_of(id: int) -> int:
	return 1 if (flags[id] & F_SOUTH) else 0

## 候车厅占用：一楼 + 二楼 + 检票排队 + 大包多占的位置
func hall_occ() -> int:
	return hall_list.size() + up_list.size() + count_by_state[S_GATE_Q] + green_q.size() + big_in_hall

func car_width() -> float:
	return TRAIN_RECT.size.x / maxf(1.0, float(train_cars if train_cars > 0 else GS.car_count()))

func door_pos(i: int) -> Vector2:
	var cw := car_width()
	var car := i / Balance.DOORS_PER_CAR
	var k := i % Balance.DOORS_PER_CAR
	var x := TRAIN_RECT.position.x + cw * car + cw * (k + 0.5) / Balance.DOORS_PER_CAR
	return Vector2(x, DOOR_Y)

func train_offset_x() -> float:
	# 进站从左边滑入，离站向右滑出
	if not train_present:
		return 2000.0
	var t := clampf(train_anim, 0.0, 1.0)
	return lerpf(-760.0, 0.0, 1.0 - pow(1.0 - t, 3.0))


static func _snake(base: Vector2, k: int, rows: int, spacing: float, max_cols: int, dir_y: float) -> Vector2:
	var col := k / rows
	var row := k % rows
	if col >= max_cols:
		return Vector2.INF
	var side := 1.0 if col % 2 == 1 else -1.0
	var off := float((col + 1) / 2) * spacing * side
	return base + Vector2(off, dir_y * row * spacing)


func _queue_slot(kind: int, qi: int, k: int) -> Vector2:
	if kind == S_WINDOW_Q or kind == S_GATE_Q:
		var arr: Array = window_lanes if kind == S_WINDOW_Q else gate_lanes
		if qi < arr.size() and not (arr[qi] as PackedVector2Array).is_empty():
			var L: PackedVector2Array = arr[qi]
			if k < L.size():
				return L[k]
			if not L.is_empty():
				# 通道排满了，接在通道尾巴后面继续蛇形
				var rows := 40 if kind == S_WINDOW_Q else 26
				return _snake(L[L.size() - 1] + Vector2(0, 9), k - L.size(), rows, 7.5, 6, 1.0)
	match kind:
		S_WINDOW_Q:
			var cols := maxi(1, int(PLAZA_RECT.size.x / window_q.size() / 8.0) - 1)
			return _snake(window_pos(qi) + Vector2(0, 26), k, 40, 7.5, cols, 1.0)
		S_GATE_Q:
			var cols2 := maxi(1, int(HALL_RECT.size.x / gate_q.size() / 8.0) - 1)
			return _snake(gate_pos(qi) + Vector2(0, 24), k, 26, 7.5, cols2, 1.0)
		S_DOOR_Q:
			var cols3 := maxi(1, int(car_width() / Balance.DOORS_PER_CAR / 7.0))
			return _snake(door_pos(qi) + Vector2(0, 12), k, 11, 7.0, cols3, 1.0)
	return Vector2.INF


func _retarget_queue(kind: int, qi: int) -> void:
	var q: Array = _queue_array(kind)[qi]
	for k in q.size():
		var id: int = q[k]
		var p := _queue_slot(kind, qi, k)
		if p == Vector2.INF:
			p = _overflow_spot(kind)
			if tgt[id].distance_squared_to(p) < 400.0 or _in_overflow_zone(kind, tgt[id]):
				continue  # 已经在外围等着了，别来回跑
		tgt[id] = p


func _retarget_all_queues() -> void:
	for i in window_q.size():
		_retarget_queue(S_WINDOW_Q, i)
	for i in gate_q.size():
		_retarget_queue(S_GATE_Q, i)
	for i in door_q.size():
		_retarget_queue(S_DOOR_Q, i)


func _queue_array(kind: int) -> Array:
	match kind:
		S_WINDOW_Q: return window_q
		S_GATE_Q: return gate_q
	return door_q


func _overflow_spot(kind: int) -> Vector2:
	match kind:
		S_WINDOW_Q: return _rand_in(PLAZA_RECT.grow(-6))
		S_GATE_Q: return _rand_in(HALL_RECT.grow(-6))
	return _rand_in(PLATFORM_RECT.grow(-4))


func _in_overflow_zone(kind: int, p: Vector2) -> bool:
	match kind:
		S_WINDOW_Q: return PLAZA_RECT.has_point(p)
		S_GATE_Q: return HALL_RECT.has_point(p)
	return PLATFORM_RECT.has_point(p)


static func _rand_in(r: Rect2) -> Vector2:
	return Vector2(randf_range(r.position.x, r.end.x), randf_range(r.position.y, r.end.y))


static func _shortest(qs: Array) -> int:
	var best := 0
	for i in qs.size():
		if qs[i].size() < qs[best].size():
			best = i
	return best


# ---------- 时间 ----------
func year_length() -> float:
	return Balance.DAYS_PER_YEAR * Balance.SECONDS_PER_DAY

func day_index() -> int:
	return mini(int(GS.year_time / Balance.SECONDS_PER_DAY), Balance.DAYS_PER_YEAR - 1)

func clock_text() -> String:
	var f := fmod(GS.year_time, Balance.SECONDS_PER_DAY) / Balance.SECONDS_PER_DAY
	if GS.year_time >= year_length():
		f = 0.9999
	var minutes := int(6 * 60 + f * 18 * 60)
	return "%02d:%02d" % [minutes / 60, minutes % 60]

func demand_until(t: float) -> int:
	var total_w := 0.0
	for d in Balance.DAYS_PER_YEAR:
		total_w += Balance.day_weight(d, GS.year)
	var acc := 0.0
	# 到站时间整体压缩到除夕最后 15 秒之前
	var day_f := minf(t * year_length() / (year_length() - Balance.ARRIVAL_CUTOFF), year_length()) / Balance.SECONDS_PER_DAY
	for d in Balance.DAYS_PER_YEAR:
		var portion := clampf(day_f - d, 0.0, 1.0)
		acc += Balance.day_weight(d, GS.year) * portion
	return int(floor(GS.year_demand() * acc / total_w))


# ---------- 主循环 ----------
func _process(delta: float) -> void:
	frame += 1
	if not running:
		_render()
		return
	var dt := delta * speed_mult
	GS.year_time += dt
	# 暴雪时列车时刻表停走（已经停在站台的车照常开走）；手动临客停站时时刻表也等一等，
	# 临客开走后，正点车之间的空档时间加快走，把耽误的时间补回来（不会让年底少开车）
	if snow_active and not train_present:
		pass
	elif train_present and train_called and called_left > 0.0:
		clock_debt += dt
	else:
		var adv := dt
		if clock_debt > 0.0 and not train_present:
			var extra := minf(clock_debt, dt)
			adv += extra
			clock_debt -= extra
		GS.train_clock += adv
	var d := day_index()
	if d != _last_day:
		_last_day = d
		_last_charges = GS.call_charges()
		var spent := GS.stat_get("calls_today") if GS.stat_get("last_call_day") == d else 0
		calls_left = maxi(0, _last_charges - spent)
	_spawn()
	_update_windows(dt)
	_update_hall()
	_update_gates(dt)
	_update_train(dt)
	_update_events(dt)
	_move(dt)
	if frame % 2 == 0:
		_separate()
	if frame % 20 == 0:
		GS.stat_max("peak", active_count + backlog)
	if babies_waiting > 0 and GS.level("mother") <= 0:
		GS.add_rep(-Balance.BABY_REP_DRAIN * babies_waiting * dt)
	_render()
	autosave_timer += delta
	if autosave_timer > 30.0:
		autosave_timer = 0.0
		GS.save_game()
	if GS.year_time >= year_length():
		_end_year()


func _alloc(state: int, p: Vector2) -> int:
	if free_ids.is_empty():
		return -1
	var id: int = free_ids.pop_back()
	st[id] = state
	pos[id] = p
	tgt[id] = p
	flags[id] = 0
	var lug := 0 if randf() < 0.55 else 1 + randi() % 3
	# 时代二起：老人 / 抱娃 / 民工大包
	var kind := K_NORMAL
	var sh: Array = Balance.SPECIAL_SHARE[GS.era()]
	var r := randf()
	if r < float(sh[0]):
		kind = K_ELDER
	elif r < float(sh[0]) + float(sh[1]):
		kind = K_BABY
	elif r < float(sh[0]) + float(sh[1]) + float(sh[2]):
		kind = K_BIG
		lug = 2
		if randf() < GS.bag_ship_chance():
			kind = K_NORMAL   # 大包托运走了
			lug = 0
	spd[id] = randf_range(0.8, 1.2) * (Balance.ELDER_SPEED if kind == K_ELDER else 1.0)
	look[id] = (randi() % UITheme.COATS.size()) | (lug << 4) | (kind << 6)
	# 服装和行李在同一名旅客身上不变化，只在分配槽位时写入一次。
	buffer[id * STRIDE + 8] = float(look[id] & 15) / 16.0
	buffer[id * STRIDE + 9] = (float(lug + 4 * kind) + 0.5) / 16.0
	render_limit = maxi(render_limit, id + 1)
	if GS.era() >= 3 and randf() < 0.5:
		flags[id] |= F_SOUTH
	active_count += 1
	return id


func _release(id: int) -> void:
	st[id] = S_FREE
	via[id] = Vector2.INF
	pos[id] = Vector2(-9999, -9999)
	buffer[id * STRIDE + 3] = pos[id].x
	buffer[id * STRIDE + 7] = pos[id].y
	flags[id] = 0
	free_ids.append(id)
	active_count -= 1


## 时代三：选窗口。订好票的人去取票机（没有就去人工窗口取票），没订票的人只能去人工窗口
func _pick_window(booked: bool) -> int:
	var best := -1
	var machines := GS.machine_count() > 0
	for w in window_q.size():
		var m := is_machine(w)
		if machines:
			if booked != m:
				continue
		if best < 0 or window_q[w].size() < window_q[best].size():
			best = w
	return best if best >= 0 else _shortest(window_q)


func _spawn() -> void:
	var due := mini(demand_until(GS.year_time) + int(rush_pull), GS.year_demand())
	var pending := due - GS.year_spawned
	backlog = maxi(0, pending - free_ids.size())
	var n := mini(mini(pending, free_ids.size()), 60)
	var share := GS.booked_share() if not rush_active else 0.0
	for _k in n:
		var id := _alloc(S_WINDOW_Q, Vector2(randf_range(40, W - 40), H + randf_range(8, 40)))
		if id < 0:
			break
		if share > 0.0 and randf() < share:
			flags[id] |= F_BOOKED
		var w := _pick_window((flags[id] & F_BOOKED) != 0)
		window_q[w].append(id)
		var slot := _queue_slot(S_WINDOW_Q, w, window_q[w].size() - 1)
		tgt[id] = slot if slot != Vector2.INF else _overflow_spot(S_WINDOW_Q)
		GS.year_spawned += 1


## 卖 / 取票，budget 是能处理多少“份”（订好票的人在人工窗口取票只占半份；退票的人占一份但不出票）。返回用掉的份数
func _sell_from(w: int, budget: float) -> float:
	var used := 0.0
	var sold := 0
	var q: Array = window_q[w]
	var machine := is_machine(w)
	while not q.is_empty():
		var id: int = q[0]
		var f := flags[id]
		var c := 1.0
		if (f & F_BOOKED) and not machine:
			c = Balance.PICKUP_COST
		if used + c > budget + 0.001:
			break
		q.pop_front()
		used += c
		if f & F_REFUND:
			# 退票：不走了，票作废（没开专窗，所以没人接手这张票）
			refund_ids.erase(id)
			GS.year_cancelled += 1
			_release(id)
			continue
		sold += 1
		GS.stat_add("tickets")
		if f & F_BOOKED:
			GS.stat_add("pickup")
		else:
			GS.add_money(Balance.MONEY_PER_TICKET)
		_give_ticket(id)
	if used > 0.0:
		_retarget_queue(S_WINDOW_Q, w)
	return used


func _give_ticket(id: int) -> void:
	if hall_occ() < GS.hall_capacity():
		_enter_hall(id)
	else:
		st[id] = S_WAIT_OUT
		tgt[id] = _rand_in(Rect2(PLAZA_RECT.position.x, PLAZA_RECT.position.y + 4, PLAZA_RECT.size.x, 60))
		out_list.append(id)


func _enter_hall(id: int) -> void:
	# 一楼满了、又有二层候车楼：坐扶梯上二楼
	if GS.level("hall2") > 0 and hall_list.size() >= mini(GS.floor1_capacity(), Balance.FLOOR1_CAP_WITH_HALL2):
		st[id] = S_UP
		tgt[id] = ESCALATOR + Vector2(randf_range(-6, 6), randf_range(70, 100))
		up_list.append(id)
		return
	st[id] = S_HALL
	if kind_of(id) == K_BABY and GS.level("mother") > 0:
		tgt[id] = _rand_in(MOTHER_RECT.grow(-10))
	else:
		tgt[id] = _rand_in(Rect2(HALL_RECT.position.x + 8, HALL_RECT.position.y + 120, HALL_RECT.size.x - 16, HALL_RECT.size.y - 128))
	hall_list.append(id)


func _update_windows(dt: float) -> void:
	var rate0 := GS.clerk_rate()
	if scalper_active:
		rate0 *= maxf(0.4, 1.0 - 0.2 * scalpers.size())
	for w in window_q.size():
		var machine := is_machine(w)
		var rate := rate0 * (1.0 + float(lane_bonus.get("w%d" % w, 0.0)))
		if machine:
			rate = 0.0 if rush_active else Balance.MACHINE_RATE
		window_acc[w] = minf(window_acc[w] + rate * dt, 3.0)
		var q: Array = window_q[w]
		if q.is_empty():
			window_acc[w] = minf(window_acc[w], 1.0)
			continue
		# 队头要走到窗口附近才出票
		var head: int = q[0]
		if pos[head].distance_squared_to(window_pos(w)) > 60.0 * 60.0:
			continue
		if window_acc[w] >= Balance.PICKUP_COST:
			window_acc[w] -= _sell_from(w, window_acc[w])


func _update_hall() -> void:
	# 候车厅有空位，把门外等的人放进来
	var room := GS.hall_capacity() - hall_occ()
	var moved := 0
	while room > 0 and not out_list.is_empty() and moved < 20:
		var id: int = out_list.pop_front()
		_enter_hall(id)
		room -= 2 if kind_of(id) == K_BIG else 1
		moved += 1
	# 候车的人去检票口排队（每个闸机最多排 70 人）；老人/抱娃有绿色通道就走绿色通道
	var guard := 0
	var green := has_green()
	while guard < 30:
		# 二楼有人：每隔一个从二楼叫下来一个（坐扶梯下来检票）
		_up_flip = not _up_flip
		var from_up := hall_list.is_empty() or (not up_list.is_empty() and _up_flip)
		if from_up and up_list.is_empty():
			break
		var g := _shortest(gate_q)
		var id2: int = up_list[0] if from_up else hall_list[0]
		var k := kind_of(id2)
		var to_green := green and (k == K_ELDER or k == K_BABY)
		if to_green:
			if green_q.size() >= 60:
				break
		elif gate_q[g].size() >= 70:
			break
		if from_up:
			up_list.pop_front()
			pos[id2] = ESCALATOR + Vector2(randf_range(-6, 6), 30)   # 从二楼扶梯下来
		else:
			hall_list.pop_front()
		st[id2] = S_GATE_Q
		if to_green:
			green_q.append(id2)
			tgt[id2] = _green_slot(green_q.size() - 1)
		else:
			gate_q[g].append(id2)
			var slot := _queue_slot(S_GATE_Q, g, gate_q[g].size() - 1)
			tgt[id2] = slot if slot != Vector2.INF else _overflow_spot(S_GATE_Q)
		guard += 1


func _green_slot(k: int) -> Vector2:
	var p := _snake(green_pos() + Vector2(0, 24), k, 30, 7.5, 3, 1.0)
	return p if p != Vector2.INF else Vector2(GREEN_X + randf_range(-14, 14), randf_range(290, 460))


func _platform_room() -> bool:
	return platform_list.size() + prio_list.size() + count_by_state[S_DOOR_Q] < GS.platform_cap()


## 普通闸机检票：budget 份；老人 / 抱娃要花 2 份。返回用掉的份数
func _pass_gate(g: int, budget: float) -> float:
	var used := 0.0
	var q: Array = gate_q[g]
	var slow := GS.special_gate_cost()
	while not q.is_empty() and _platform_room():
		var id: int = q[0]
		var k := kind_of(id)
		var c := slow if (k == K_ELDER or k == K_BABY) else 1.0
		if used + c > budget + 0.001:
			break
		q.pop_front()
		used += c
		st[id] = S_PLATFORM
		tgt[id] = _rand_in(PLATFORM_RECT.grow(-6))
		platform_list.append(id)
	if used > 0.0:
		_retarget_queue(S_GATE_Q, g)
	return used


func _update_gates(dt: float) -> void:
	for g in gate_q.size():
		if luggage_active and g == luggage_gate:
			continue   # 大件行李堵着，过不去
		var rate := GS.gate_auto_rate() * (1.0 + float(lane_bonus.get("g%d" % g, 0.0)))
		if g == held_gate:
			rate += Balance.GATE_HOLD_RATE
		gate_acc[g] = minf(gate_acc[g] + rate * dt, 3.0)
		var q: Array = gate_q[g]
		if q.is_empty():
			gate_acc[g] = minf(gate_acc[g], 1.0)
			continue
		if pos[q[0]].distance_squared_to(gate_pos(g)) > 50.0 * 50.0:
			continue
		if gate_acc[g] >= 1.0:
			var used := _pass_gate(g, gate_acc[g])
			gate_acc[g] -= used
			if used > 0.0 and g == held_gate:
				_fx("gate_pass", gate_pos(g), used)
	# 绿色通道
	if has_green():
		green_acc = minf(green_acc + GS.green_rate() * dt, 3.0)
		if green_q.is_empty():
			green_acc = minf(green_acc, 1.0)
		elif pos[green_q[0]].distance_squared_to(green_pos()) < 50.0 * 50.0:
			var passed := 0
			while green_acc >= 1.0 and not green_q.is_empty() and _platform_room():
				var id: int = green_q.pop_front()
				green_acc -= 1.0
				st[id] = S_PLATFORM
				flags[id] |= F_PRIO
				tgt[id] = _rand_in(Rect2(PLATFORM_RECT.position.x + 4, PLATFORM_RECT.position.y + 6, 200, PLATFORM_RECT.size.y - 12))
				prio_list.append(id)
				passed += 1
			if passed > 0:
				GS.stat_add("green", passed)
				for k in green_q.size():
					tgt[green_q[k]] = _green_slot(k)


func train_cycle() -> float:
	return Balance.SECONDS_PER_DAY / float(GS.trains_per_day())

## 每趟车停靠多久：固定停靠时间，车次太密时按间隔压缩。增开临客 = 一天里总停靠时间更多
func dwell_time() -> float:
	return minf(Balance.TRAIN_DWELL, train_cycle() * Balance.MAX_DWELL_FRACTION)


func train_phase() -> float:
	return fmod(GS.train_clock, train_cycle()) / train_cycle()

## 按时刻表，下一趟车还有几秒（不管现在站台上有没有车）
func sched_next_in() -> float:
	if train_phase() * train_cycle() < dwell_time():
		return 0.0
	return (1.0 - train_phase()) * train_cycle()

func next_train_in() -> float:
	if train_present:
		return 0.0
	return sched_next_in()


## 时代二：手动加开一趟临客（站台空着、离下一趟正点车还早、没下暴雪的时候）
## 站台空着、没下暴雪就能叫：临客马上进站停 12 秒，这期间正点车时刻表等着它
func can_call_train() -> bool:
	return GS.era() >= 2 and calls_left > 0 and called_left <= 0.0 and not train_present and not snow_active \
		and sched_next_in() >= Balance.CALL_MIN_GAP and GS.year_time < year_length() - 20.0


func call_train() -> bool:
	if not can_call_train():
		return false
	calls_left -= 1
	called_left = Balance.CALL_TRAIN_DWELL
	GS.year_stats["last_call_day"] = day_index()
	GS.year_stats["calls_today"] = GS.call_charges() - calls_left
	GS.stat_add("called")
	return true


## 时代三：切换下一趟车的方向
func toggle_dir() -> void:
	next_dir = 1 - next_dir
	_fx("dir_toggle", DIR_BTN)


func _update_train(dt: float) -> void:
	var sched := train_phase() * train_cycle() < dwell_time()
	if called_left > 0.0:
		called_left -= dt
	# 临客停够了就开走（哪怕这时买了“增开临客”让时刻表的相位变了，也不会卡住）
	if train_present and train_called and called_left <= 0.0 and not hold_train:
		_train_depart()
		return
	var present := (sched or called_left > 0.0 or (hold_train and train_present)) and GS.year_time < year_length()
	if snow_active and not train_present:
		present = false
	if present and not train_present:
		_train_arrive(called_left > 0.0 and not sched)
	elif not present and train_present:
		_train_depart()
	if not train_present:
		return
	train_anim += dt / 1.5
	if train_anim < 1.0:
		return  # 还在进站
	# 站台上的人去车门排队（优先：走过绿色通道的；时代三只上本趟方向的）
	var queued := 0
	for q in door_q:
		queued += q.size()
	var want := mini(train_cap_left - queued, 40)
	if want > 0:
		var picked := _take_platform(want, train_dir if GS.era() >= 3 else -1)
		for id in picked:
			var dq := _shortest(door_q)
			if door_q[dq].size() >= 30:
				platform_list.append(id)
				continue
			st[id] = S_DOOR_Q
			door_q[dq].append(id)
			var slot := _queue_slot(S_DOOR_Q, dq, door_q[dq].size() - 1)
			tgt[id] = slot if slot != Vector2.INF else _overflow_spot(S_DOOR_Q)
	var rate := GS.door_auto_rate()
	for d in door_q.size():
		door_acc[d] = minf(door_acc[d] + rate * dt, 3.0)
		var n := int(door_acc[d])
		if n > 0:
			door_acc[d] -= _board(d, n)


## 从站台上挑 n 个人去车门（先挑优先的；dir >= 0 时只挑这个方向的）
func _take_platform(n: int, dir: int) -> Array[int]:
	var out: Array[int] = []
	for which in 2:
		var lst: Array[int] = prio_list if which == 0 else platform_list
		if lst.is_empty() or out.size() >= n:
			continue
		if dir < 0:
			while out.size() < n and not lst.is_empty():
				out.append(lst.pop_front())
			continue
		var keep: Array[int] = []
		for id in lst:
			if out.size() < n and dir_of(id) == dir:
				out.append(id)
			else:
				keep.append(id)
		if which == 0:
			prio_list = keep
		else:
			platform_list = keep
	return out


func _board(d: int, n: int, forced := false) -> int:
	var q: Array = door_q[d]
	var boarded := 0
	while boarded < n and not q.is_empty() and train_cap_left > 0:
		var id: int = q[0]
		if pos[id].distance_squared_to(door_pos(d)) > 40.0 * 40.0 and not forced:
			break  # 自动上车要等人走到门口
		q.pop_front()
		train_cap_left = maxi(0, train_cap_left - (Balance.BIG_BAG_SEATS if kind_of(id) == K_BIG else 1))
		_release(id)
		boarded += 1
		GS.year_sent += 1
		GS.add_money(Balance.MONEY_PER_BOARD * (0.5 + GS.reputation / 100.0))
		GS.add_rep(0.01)
	if boarded > 0:
		_retarget_queue(S_DOOR_Q, d)
	return boarded


func _train_arrive(called := false) -> void:
	train_present = true
	train_called = called
	train_anim = 0.0
	train_index = int(GS.train_clock / train_cycle())
	train_cars = GS.car_count()
	train_cap_left = train_cars * GS.seats_per_car()
	GS.stat_add("trains")
	_fx("train_arrive", Vector2(360, 66))
	door_q.clear()
	door_acc.clear()
	for i in train_cars * Balance.DOORS_PER_CAR:
		door_q.append([])
		door_acc.append(0.0)
	var label := "临客进站" if called else "列车进站"
	if GS.era() >= 3:
		# 方向：智能调度屏按站台上的人数自动选，否则按玩家选的（默认一趟北上一趟南下）
		if GS.level("smartscreen") > 0:
			var cnt := [0, 0]
			for id in platform_list:
				cnt[dir_of(id)] += 1
			for id in prio_list:
				cnt[dir_of(id)] += 1
			next_dir = 0 if cnt[0] >= cnt[1] else 1
		train_dir = next_dir
		if not called:
			next_dir = 1 - train_dir   # 正点车默认一趟北上一趟南下；临客不打乱顺序
		label += "（%s）" % DIR_NAMES[train_dir]
		if not called:
			_drop_transfers()
	toast.emit("%s！%d 节车厢，可载 %d 人" % [label, train_cars, train_cap_left])


## 时代三：换乘旅客从车上下来，直接站到站台上等另一个方向的车（算在今年要回家的人里）
func _drop_transfers() -> void:
	var per_train := float(GS.year_demand()) * Balance.TRANSFER_SHARE / (GS.trains_per_day() * Balance.DAYS_PER_YEAR)
	var n := int(round(per_train * randf_range(0.6, 1.4)))
	n = mini(n, GS.year_demand() - GS.year_spawned)
	n = mini(n, free_ids.size())
	for k in n:
		var dp := door_pos(randi() % maxi(1, door_q.size()))
		var id := _alloc(S_PLATFORM, dp + Vector2(randf_range(-4, 4), 10))
		if id < 0:
			break
		if train_dir == 0:
			flags[id] |= F_SOUTH
		else:
			flags[id] &= ~F_SOUTH
		tgt[id] = _rand_in(PLATFORM_RECT.grow(-6))
		platform_list.append(id)
		GS.year_spawned += 1
	if n > 0:
		GS.stat_add("transfer", n)


func _train_depart() -> void:
	train_present = false
	called_left = 0.0
	var back: Array[int] = []
	var back_prio: Array[int] = []
	for q in door_q:
		for id in q:
			st[id] = S_PLATFORM
			tgt[id] = _rand_in(PLATFORM_RECT.grow(-6))
			if flags[id] & F_PRIO:
				back_prio.append(id)
			else:
				back.append(id)
	back.append_array(platform_list)
	platform_list = back
	back_prio.append_array(prio_list)
	prio_list = back_prio
	door_q.clear()
	door_acc.clear()
	_fx("train_depart", Vector2(700, 66))
	if snow_active:
		toast.emit("列车开出。暴雪还没停，下一趟车晚点")
	else:
		toast.emit("列车开出，下一趟 %.0f 秒后进站" % sched_next_in())


# ---------- 事件 ----------
func _update_events(dt: float) -> void:
	_update_scalpers(dt)
	# 走失儿童
	if child_active:
		child_timer -= dt
		if child_pos.distance_to(child_tgt) < 3.0:
			child_tgt = _rand_in(HALL_RECT.grow(-10)) if randf() < 0.6 else _rand_in(PLAZA_RECT.grow(-10))
		child_pos = child_pos.move_toward(child_tgt, 22.0 * dt)
		if child_auto >= 0.0:
			child_auto -= dt
			if child_auto < 0.0:
				_find_child(true)
				return
		if child_timer <= 0.0:
			child_active = false
			GS.add_rep(-4.0)
			toast.emit("孩子最后被别的旅客送回了家长身边，但车站挨了批评。口碑 -4")
	else:
		next_child -= dt
		if next_child <= 0.0 and GS.year_time < year_length() - 10.0:
			next_child = randf_range(Balance.CHILD_INTERVAL.x, Balance.CHILD_INTERVAL.y) * Balance.CHILD_ERA_MULT[GS.era()]
			child_active = true
			child_timer = Balance.CHILD_DURATION
			child_pos = _rand_in(HALL_RECT.grow(-20))
			child_tgt = child_pos
			child_auto = 10.0 if randf() < 0.3 * GS.level("xunren") else -1.0
			toast.emit("广播：有位小朋友和家人走散了，请在人群里找到闪光的孩子")
			_fx("chime", child_pos)
	_update_luggage(dt)
	_update_snow(dt)
	if GS.era() >= 3:
		_update_rush(dt)
		_update_refund(dt)


func _update_scalpers(dt: float) -> void:
	if not scalpers.is_empty():
		for sc in scalpers:
			sc["timer"] -= dt
			sc["steal"] -= dt
			if (sc["pos"] as Vector2).distance_to(sc["tgt"]) < 4.0:
				var w := randi() % window_q.size()
				sc["tgt"] = window_pos(w) + Vector2(randf_range(-30, 30), randf_range(30, 90))
			sc["pos"] = (sc["pos"] as Vector2).move_toward(sc["tgt"], 34.0 * dt)
			if sc["steal"] <= 0.0:
				sc["steal"] = 3.0
				GS.add_rep(-0.4)
			if sc["auto"] >= 0.0:
				sc["auto"] -= dt
				if sc["auto"] < 0.0:
					_catch_scalper(true, sc)
					return
		var gone: Array = scalpers.filter(func(x): return x["timer"] <= 0.0 and x["auto"] < 0.0)
		if not gone.is_empty():
			for x in gone:
				scalpers.erase(x)
			GS.add_rep(-3.0 * gone.size())
			toast.emit("%s带着一沓票溜了……口碑 -%d" % ["黄牛" if gone.size() == 1 else "%d 个黄牛" % gone.size(), 3 * gone.size()])
		return
	next_scalper -= dt
	if next_scalper <= 0.0 and GS.year_time < year_length() - 10.0:
		next_scalper = randf_range(Balance.SCALPER_INTERVAL.x, Balance.SCALPER_INTERVAL.y) * (1.0 + 0.3 * GS.level("police"))
		var gr := GS.gang_range()
		var n := randi_range(gr.x, gr.y)
		if n > 1 and randf() < 0.33 * GS.level("lianfang"):
			n -= 1
		var start := Vector2(randf_range(60, W - 60), H - 20)
		for k in n:
			var w := randi() % window_q.size()
			scalpers.append({"pos": start + Vector2(k * 18.0 - 9.0 * (n - 1), randf_range(-6, 6)),
				"tgt": window_pos(w) + Vector2(randf_range(-20, 20), 60), "timer": Balance.SCALPER_DURATION + k * 4.0,
				"steal": 3.0, "auto": randf_range(3.0, 6.0) if randf() < GS.police_catch_chance() else -1.0})
		if n > 1:
			GS.stat_add("gang")
			toast.emit("一伙 %d 个黄牛在窗口倒票！把戴墨镜的都点住" % n)
		else:
			toast.emit("有黄牛在窗口倒票！快点红色的人抓住他")
		_fx("alert", start)


func _update_luggage(dt: float) -> void:
	if luggage_active:
		luggage_timer -= dt
		luggage_shake = maxf(0.0, luggage_shake - dt)
		if luggage_gate >= gate_q.size() or luggage_timer <= 0.0:
			luggage_active = false
			GS.add_rep(-1.0)
			toast.emit("站务员费了半天劲才把大件行李挪开，检票口耽误了不少时间。口碑 -1")
			_fx("luggage_clear", luggage_pos)
		return
	next_luggage -= dt
	if next_luggage <= 0.0 and GS.year_time < year_length() - 15.0 and gate_q.size() > 0:
		next_luggage = randf_range(Balance.LUGGAGE_INTERVAL.x, Balance.LUGGAGE_INTERVAL.y)
		luggage_active = true
		luggage_gate = randi() % gate_q.size()
		luggage_pos = gate_pos(luggage_gate) + Vector2(randf_range(-10, 10), 60)
		luggage_hits = GS.luggage_clicks()
		luggage_timer = GS.luggage_auto_time()
		toast.emit("检票%d 被一个超大蛇皮袋堵住了！快点 %d 下把它搬开" % [luggage_gate + 1, luggage_hits])
		_fx("alert", luggage_pos)


func _hit_luggage() -> void:
	luggage_hits -= 1
	luggage_shake = 0.25
	_fx("luggage_hit", luggage_pos)
	if luggage_hits <= 0:
		luggage_active = false
		GS.stat_add("luggage")
		var reward := 15.0 * GS.year
		GS.add_money(reward)
		GS.add_rep(2.0)
		toast.emit("大件行李搬开了，检票%d 恢复通行！经费 +%s 口碑 +2" % [luggage_gate + 1, Fmt.num(reward)])
		_fx("luggage_clear", luggage_pos, reward)


func _update_snow(dt: float) -> void:
	if snow_active:
		snow_timer -= dt
		if snow_timer <= 0.0:
			snow_active = false
			toast.emit("雪停了，铁路恢复运行，列车陆续进站")
			_fx("snow_end")
		return
	if not snow_times.is_empty() and GS.year_time >= snow_times[0]:
		snow_times.pop_front()
		snow_active = true
		snow_timer = GS.snow_duration()
		GS.stat_add("snow")
		toast.emit("暴雪！线路结冰，列车晚点约 %d 秒。候车厅要顶住了" % int(snow_timer))
		_fx("snow_start")


# ---------- 时代三：抢票高峰 ----------
func _rush_start_t() -> float:
	return (Balance.RUSH_HOUR - 6.0) / 18.0 * Balance.SECONDS_PER_DAY


func _update_rush(dt: float) -> void:
	if rush_active:
		rush_timer -= dt
		rush_pull = minf(rush_pull + Balance.RUSH_PULL_RATE * dt, float(GS.year_demand()))
		if rush_timer <= 0.0:
			_end_rush(false)
		return
	var d := day_index()
	if d != _rush_day and fmod(GS.year_time, Balance.SECONDS_PER_DAY) >= _rush_start_t() and GS.year_time < year_length() - 20.0:
		_rush_day = d
		rush_active = true
		rush_timer = GS.rush_duration()
		rush_taps = Balance.RUSH_TAPS
		GS.stat_add("rush")
		toast.emit("8:00 放票！抢票高峰，售票系统繁忙：取票机停机、人潮涌来。连点【系统繁忙】扩容")
		_fx("rush_start", RUSH_POS)


func _end_rush(fixed: bool) -> void:
	rush_active = false
	if fixed:
		GS.add_rep(1.0)
		toast.emit("服务器扩容完成，取票机恢复！口碑 +1")
		_fx("good", RUSH_POS, 0.0)
	else:
		toast.emit("抢票高峰过去了，系统恢复")
		_fx("snow_end")


func hit_rush() -> void:
	rush_taps -= 1
	_fx("rush_hit", RUSH_POS)
	if rush_taps <= 0:
		GS.stat_add("rush_fixed")
		_end_rush(true)


# ---------- 时代三：退改签 ----------
func _update_refund(dt: float) -> void:
	if not refund_ids.is_empty():
		if refund_auto >= 0.0:
			refund_auto -= dt
			if refund_auto < 0.0:
				handle_refund(true)
		return
	next_refund -= dt
	if next_refund > 0.0 or GS.year_time > year_length() - 25.0:
		return
	next_refund = randf_range(Balance.REFUND_INTERVAL.x, Balance.REFUND_INTERVAL.y)
	var holders := hall_list.size() + count_by_state[S_GATE_Q]
	if holders < 30:
		return
	var n := clampi(int(round(holders * Balance.REFUND_SHARE)), 6, 50)
	# 从候车 / 检票排队的人里挑：他们拿着票回到人工窗口排队退票 / 改签
	for k in n:
		var id := -1
		if not hall_list.is_empty() and (randf() < 0.5 or count_by_state[S_GATE_Q] <= 0):
			id = hall_list.pop_at(randi() % hall_list.size())
		else:
			var g := randi() % gate_q.size()
			if gate_q[g].is_empty():
				continue
			id = gate_q[g].pop_at(randi() % gate_q[g].size())
		if id < 0:
			continue
		flags[id] |= F_REFUND
		flags[id] &= ~F_BOOKED
		st[id] = S_WINDOW_Q
		var w := _pick_window(false)
		if randf() < 0.5:
			window_q[w].push_front(id)
		else:
			window_q[w].append(id)
		refund_ids.append(id)
	_retarget_all_queues()
	if refund_ids.is_empty():
		return
	refund_auto = 2.5 if randf() < GS.refund_auto_chance() else -1.0
	GS.stat_add("refund_waves")
	toast.emit("退改签潮：%d 位旅客要退票改签，堵在窗口！点【退改签】开专窗，票马上转卖" % refund_ids.size())
	_fx("alert", REFUND_POS)


## 开退改签专窗：要退票的人马上办完离开，退出来的票立刻卖给窗口排队的人（补上空座）
func handle_refund(auto := false) -> void:
	var n := 0
	for id in refund_ids:
		if st[id] != S_WINDOW_Q or not (flags[id] & F_REFUND):
			continue
		for q in window_q:
			if q.has(id):
				q.erase(id)
				break
		GS.year_cancelled += 1
		_release(id)
		n += 1
	refund_ids.clear()
	refund_auto = -1.0
	# 转卖：每张退票给一个排队买票的人
	var resold := 0
	var guard := 0
	while resold < n and guard < n * 3:
		guard += 1
		var w := -1
		for i in window_q.size():
			if is_machine(i):
				continue
			if w < 0 or window_q[i].size() > window_q[w].size():
				w = i
		if w < 0 or window_q[w].is_empty():
			break
		var id2: int = window_q[w].pop_front()
		flags[id2] &= ~F_BOOKED
		GS.stat_add("tickets")
		GS.add_money(Balance.MONEY_PER_TICKET)
		_give_ticket(id2)
		resold += 1
	_retarget_all_queues()
	GS.stat_add("resold", resold)
	GS.add_rep(2.0)
	toast.emit(("候补系统" if auto else "退改签专窗") + "：%d 张退票当场转卖给排队的旅客，口碑 +2" % resold)
	_fx("good", REFUND_POS, resold * Balance.MONEY_PER_TICKET)


func _catch_scalper(auto: bool, sc: Dictionary = {}) -> void:
	if sc.is_empty():
		sc = scalpers[0]
	var at: Vector2 = sc["pos"]
	scalpers.erase(sc)
	scalpers_caught += 1
	GS.stat_add("scalpers")
	_fx("good", at)
	var reward := 30.0 * GS.year * (1.5 if GS.tl("tielu") > 0 else 1.0)
	GS.add_money(reward)
	GS.add_rep(3.0)
	var left := "" if scalpers.is_empty() else "，还剩 %d 个" % scalpers.size()
	toast.emit(("便衣乘警" if auto else "你") + "抓住了黄牛！追回的票平价卖出，经费 +%s 口碑 +3%s" % [Fmt.num(reward), left])


func _find_child(auto: bool) -> void:
	child_active = false
	GS.year_children_found += 1
	GS.stat_add("children")
	GS.add_rep(5.0)
	GS.add_money(20.0 * GS.year)
	toast.emit(("广播寻人系统" if auto else "你") + "找到了孩子！已送到广播站和家人团聚。口碑 +5")
	_fx("good", child_pos, 20.0 * GS.year)


func child_hit_radius() -> float:
	return 30.0 + 6.0 * GS.level("broadcast") + 8.0 * GS.level("xunren")


## 屏幕上的按钮（临客、方向）点击范围
func call_btn_rect() -> Rect2:
	return Rect2(CALL_BTN - Vector2(96, 20) * label_scale, Vector2(192, 40) * label_scale)

func dir_btn_rect() -> Rect2:
	return Rect2(DIR_BTN - Vector2(100, 20) * label_scale, Vector2(200, 40) * label_scale)

func show_call_btn() -> bool:
	return GS.era() >= 2 and GS.level("dispatch") > 0

func show_dir_btn() -> bool:
	return GS.era() >= 3


## 点中的是不是一个事件目标（护栏模式下用来区分“点事件”还是“画护栏”）
func event_hit(p: Vector2) -> bool:
	for sc in scalpers:
		if p.distance_to(sc["pos"]) < 30.0:
			return true
	return (child_active and p.distance_to(child_pos) < child_hit_radius()) \
		or (luggage_active and p.distance_to(luggage_pos) < 34.0) \
		or (rush_active and p.distance_to(RUSH_POS) < 46.0 * label_scale) \
		or (not refund_ids.is_empty() and p.distance_to(REFUND_POS) < 46.0 * label_scale)


# ---------- 交互 ----------
## 返回是否处理了这次点击
func press(p: Vector2) -> bool:
	for sc in scalpers:
		if p.distance_to(sc["pos"]) < 30.0:
			_catch_scalper(false, sc)
			return true
	if child_active and p.distance_to(child_pos) < child_hit_radius():
		_find_child(false)
		return true
	if luggage_active and p.distance_to(luggage_pos) < 34.0:
		_hit_luggage()
		return true
	if rush_active and p.distance_to(RUSH_POS) < 46.0 * label_scale:
		hit_rush()
		return true
	if not refund_ids.is_empty() and p.distance_to(REFUND_POS) < 46.0 * label_scale:
		handle_refund(false)
		return true
	if show_call_btn() and call_btn_rect().has_point(p):
		if call_train():
			_fx("call_train", CALL_BTN)
		else:
			_fx("call_deny", CALL_BTN)
		return true
	if show_dir_btn() and dir_btn_rect().has_point(p):
		if GS.level("smartscreen") > 0:
			toast.emit("智能调度屏会自动安排方向")
		else:
			toggle_dir()
		return true
	for w in window_q.size():
		if Rect2(window_pos(w) - Vector2(38, 36), Vector2(76, 80)).has_point(p):
			var m0 := GS.money
			var used := _sell_from(w, Balance.CLICK_TICKETS * (1.5 if is_machine(w) else 1.0))
			# amount：卖票赚的钱；只取票 / 退票（没进账）时给 -1
			_fx("sell_click", window_pos(w) + Vector2(42, 4), GS.money - m0 if GS.money - m0 > 0.001 else (-1.0 if used > 0.0 else 0.0))
			return true
	if has_green() and Rect2(green_pos() - Vector2(24, 28), Vector2(48, 58)).has_point(p):
		green_acc += 1.0
		_fx("gate_click", green_pos())
		return true
	for g in gate_q.size():
		if Rect2(gate_pos(g) - Vector2(36, 28), Vector2(72, 58)).has_point(p):
			held_gate = g
			gate_acc[g] += 1.0
			_fx("gate_click", gate_pos(g))
			return true
	if train_present and train_anim >= 1.0:
		for d in door_q.size():
			var dp := door_pos(d)
			var cw := car_width() / Balance.DOORS_PER_CAR
			if Rect2(dp.x - cw * 0.5, TRAIN_RECT.position.y, cw, 100).has_point(p):
				var m0 := GS.money
				var n := _board(d, Balance.DOOR_CLICK, true)
				_fx("door_click", Vector2(dp.x, 60), n)
				if n > 0:
					_fx("money_pop", Vector2(dp.x, 40), GS.money - m0)
				return true
	return false


func release() -> void:
	held_gate = -1


# ---------- 移动与分离 ----------
## 走路要穿过护栏的话，先绕到护栏端头（简单的路点寻路）
func _detour(p: Vector2, t: Vector2, i: int) -> Vector2:
	var seg := Rect2(p, Vector2.ZERO).expand(t)
	for k in rail_a.size():
		if not seg.intersects(rail_box[k]):
			continue
		var a := rail_a[k]
		var b := rail_b[k]
		if Geometry2D.segment_intersects_segment(p, t, a, b) != null:
			var e := a if p.distance_to(a) + a.distance_to(t) < p.distance_to(b) + b.distance_to(t) else b
			var o := b if e == a else a
			var w := e + (e - o).normalized() * 10.0
			via[i] = w
			return w
	return t


func _move(dt: float) -> void:
	var base := GS.walk_speed() * dt
	var has_rails := not rail_a.is_empty()
	var phase4 := frame & 3
	for k in 8:
		count_by_state[k] = 0
	var babies := 0
	var bigs := 0
	for i in N:
		var s := st[i]
		count_by_state[s] += 1
		if s == S_FREE:
			continue
		var kd := look[i] >> 6
		if kd != K_NORMAL and (s == S_HALL or s == S_UP or s == S_GATE_Q or s == S_WAIT_OUT):
			if kd == K_BABY:
				babies += 1
			elif kd == K_BIG and s != S_WAIT_OUT:
				bigs += 1
		var p := pos[i]
		if s == S_UP:
			# 坐扶梯上二楼：走到扶梯口就“消失”（不画、不参与推挤）
			if p.x > -9000.0:
				if p.distance_squared_to(tgt[i]) < 9.0:
					pos[i] = Vector2(-9999, -9999)
				else:
					pos[i] = p.move_toward(tgt[i], base * spd[i])
			continue
		var t := tgt[i]
		if has_rails and p != t:
			var v := via[i]
			if v != Vector2.INF:
				if p.distance_squared_to(v) < 9.0:
					via[i] = Vector2.INF
				else:
					t = v
			elif (i & 3) == phase4 and p.distance_squared_to(t) > 144.0:
				t = _detour(p, t, i)
		if p != t:
			pos[i] = p.move_toward(t, base * spd[i])
		elif (s == S_HALL or s == S_WAIT_OUT or s == S_PLATFORM) and randf() < 0.004 * speed_mult:
			# 原地溜达
			var r := HALL_RECT if s == S_HALL else (PLATFORM_RECT if s == S_PLATFORM else PLAZA_RECT)
			if s == S_HALL and kd == K_BABY and GS.level("mother") > 0:
				r = MOTHER_RECT.grow(-6)
			tgt[i] = (p + Vector2(randf_range(-14, 14), randf_range(-10, 10))).clamp(r.position + Vector2(4, 4), r.end - Vector2(4, 4))
	babies_waiting = babies
	big_in_hall = bigs


func _separate() -> void:
	grid_head.fill(-1)
	for i in N:
		if st[i] == S_FREE or st[i] == S_UP:
			continue
		var p := pos[i]
		var cx := clampi(int(p.x / CELL), 0, GRID_W - 1)
		var cy := clampi(int(p.y / CELL), 0, GRID_H - 1)
		var c := cy * GRID_W + cx
		grid_next[i] = grid_head[c]
		grid_head[c] = i
	var nr := rail_a.size()
	var min_d := 4.6
	var min_d2 := min_d * min_d
	for i in N:
		var s := st[i]
		if s == S_FREE or s == S_UP:
			continue
		var p := pos[i]
		var queued := (s == S_WINDOW_Q or s == S_GATE_Q or s == S_DOOR_Q) and p.distance_squared_to(tgt[i]) < 9.0
		if queued:
			continue  # 排好队的人站稳，不参与推挤
		var push := Vector2.ZERO
		var cx := clampi(int(p.x / CELL), 0, GRID_W - 1)
		var cy := clampi(int(p.y / CELL), 0, GRID_H - 1)
		var checks := 0
		for oy in range(-1, 2):
			var yy := cy + oy
			if yy < 0 or yy >= GRID_H:
				continue
			for ox in range(-1, 2):
				var xx := cx + ox
				if xx < 0 or xx >= GRID_W:
					continue
				var j := grid_head[yy * GRID_W + xx]
				while j != -1 and checks < 10:
					if j != i:
						var dv := p - pos[j]
						var d2 := dv.length_squared()
						if d2 < min_d2:
							checks += 1
							if d2 < 0.0001:
								dv = Vector2(randf() - 0.5, randf() - 0.5)
								d2 = 0.01
							push += dv / sqrt(d2) * (min_d - sqrt(d2)) * 0.5
					j = grid_next[j]
		# 护栏：把人推出栏杆
		for rk in nr:
			if not rail_box[rk].has_point(p):
				continue
			var a := rail_a[rk]
			var b := rail_b[rk]
			var cp := Geometry2D.get_closest_point_to_segment(p, a, b)
			var dv2 := p - cp
			var dd := dv2.length()
			if dd < 5.0:
				push += (dv2 / maxf(dd, 0.01) if dd > 0.01 else Vector2.UP) * (5.0 - dd)
		if push != Vector2.ZERO:
			pos[i] = p + push.limit_length(3.0)


func _render() -> void:
	# 保留稳定的实例 ID（动画相位），跳过未使用的槽位并裁掉空尾段。
	while render_limit > 0 and st[render_limit - 1] == S_FREE:
		render_limit -= 1
	if mm_inst.multimesh.visible_instance_count != render_limit:
		mm_inst.multimesh.visible_instance_count = render_limit
	if render_limit == 0:
		return
	var dir_scarf := GS.era() >= 3
	for i in render_limit:
		var s := st[i]
		if s == S_FREE:
			continue
		var o := i * STRIDE
		var p := pos[i]
		buffer[o + 3] = p.x
		buffer[o + 7] = p.y
		buffer[o + 10] = 1.0 if p.distance_squared_to(tgt[i]) > 2.0 else 0.0
		var si := s
		if dir_scarf and (s == S_PLATFORM or s == S_DOOR_Q):
			si = 8 + (1 if (flags[i] & F_SOUTH) else 0)   # 时代三：站台上围巾显示方向
		buffer[o + 11] = (float(si) + 0.5) / 16.0
	mm_inst.multimesh.buffer = buffer


# ---------- 年终 ----------
func stranded_now() -> int:
	return active_count + maxi(0, GS.year_demand() - GS.year_spawned)


func _end_year() -> void:
	running = false
	release()
	if train_present:
		_train_depart()
	scalpers.clear()
	child_active = false
	luggage_active = false
	snow_active = false
	rush_active = false
	refund_ids.clear()
	hold_train = false
	year_ended.emit(stranded_now())


func reset_for_new_year() -> void:
	release()
	hold_train = false
	backlog = 0
	count_by_state.fill(0)
	babies_waiting = 0
	big_in_hall = 0
	for i in N:
		if st[i] != S_FREE:
			_release(i)
	# 下一年从低编号开始复用，避免少量旅客也要绘制全部实例。
	free_ids.sort()
	free_ids.reverse()
	_render()
	for q in window_q:
		q.clear()
	for q in gate_q:
		q.clear()
	# 重置存档后升级等级归零，多出来的窗口/闸机也要收回（之前会残留）
	window_q.resize(mini(window_q.size(), GS.window_count()))
	window_acc.resize(window_q.size())
	gate_q.resize(mini(gate_q.size(), GS.gate_count()))
	gate_acc.resize(gate_q.size())
	window_acc.fill(0.0)
	gate_acc.fill(0.0)
	door_q.clear()
	door_acc.clear()
	hall_list.clear()
	out_list.clear()
	platform_list.clear()
	prio_list.clear()
	up_list.clear()
	green_q.clear()
	green_acc = 0.0
	train_present = false
	called_left = 0.0
	clock_debt = 0.0
	train_called = false
	scalpers_caught = 0
	scalpers.clear()
	child_active = false
	rush_active = false
	rush_pull = 0.0
	_rush_day = -1
	refund_ids.clear()
	refund_auto = -1.0
	next_refund = randf_range(Balance.REFUND_INTERVAL.x, Balance.REFUND_INTERVAL.y) * 0.6
	_last_day = -1
	_last_charges = 0
	calls_left = 0
	next_dir = 0
	next_scalper = randf_range(Balance.SCALPER_INTERVAL.x, Balance.SCALPER_INTERVAL.y) * 0.5
	next_child = randf_range(Balance.CHILD_INTERVAL.x, Balance.CHILD_INTERVAL.y) * 0.6
	luggage_active = false
	snow_active = false
	next_luggage = randf_range(Balance.LUGGAGE_INTERVAL.x, Balance.LUGGAGE_INTERVAL.y) * 0.5
	_schedule_snow()
	_sync_structures()
	running = true
