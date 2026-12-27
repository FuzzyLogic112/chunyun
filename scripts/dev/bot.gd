class_name BalanceBot
extends RefCounted
## 开发用：脚本化的“玩家画像”，用于无界面平衡测试（--balance=<画像>）和自测（--selftest）。
## 所有速率都按“×1 倍速下的现实秒”计，和真人手速可比。
##   idle     挂机：不点、不买（只靠自动售票/检票/列车员）
##   clicker  只点不买：普通手速点击，但从不升级（用来证明“升级很重要”）
##   average  普通玩家：每秒约 2 次操作，随手点最挤的地方；每 15 秒买一次最便宜的升级；事件反应慢、偶尔漏掉
##   optimal  老练玩家：每秒约 5 次操作，盯瓶颈点；看瓶颈买升级；事件秒处理

var profile := "average"
var sim: StationSim
var act_acc := 0.0
var buy_acc := 0.0
var hold_left := 0.0
var react := {}          # 事件 -> 剩余反应时间（<0 表示这次不处理）
var clicks := 0
var rng := RandomNumberGenerator.new()
var era_acc := 0.0
var _dir_checked := -1


func _init(p: String, s: StationSim, seed_v := 7) -> void:
	profile = p
	sim = s
	rng.seed = seed_v


func act_rate() -> float:
	match profile:
		"clicker", "average": return 2.0
		"optimal": return 5.0
	return 0.0


func buys() -> bool:
	return profile == "average" or profile == "optimal"


## 每个模拟步调用一次；dt 为游戏内秒
func step(dt: float) -> void:
	if profile == "idle":
		return
	# 按住闸机
	if hold_left > 0.0:
		hold_left -= dt
		if hold_left <= 0.0:
			sim.release()
	_events(dt)
	_era_actions(dt)
	act_acc += act_rate() * dt
	while act_acc >= 1.0:
		act_acc -= 1.0
		_one_action()
	if buys():
		buy_acc += dt
		var every := 15.0 if profile == "average" else 4.0
		if buy_acc >= every:
			buy_acc = 0.0
			if profile == "average":
				_buy_cheapest()
			else:
				_buy_smart()


func _longest(qs: Array) -> int:
	var best := -1
	var n := 0
	for i in qs.size():
		if qs[i].size() > n:
			n = qs[i].size()
			best = i
	return best


func _one_action() -> void:
	var opts: Array = []
	var w := _longest(sim.window_q)
	var g := _longest(sim.gate_q)
	var d := _longest(sim.door_q) if sim.train_present and sim.train_anim >= 1.0 else -1
	if profile == "optimal":
		# 盯瓶颈：按各环节堆积的人数排序，最堵的先点
		var wq := 0
		for q in sim.window_q:
			wq += q.size()
		var gq := sim.count_by_state[StationSim.S_GATE_Q]
		var dq := sim.count_by_state[StationSim.S_DOOR_Q] + sim.count_by_state[StationSim.S_PLATFORM]
		var ranked := [[wq, "window"], [gq, "gate"], [dq * 2 if d >= 0 else -1, "door"]]
		ranked.sort_custom(func(a, b): return a[0] > b[0])
		for r in ranked:
			opts.append(r[1])
	if opts.is_empty():
		var r := rng.randf()
		opts = ["window", "gate", "door"] if r < 0.4 else (["gate", "door", "window"] if r < 0.7 else ["door", "window", "gate"])
	for o in opts:
		match o:
			"window":
				if w >= 0:
					sim.press(sim.window_pos(w))
					clicks += 1
					return
			"gate":
				if g >= 0 and hold_left <= 0.0:
					sim.press(sim.gate_pos(g))
					hold_left = 1.0
					clicks += 1
					return
			"door":
				if d >= 0:
					sim.press(sim.door_pos(d) + Vector2(0, -20))
					clicks += 1
					return


func _events(dt: float) -> void:
	_event("scalper", sim.scalper_active, dt, sim.scalper_pos, Vector2(5, 25) if profile != "optimal" else Vector2(2, 4), 0.7 if profile != "optimal" else 1.0)
	_event("child", sim.child_active, dt, sim.child_pos, Vector2(10, 35) if profile != "optimal" else Vector2(5, 10), 0.6 if profile != "optimal" else 1.0)
	if "luggage_active" in sim:
		_event("luggage", sim.luggage_active, dt, sim.luggage_pos, Vector2(4, 12) if profile != "optimal" else Vector2(1.5, 3), 0.9 if profile != "optimal" else 1.0)
	if "rush_active" in sim:
		_event("rush", sim.rush_active, dt, StationSim.RUSH_POS, Vector2(3, 10) if profile != "optimal" else Vector2(1, 2), 0.8 if profile != "optimal" else 1.0)
		_event("refund", not sim.refund_ids.is_empty(), dt, StationSim.REFUND_POS, Vector2(5, 20) if profile != "optimal" else Vector2(1, 3), 0.7 if profile != "optimal" else 1.0)


## 时代二 / 三的主动操作：加开临客、切换下一趟车的方向
func _era_actions(dt: float) -> void:
	if not ("calls_left" in sim) or GS.era() < 2:
		return
	era_acc += dt
	if era_acc < (1.0 if profile == "optimal" else 2.5):
		return
	era_acc = 0.0
	var opt := profile == "optimal"
	var plat: int = sim.platform_list.size() + sim.prio_list.size()
	var cap := GS.car_count() * GS.seats_per_car()
	if sim.can_call_train():
		var day_t := fmod(GS.year_time, Balance.SECONDS_PER_DAY)
		var thr := 0.3 if opt else 0.6
		var use := plat >= cap * thr
		if opt and day_t > 40.0 and plat > cap * 0.12:
			use = true   # 当天的次数别浪费
		if use and (opt or rng.randf() < 0.6):
			if sim.call_train():
				clicks += 1
	if GS.era() >= 3 and GS.level("smartscreen") <= 0 and not sim.train_present and sim.sched_next_in() < 6.0:
		var cyc := int(GS.train_clock / sim.train_cycle())
		if cyc != _dir_checked:
			_dir_checked = cyc
			var cnt := [0, 0]
			for id in sim.platform_list:
				cnt[sim.dir_of(id)] += 1
			for id in sim.prio_list:
				cnt[sim.dir_of(id)] += 1
			var better := 0 if cnt[0] >= cnt[1] else 1
			if sim.next_dir != better and (opt or rng.randf() < 0.5):
				sim.toggle_dir()
				clicks += 1


func _event(key: String, active: bool, dt: float, p: Vector2, delay: Vector2, chance: float) -> void:
	if not active:
		react.erase(key)
		return
	if not react.has(key):
		react[key] = rng.randf_range(delay.x, delay.y) if rng.randf() < chance else -1.0
	var t: float = react[key]
	if t < 0.0:
		return
	t -= dt
	react[key] = t
	if t <= 0.0:
		var cur := p
		if key == "scalper":
			cur = sim.scalper_pos
		elif key == "child":
			cur = sim.child_pos
		elif key == "luggage":
			cur = sim.luggage_pos
		elif key == "rush":
			cur = StationSim.RUSH_POS
		elif key == "refund":
			cur = StationSim.REFUND_POS
		sim.press(cur)
		react[key] = 0.4   # 需要多点几下的事件（行李）继续点


## 本时代的“质变升级”（介绍页里点名的），普通玩家也会优先买
const KEY_ORDER := {2: ["green", "hall2", "dispatch"], 3: ["phone", "machine", "online", "smartscreen"]}


func _buy_key() -> bool:
	for id in KEY_ORDER.get(GS.era(), []):
		if GS.level(id) > 0 and id != "machine" and id != "online":
			continue
		if GS.can_buy(id):
			GS.buy(id)
			return true
		if not GS.is_maxed(id) and GS.req_met(id) and GS.level(id) == 0:
			return false   # 第一个还没买的质变升级：攒钱
	return false


func _buy_cheapest() -> void:
	if GS.era() >= 2 and _buy_key():
		return
	var best := ""
	var c := INF
	for u in GS.UPGRADES:
		var id: String = u["id"]
		if GS.can_buy(id) and GS.cost(id) < c:
			c = GS.cost(id)
			best = id
	if best != "":
		GS.buy(best)


func _buy_smart() -> void:
	# 先买本时代的质变升级；再按“各环节每秒处理能力 vs 接下来的人流”找最短的板，买那一环里最便宜的升级；买不起就攒钱
	if GS.era() >= 2:
		for id in KEY_ORDER.get(GS.era(), []):
			if GS.level(id) == 0 and GS.req_met(id):
				if GS.can_buy(id):
					GS.buy(id)
					return
				if GS.cost(id) < GS.money * 3.0:
					return   # 快攒够了
	# 时代三：网上购票 / 取票机 / 磁卡闸机 / 加长编组是性价比最高的，买得起就买最便宜的那个
	if GS.era() >= 3:
		var best := ""
		for id in ["online", "machine", "magcard", "longplat", "smartscreen"]:
			if GS.can_buy(id) and (best == "" or GS.cost(id) < GS.cost(best)):
				best = id
		if best != "":
			GS.buy(best)
			return
	var day := mini(sim.day_index() + 1, Balance.DAYS_PER_YEAR - 1)
	var tot_w := 0.0
	for d in Balance.DAYS_PER_YEAR:
		tot_w += Balance.day_weight(d, GS.year)
	var need := GS.year_demand() * Balance.day_weight(day, GS.year) / tot_w / Balance.SECONDS_PER_DAY   # 人/秒
	var mc := GS.machine_count()
	var bk := GS.booked_share()
	var sell := (GS.window_count() - mc) * GS.clerk_rate() * (1.0 + bk) + mc * Balance.MACHINE_RATE
	var sh: Array = Balance.SPECIAL_SHARE[GS.era()]
	var slow_frac := float(sh[0]) + float(sh[1])
	var gate := GS.gate_count() * GS.gate_auto_rate()
	if GS.level("green") > 0:
		gate += GS.green_rate()
	else:
		gate /= 1.0 + slow_frac * (GS.special_gate_cost() - 1.0)
	var tpd := GS.trains_per_day() + GS.call_charges()
	var dwell := minf(Balance.TRAIN_DWELL, Balance.SECONDS_PER_DAY / tpd * Balance.MAX_DWELL_FRACTION) - 1.5
	var doors := GS.car_count() * Balance.DOORS_PER_CAR
	var board := minf(doors * GS.door_auto_rate() * dwell, GS.car_count() * GS.seats_per_car()) * tpd / Balance.SECONDS_PER_DAY
	if GS.era() >= 3:
		board *= 0.8   # 方向不对的车上不了，实际运力打折
	var stages := [[sell / need, ["clerk", "windows", "netsell", "machine", "online", "phone"]], [gate / need, ["autogate", "gates", "magcard", "green", "mother"]],
		[board / need, ["staff", "cars", "extra_train", "aircar", "longplat", "dispatch"]]]
	stages.sort_custom(func(x, y): return x[0] < y[0])
	if sim.count_by_state[StationSim.S_WAIT_OUT] > 20:
		for hid in ["hall", "hall2"]:
			if GS.can_buy(hid):
				GS.buy(hid)
				return
	if GS.era() >= 3 and sim.platform_list.size() > GS.platform_cap() * 0.8 and GS.can_buy("platform"):
		GS.buy("platform")
		return
	# 从最短的板开始：能买就买该环节最便宜的；买不起但快攒够了就等；差太远就先补下一环
	for stg in stages:
		var ids: Array = stg[1].filter(func(i): return GS.upgrade_unlocked(i) and GS.req_met(i) and not GS.is_maxed(i))
		if ids.is_empty():
			continue
		ids.sort_custom(func(a, b): return GS.cost(a) < GS.cost(b))
		if GS.can_buy(ids[0]):
			GS.buy(ids[0])
			return
		if GS.cost(ids[0]) <= GS.money * 2.5 and stg[0] < 1.3:
			return
	if stages[0][0] > 1.5:
		_buy_cheapest()   # 能力都够了，顺手买点别的（广播、乘警）


## 年终买天赋（如果有天赋树）
func buy_talents() -> void:
	if not GS.has_method("talent_can_buy"):
		return
	if profile == "idle" or profile == "clicker":
		return
	var order: Array = ["laozhan", "shoupiao", "jianpiao", "diaodu", "zhiyuan", "koubei", "chuxue", "banyun", "diaodu2", "laoxiang", "tielu", "wangluo"]
	var guard := 0
	while guard < 30:
		guard += 1
		var bought := false
		for id in order:
			if GS.talent_can_buy(id):
				GS.talent_buy(id)
				bought = true
				break
		if not bought:
			break
