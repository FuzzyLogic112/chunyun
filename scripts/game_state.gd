extends Node
## 全局状态（Autoload 名：GS）：经费、口碑、升级等级、年份、存档。

signal changed

const SAVE_PATH := "user://chunyun_save.json"
const SAVE_VERSION := 3
var save_path := SAVE_PATH
var recovered_save := false
signal save_failed

## 乡情天赋树（永久，跨年保留）。col/row 是天赋面板里的位置；req 里任意一个点亮即可解锁。
## cost = base × (当前等级 + 1)
const TALENTS: Array[Dictionary] = [
	{"id": "laozhan", "name": "老站长经验", "desc": "每年开春额外拨款 +80", "max": 3, "base": 3, "req": [], "col": 1, "row": 0, "icon": "home"},
	{"id": "shoupiao", "name": "窗口老手", "desc": "窗口自动出票 +12%", "max": 3, "base": 4, "req": ["laozhan"], "col": 0, "row": 1, "icon": "clerk"},
	{"id": "jianpiao", "name": "检票老手", "desc": "每个闸机自动放行 +0.4 人/秒", "max": 3, "base": 4, "req": ["laozhan"], "col": 2, "row": 1, "icon": "gates"},
	{"id": "koubei", "name": "群众口碑", "desc": "口碑损失 -20%，拨款 +10%", "max": 3, "base": 5, "req": ["shoupiao"], "col": 0, "row": 2, "icon": "rep"},
	{"id": "diaodu", "name": "调度经验", "desc": "每节车厢多载 10 人", "max": 3, "base": 6, "req": ["shoupiao", "jianpiao"], "col": 1, "row": 2, "icon": "cars"},
	{"id": "zhiyuan", "name": "青年志愿者", "desc": "每个车门自动上车 +0.4 人/秒", "max": 3, "base": 5, "req": ["jianpiao"], "col": 2, "row": 2, "icon": "staff"},
	{"id": "chuxue", "name": "除雪抢险队", "desc": "暴雪晚点时间 -25%", "max": 2, "base": 7, "req": ["diaodu"], "col": 1, "row": 3, "icon": "train"},
	{"id": "banyun", "name": "搬运小分队", "desc": "行李少点 1 下，清得更快", "max": 2, "base": 6, "req": ["zhiyuan"], "col": 2, "row": 3, "icon": "ticket"},
	# v0.4：和时代二、三有关的节点
	{"id": "diaodu2", "name": "调度能手", "desc": "时代二起：每天多 1 次手动加开临客", "max": 2, "base": 8, "req": ["koubei", "diaodu"], "col": 0, "row": 4, "icon": "extra_train"},
	{"id": "tielu", "name": "铁路联防", "desc": "黄牛团伙少 1 人，抓获奖励 +50%", "max": 1, "base": 9, "req": ["chuxue"], "col": 1, "row": 4, "icon": "police"},
	{"id": "laoxiang", "name": "老乡帮老乡", "desc": "老人、抱娃旅客在普通闸机少耗 25% 时间", "max": 2, "base": 8, "req": ["banyun"], "col": 2, "row": 4, "icon": "green"},
	{"id": "wangluo", "name": "网络老手", "desc": "时代三：抢票高峰 -20%，订票比例 +5%", "max": 2, "base": 10, "req": ["diaodu2", "tielu", "laoxiang"], "col": 1, "row": 5, "icon": "online"},
]

## 升级。cost = base × UPGRADE_COST_MULT × growth^level（指数增长）。era = 哪个时代解锁；req = 需要先买的升级
## v0.4：时代一 10 项 + 时代二 9 项 + 时代三 9 项。老时代的升级在新时代照样能买。
const UPGRADES: Array[Dictionary] = [
	{"id": "windows", "name": "增开售票窗口", "desc": "多开一个人工窗口", "base": 50.0, "growth": 1.9, "max": 6},
	{"id": "clerk", "name": "售票员熟练度", "desc": "窗口自动出票速度 +40%", "base": 30.0, "growth": 1.6, "max": 15},
	{"id": "gates", "name": "增开检票口", "desc": "多开一个检票闸机", "base": 100.0, "growth": 2.0, "max": 4},
	{"id": "autogate", "name": "自动检票闸机", "desc": "每个闸机自动放行 +1.2 人/秒", "base": 80.0, "growth": 1.85, "max": 12},
	{"id": "hall", "name": "扩建候车厅", "desc": "候车厅容量 +300 人", "base": 60.0, "growth": 1.7, "max": 10},
	{"id": "cars", "name": "加挂车厢", "desc": "每趟车多挂一节车厢", "base": 120.0, "growth": 1.75, "max": 8},
	{"id": "extra_train", "name": "增开临客", "desc": "每天多开一趟临时客车", "base": 300.0, "growth": 2.2, "max": 5},
	{"id": "staff", "name": "站务员", "desc": "每个车门自动上车 +0.8 人/秒", "base": 70.0, "growth": 1.7, "max": 12},
	{"id": "broadcast", "name": "广播引导", "desc": "旅客走路更快 +15%，走失儿童更醒目", "base": 40.0, "growth": 1.6, "max": 6},
	{"id": "police", "name": "便衣乘警", "desc": "黄牛出现更少，每级 25% 概率自动抓获", "base": 150.0, "growth": 2.0, "max": 4},
	# ---- 时代二 · 扩建 ----
	{"id": "hall2", "era": 2, "name": "新候车楼·二层", "desc": "", "base": 500.0, "growth": 1.0, "max": 1, "key": true},
	{"id": "green", "era": 2, "name": "绿色通道", "desc": "", "base": 360.0, "growth": 1.0, "max": 1, "key": true},
	{"id": "mother", "era": 2, "name": "母婴候车室", "desc": "", "base": 240.0, "growth": 1.8, "max": 3},
	{"id": "dispatch", "era": 2, "name": "临客调度台", "desc": "", "base": 300.0, "growth": 2.0, "max": 4, "key": true},
	{"id": "baggage", "era": 2, "name": "大件托运处", "desc": "", "base": 220.0, "growth": 1.9, "max": 3},
	{"id": "aircar", "era": 2, "name": "空调车厢", "desc": "", "base": 380.0, "growth": 1.85, "max": 4},
	{"id": "lianfang", "era": 2, "name": "车站联防队", "desc": "", "base": 280.0, "growth": 2.0, "max": 3},
	{"id": "netsell", "era": 2, "name": "计算机售票", "desc": "", "base": 260.0, "growth": 1.75, "max": 6},
	{"id": "xunren", "era": 2, "name": "广播寻人系统", "desc": "", "base": 200.0, "growth": 1.8, "max": 3},
	# ---- 时代三 · 电话与网络 ----
	{"id": "phone", "era": 3, "name": "电话订票", "desc": "", "base": 900.0, "growth": 2.0, "max": 2, "key": true},
	{"id": "online", "era": 3, "name": "网上购票", "desc": "", "base": 1500.0, "growth": 1.9, "max": 3, "req": "phone", "key": true},
	{"id": "machine", "era": 3, "name": "自助取票机", "desc": "", "base": 700.0, "growth": 1.6, "max": 7, "req": "phone", "key": true},
	{"id": "server", "era": 3, "name": "服务器扩容", "desc": "", "base": 800.0, "growth": 1.9, "max": 3},
	{"id": "houbu", "era": 3, "name": "候补购票", "desc": "", "base": 900.0, "growth": 2.0, "max": 3},
	{"id": "platform", "era": 3, "name": "站台扩建", "desc": "", "base": 1000.0, "growth": 1.9, "max": 3},
	{"id": "smartscreen", "era": 3, "name": "智能调度屏", "desc": "", "base": 1800.0, "growth": 1.0, "max": 1, "key": true},
	{"id": "magcard", "era": 3, "name": "磁卡检票闸机", "desc": "", "base": 900.0, "growth": 1.75, "max": 6},
	{"id": "longplat", "era": 3, "name": "加长编组", "desc": "", "base": 1600.0, "growth": 2.0, "max": 4},
]

## 每个时代引入的新机制（给“新时代新机制”介绍页用）：[图标, 标题, 说明]
const ERA_MECHANICS := {
	2: [
		["hall2", "新候车楼·二层", "可以盖二层候车楼：候车容量 +900，检票口上限 +2。二楼的人坐扶梯下来检票。"],
		["extra_train", "手动加开临客", "买“临客调度台”后，站台上点【加开临客】按钮，马上调一趟车进站——挑人最多的时候用。"],
		["police", "黄牛团伙", "黄牛成伙出现（2–3 人一起倒票），每个都要点到。"],
		["elder", "特殊旅客", "老人走得慢、抱娃的旅客检票慢还会哭闹扣口碑、民工大包占两个座。盖【绿色通道】让他们走专门的闸机、优先上车。"],
		["child", "走失儿童更多", "人越来越多，走散的孩子也更常见了。"],
	],
	3: [
		["phone", "电话 / 网上购票", "订好票的旅客到站只需取票。【自助取票机】把窗口换成机器，人工窗口只剩现场买票的人。"],
		["server", "抢票高峰", "每天 8:00 放票，系统繁忙：取票机停机、人潮提前涌来。连点【系统繁忙】气泡扩容恢复。"],
		["refund", "退改签", "一波人要退票改签，会堵在窗口。点【退改签】开专窗：票马上转卖给排队的人。"],
		["direction", "多车次 · 换乘", "列车分北上 / 南下两个方向，站台上的人只上对应方向的车。点站台上的【下一趟】切换方向；换乘旅客直接下到站台。"],
	],
}

var year := 1
var money := Balance.START_MONEY
var reputation := Balance.START_REP
var levels := {}                 # id -> int
var railings: Array = []         # [[x1,y1,x2,y2], ...]
var total_sent_home := 0         # 历年累计
var history: Array = []          # 每年结算摘要
var debug_speed_index := 0
var settings := {"master": 0.8, "music": 0.55, "sfx": 0.9, "upg_collapsed": false, "vibrate": true, "shake": 1.0}
var tutorial_done := false
var xiangqing := 0               # 乡情（永久货币）
var talents := {}                # id -> int

## 当年进行中的状态（存档时一并保存，支持年中退出）
var year_time := 0.0             # 本年已过秒数（×1 计）
var year_sent := 0
var year_spawned := 0
var year_children_found := 0
var train_clock := 0.0           # 列车时刻表时钟（暴雪时停走）
var year_stats := {}             # 年度数据：售票、发车、高峰人数等
var year_cancelled := 0          # 时代三：退票不走了的人（不算滞留，也不算要回家的人）
var era_seen := 1                # 已经看过哪个时代的过场（老存档读进来是 1，进时代二时会补放过场）


func _ready() -> void:
	for u in UPGRADES:
		levels[u["id"]] = 0
	for t in TALENTS:
		talents[t["id"]] = 0
	# 自测、跑分和截图都会重置进度。任何时候都不能读写玩家存档。
	for arg in OS.get_cmdline_user_args():
		if arg in ["--selftest", "--stress", "--tutorial-test", "--era-test", "--regression-test"] or arg.begins_with("--shot=") or arg.begins_with("--balance="):
			save_path = "user://chunyun_test_%d.json" % OS.get_process_id()
			return
	load_game()


func _exit_tree() -> void:
	if save_path != SAVE_PATH:
		for suffix in ["", ".bak", ".tmp"]:
			if FileAccess.file_exists(save_path + suffix):
				DirAccess.remove_absolute(save_path + suffix)


func mark_tutorial_done() -> void:
	tutorial_done = true


func stat_add(key: String, v := 1) -> void:
	year_stats[key] = int(year_stats.get(key, 0)) + v


func stat_get(key: String) -> int:
	return int(year_stats.get(key, 0))


func stat_max(key: String, v: int) -> void:
	if v > int(year_stats.get(key, 0)):
		year_stats[key] = v


# ---------- 乡情天赋 ----------
func get_talent(id: String) -> Dictionary:
	for t in TALENTS:
		if t["id"] == id:
			return t
	return {}


func tl(id: String) -> int:
	return int(talents.get(id, 0))


func talent_cost(id: String) -> int:
	var t := get_talent(id)
	return int(t["base"]) * (tl(id) + 1)


func talent_unlocked(id: String) -> bool:
	var req: Array = get_talent(id)["req"]
	if req.is_empty():
		return true
	for r in req:
		if tl(r) > 0:
			return true
	return false


func talent_maxed(id: String) -> bool:
	return tl(id) >= int(get_talent(id)["max"])


func talent_can_buy(id: String) -> bool:
	return talent_unlocked(id) and not talent_maxed(id) and xiangqing >= talent_cost(id)


func talent_buy(id: String) -> bool:
	if not talent_can_buy(id):
		return false
	xiangqing -= talent_cost(id)
	talents[id] = tl(id) + 1
	save_game()
	changed.emit()
	return true


# ---------- 升级 ----------
func get_upgrade(id: String) -> Dictionary:
	for u in UPGRADES:
		if u["id"] == id:
			return u
	return {}


## 卡片上的一句话说明（数值跟着 balance.gd 走）
func upgrade_desc(id: String) -> String:
	match id:
		"windows": return "多开一个人工窗口"
		"clerk": return "窗口自动出票速度 +%d%%" % int(Balance.CLERK_STEP * 100)
		"gates": return "多开一个检票闸机"
		"autogate": return "每个闸机自动放行 +%s 人/秒" % str(Balance.AUTOGATE_STEP)
		"hall": return "候车厅容量 +%d 人" % Balance.HALL_STEP
		"cars": return "每趟车多挂一节车厢"
		"extra_train": return "每天多开一趟临时客车"
		"staff": return "每个车门自动上车 +%s 人/秒" % str(Balance.STAFF_STEP)
		"broadcast": return "旅客走路更快 +%d%%，走失儿童更醒目" % int(Balance.BROADCAST_STEP * 100)
		"police": return "黄牛出现更少，每级 25% 概率自动抓获"
		"hall2": return "候车容量 +%d、检票口上限 +%d（二楼坐扶梯下来）" % [Balance.HALL2_CAP, Balance.HALL2_GATES]
		"green": return "老人、抱娃走专门闸机（%.1f 人/秒），上车优先" % Balance.GREEN_LANE_RATE
		"mother": return "抱娃旅客不再哭闹扣口碑；绿色通道 +%.1f 人/秒" % Balance.MOTHER_ROOM_GREEN
		"dispatch": return "每天可手动加开 1 趟临客（站台上的按钮）"
		"baggage": return "民工大包每级多 1/3 托运走，不再占两个座"
		"aircar": return "25G 空调车：每节车厢 +12 座"
		"lianfang": return "黄牛团伙少一人的概率 +33%，自动抓获 +15%"
		"netsell": return "窗口出票速度 +25%（电脑打票）"
		"xunren": return "走失儿童更好找；每级 30% 概率 10 秒后自动找到"
		"phone": return "到站前已订好票的旅客 +%d%%（只需取票）" % int(Balance.BOOK_PHONE_STEP * 100)
		"online": return "已订票旅客 +%d%%（需要先有电话订票）" % int(Balance.BOOK_ONLINE_STEP * 100)
		"machine": return "把一个人工窗口换成自助取票机（%.1f 张/秒，只给订好票的人）" % Balance.MACHINE_RATE
		"server": return "抢票高峰系统繁忙时间 -25%"
		"houbu": return "退改签潮每级 33% 自动开专窗、转卖退票"
		"platform": return "站台容量 +%d 人（不同方向的人都能站下）" % Balance.PLATFORM_STEP
		"smartscreen": return "每趟车自动开往站台上人多的方向"
		"magcard": return "每个闸机自动放行 +0.7 人/秒"
		"longplat": return "每趟车多挂一节，编组上限 +1"
	return str(get_upgrade(id).get("desc", ""))


## 悬停提示：现在 → 下一级的具体数值
func upgrade_tooltip(id: String) -> String:
	var u := get_upgrade(id)
	var now := ""
	var nxt := ""
	var l := level(id)
	match id:
		"windows":
			now = "%d 个窗口" % window_count()
			nxt = "%d 个窗口" % mini(window_count() + 1, Balance.MAX_WINDOWS)
		"clerk":
			now = "每窗 %.2f 张/秒" % clerk_rate()
			nxt = "每窗 %.2f 张/秒" % (clerk_rate() / (1.0 + Balance.CLERK_STEP * l) * (1.0 + Balance.CLERK_STEP * (l + 1)))
		"gates":
			now = "%d 个闸机" % gate_count()
			nxt = "%d 个闸机" % mini(gate_count() + 1, Balance.MAX_GATES)
		"autogate":
			now = "每闸 %.1f 人/秒" % gate_auto_rate()
			nxt = "每闸 %.1f 人/秒" % (gate_auto_rate() + Balance.AUTOGATE_STEP)
		"hall":
			now = "容量 %d 人" % hall_capacity()
			nxt = "容量 %d 人" % (hall_capacity() + Balance.HALL_STEP)
		"cars":
			now = "每趟 %d 节 / %d 座" % [car_count(), car_count() * seats_per_car()]
			nxt = "每趟 %d 节 / %d 座" % [mini(car_count() + 1, Balance.MAX_CARS), mini(car_count() + 1, Balance.MAX_CARS) * seats_per_car()]
		"extra_train":
			now = "每天 %d 趟" % trains_per_day()
			nxt = "每天 %d 趟" % (trains_per_day() + 1)
		"staff":
			now = "每门 %.1f 人/秒" % door_auto_rate()
			nxt = "每门 %.1f 人/秒" % (door_auto_rate() + Balance.STAFF_STEP)
		"broadcast":
			now = "步速 %d%%" % int(100 + 100 * Balance.BROADCAST_STEP * l)
			nxt = "步速 %d%%" % int(100 + 100 * Balance.BROADCAST_STEP * (l + 1))
		"police":
			now = "自动抓获 %d%%" % int(police_catch_chance() * 100)
			nxt = "自动抓获 %d%%" % int(police_catch_chance() * 100 + 25)
		"hall2":
			now = "容量 %d 人" % hall_capacity()
			nxt = "容量 %d 人" % (hall_capacity() + Balance.HALL2_CAP)
		"green":
			now = "老人/抱娃挤普通闸机"
			nxt = "绿色通道 %.1f 人/秒" % green_rate()
		"mother":
			now = "绿色通道 %.1f 人/秒" % green_rate()
			nxt = "绿色通道 %.1f 人/秒" % (green_rate() + Balance.MOTHER_ROOM_GREEN)
		"dispatch":
			now = "每天 %d 次" % call_charges()
			nxt = "每天 %d 次" % (call_charges() + 1)
		"baggage":
			now = "托运 %d%%" % int(bag_ship_chance() * 100)
			nxt = "托运 %d%%" % int(minf(1.0, bag_ship_chance() + 1.0 / 3.0) * 100)
		"aircar":
			now = "每节 %d 座" % seats_per_car()
			nxt = "每节 %d 座" % (seats_per_car() + 12)
		"lianfang":
			now = "团伙少一人 %d%%" % int(l * 33)
			nxt = "团伙少一人 %d%%" % int((l + 1) * 33)
		"netsell":
			now = "每窗 %.2f 张/秒" % clerk_rate()
			nxt = "每窗 %.2f 张/秒" % (clerk_rate() / (1.0 + 0.25 * l) * (1.0 + 0.25 * (l + 1)))
		"xunren":
			now = "自动找到 %d%%" % (l * 30)
			nxt = "自动找到 %d%%" % ((l + 1) * 30)
		"phone", "online":
			now = "已订票 %d%%" % int(booked_share() * 100)
			nxt = "已订票 %d%%" % int(minf(Balance.BOOK_MAX, booked_share() + (Balance.BOOK_PHONE_STEP if id == "phone" else Balance.BOOK_ONLINE_STEP)) * 100)
		"machine":
			now = "%d 台取票机 / %d 个人工窗口" % [machine_count(), window_count() - machine_count()]
			nxt = "%d 台取票机 / %d 个人工窗口" % [machine_count() + 1, window_count() - machine_count() - 1]
		"server":
			now = "系统繁忙 %d 秒" % int(rush_duration())
			nxt = "系统繁忙 %d 秒" % int(rush_duration() / (1.0 - 0.25 * l) * (1.0 - 0.25 * (l + 1)))
		"houbu":
			now = "自动转卖 %d%%" % int(refund_auto_chance() * 100)
			nxt = "自动转卖 %d%%" % int(minf(1.0, refund_auto_chance() + 0.33) * 100)
		"platform":
			now = "站台 %d 人" % platform_cap()
			nxt = "站台 %d 人" % (platform_cap() + Balance.PLATFORM_STEP)
		"smartscreen":
			now = "手动切换方向"
			nxt = "自动开往人多的方向"
		"magcard":
			now = "每闸 %.1f 人/秒" % gate_auto_rate()
			nxt = "每闸 %.1f 人/秒" % (gate_auto_rate() + 0.7)
		"longplat":
			now = "每趟 %d 节" % car_count()
			nxt = "每趟 %d 节" % (car_count() + 1)
	var s := "%s  Lv.%d / %d\n%s\n" % [u["name"], l, upgrade_max(id), upgrade_desc(id)]
	if is_maxed(id):
		return s + "现在：" + now + "（已满级）"
	if not req_met(id):
		return s + "需要先买：%s" % get_upgrade(str(u["req"]))["name"]
	return s + "现在：%s\n升级后：%s\n花费：¥ %s" % [now, nxt, Fmt.num(cost(id))]


func level(id: String) -> int:
	return int(levels.get(id, 0))


func cost(id: String) -> float:
	var u := get_upgrade(id)
	return floorf(float(u["base"]) * Balance.UPGRADE_COST_MULT * Balance.ERA_COST_MULT[int(u.get("era", 1))] * pow(float(u["growth"]), level(id)))


## 有的上限会变：盖了二层候车楼，检票口能多开 2 个；取票机最多换到只剩 1 个人工窗口
func upgrade_max(id: String) -> int:
	var m := int(get_upgrade(id)["max"])
	match id:
		"gates": m += Balance.HALL2_GATES * level("hall2")
		"machine": m = mini(m, window_count() - 1)
	return m


func is_maxed(id: String) -> bool:
	return level(id) >= upgrade_max(id)


## 这项升级在当前时代能不能看到
func upgrade_unlocked(id: String) -> bool:
	return int(get_upgrade(id).get("era", 1)) <= era()


func req_met(id: String) -> bool:
	var r := str(get_upgrade(id).get("req", ""))
	return r == "" or level(r) > 0


func can_buy(id: String) -> bool:
	return upgrade_unlocked(id) and req_met(id) and not is_maxed(id) and money >= cost(id)


func buy(id: String) -> bool:
	if not can_buy(id):
		return false
	money -= cost(id)
	levels[id] = level(id) + 1
	changed.emit()
	return true


# ---------- 派生数值 ----------
func window_count() -> int:
	return mini(Balance.BASE_WINDOWS + level("windows"), Balance.MAX_WINDOWS)

func clerk_rate() -> float:
	return Balance.CLERK_RATE * (1.0 + Balance.CLERK_STEP * level("clerk")) * (1.0 + 0.12 * tl("shoupiao")) * (1.0 + 0.25 * level("netsell"))

func gate_count() -> int:
	return mini(Balance.BASE_GATES + level("gates"), Balance.MAX_GATES + Balance.HALL2_GATES * level("hall2"))

func gate_auto_rate() -> float:
	return Balance.GATE_BASE_AUTO + Balance.AUTOGATE_STEP * level("autogate") + 0.4 * tl("jianpiao") + 0.7 * level("magcard")

func hall_capacity() -> int:
	return floor1_capacity() + Balance.HALL2_CAP * level("hall2")

## 一楼（看得见的）候车容量；二层候车楼的人不画出来
func floor1_capacity() -> int:
	return Balance.BASE_HALL_CAP + Balance.HALL_STEP * level("hall")

func car_count() -> int:
	return mini(Balance.BASE_CARS + level("cars") + level("longplat"), Balance.MAX_CARS + level("longplat"))

func trains_per_day() -> int:
	return Balance.BASE_TRAINS_PER_DAY + level("extra_train")

func door_auto_rate() -> float:
	return Balance.DOOR_BASE_AUTO + Balance.STAFF_STEP * level("staff") + 0.4 * tl("zhiyuan")

func seats_per_car() -> int:
	return Balance.SEATS_PER_CAR + 10 * tl("diaodu") + 12 * level("aircar")

# ---------- 时代二 / 三 ----------
func era() -> int:
	return Balance.era_of(year)

func green_rate() -> float:
	return Balance.GREEN_LANE_RATE + Balance.MOTHER_ROOM_GREEN * level("mother")

func call_charges() -> int:
	if level("dispatch") <= 0:
		return 0
	return level("dispatch") + tl("diaodu2")

func bag_ship_chance() -> float:
	return minf(1.0, level("baggage") / 3.0)

func special_gate_cost() -> float:
	return 1.0 + (Balance.SLOW_GATE_COST - 1.0) * (1.0 - 0.25 * tl("laoxiang"))

func gang_range() -> Vector2i:
	var g: Array = Balance.GANG_SIZE[era()]
	return Vector2i(maxi(1, int(g[0]) - tl("tielu")), maxi(1, int(g[1]) - tl("tielu")))

func booked_share() -> float:
	if era() < 3:
		return 0.0
	var b := Balance.BOOK_PHONE_STEP * level("phone") + Balance.BOOK_ONLINE_STEP * level("online")
	if b > 0.0:
		b += 0.05 * tl("wangluo")
	return minf(Balance.BOOK_MAX, b)

func machine_count() -> int:
	return clampi(level("machine"), 0, window_count() - 1)

func rush_duration() -> float:
	return Balance.RUSH_DURATION * (1.0 - 0.25 * level("server")) * (1.0 - 0.2 * tl("wangluo"))

func refund_auto_chance() -> float:
	return minf(1.0, 0.33 * level("houbu"))

func platform_cap() -> int:
	return Balance.PLATFORM_CAP + Balance.PLATFORM_STEP * level("platform")

func snow_duration() -> float:
	return Balance.SNOW_DURATION * (1.0 - 0.25 * tl("chuxue"))

func luggage_clicks() -> int:
	return maxi(1, Balance.LUGGAGE_CLICKS - tl("banyun"))

func luggage_auto_time() -> float:
	return Balance.LUGGAGE_AUTO_CLEAR * (1.0 - 0.3 * tl("banyun"))

func walk_speed() -> float:
	return Balance.WALK_SPEED * (1.0 + Balance.BROADCAST_STEP * level("broadcast"))

func police_catch_chance() -> float:
	return minf(1.0, 0.25 * level("police") + 0.15 * level("lianfang"))

func year_demand() -> int:
	return Balance.demand_for(year)

func era_name() -> String:
	return "时代%s · %s" % [Balance.ERA_NUM[era()], Balance.ERA_NAMES[era()]]


# ---------- 经费 / 口碑 ----------
func add_money(v: float) -> void:
	money += v

func add_rep(v: float) -> void:
	if v < 0.0:
		v *= 1.0 - 0.2 * tl("koubei")
	reputation = clampf(reputation + v, 0.0, 100.0)


# ---------- 年度 ----------
## 年份只在领取拨款时才推进。最后一条是本年，说明已经入账，仍在结算页。
func pending_settlement() -> Dictionary:
	if not history.is_empty() and history.back() is Dictionary:
		var last: Dictionary = history.back()
		if int(last.get("year", 0)) == year and last.has_all(["sent", "demand", "stranded", "grant", "cards", "reputation"]):
			return last
	return {}


## 结算本年，返回摘要；不会推进年份（由“迎接下一年”按钮调用 start_next_year）
func settle_year(stranded: int, story_cards: Array) -> Dictionary:
	var pending := pending_settlement()
	if not pending.is_empty():
		return pending
	var demand := year_demand()
	var ratio := float(stranded) / maxf(1.0, float(demand - year_cancelled))
	add_rep(-30.0 * ratio + (5.0 if ratio < 0.05 else 0.0))
	var grant := floorf(Balance.BASE_GRANT * year * (reputation / 60.0) * (1.0 + 0.1 * tl("koubei")))
	var xq := int(round(float(year_sent) / Balance.XQ_PER_SENT * (0.5 + reputation / 100.0)))
	xiangqing += xq
	var summary := {
		"year": year, "demand": demand, "sent": year_sent, "stranded": stranded,
		"reputation": reputation, "grant": grant, "cards": story_cards,
		"xiangqing": xq, "stats": year_stats.duplicate(), "cancelled": year_cancelled, "era": era(),
	}
	history.append(summary)
	total_sent_home += year_sent
	return summary


## 返回 true = 这一年进入了新时代（由 main 放过场动画）
func start_next_year(grant: float) -> bool:
	money += grant + 80.0 * tl("laozhan")
	var old_era := era()
	year += 1
	var new_era := era() > old_era
	if new_era:
		money += Balance.ERA_BONUS[era()]
	year_time = 0.0
	train_clock = 0.0
	year_stats = {}
	year_sent = 0
	year_spawned = 0
	year_children_found = 0
	year_cancelled = 0
	save_game()
	changed.emit()
	return new_era


## 送达率：送回家 / (要回家的人 − 退票不走了的人)
static func sent_pct(s: Dictionary) -> float:
	return 100.0 * float(s["sent"]) / maxf(1.0, float(s["demand"]) - float(s.get("cancelled", 0)))


func reset_all() -> void:
	year = 1
	money = Balance.START_MONEY
	reputation = Balance.START_REP
	for u in UPGRADES:
		levels[u["id"]] = 0
	railings.clear()
	total_sent_home = 0
	history.clear()
	xiangqing = 0
	for t in TALENTS:
		talents[t["id"]] = 0
	train_clock = 0.0
	year_stats = {}
	year_time = 0.0
	year_sent = 0
	year_spawned = 0
	year_children_found = 0
	year_cancelled = 0
	era_seen = 1
	save_game()
	changed.emit()


# ---------- 存档（本地 JSON） ----------
func save_game() -> void:
	var data := {
		"version": SAVE_VERSION, "year": year, "money": money, "reputation": reputation,
		"levels": levels, "railings": railings, "total_sent_home": total_sent_home,
		"history": history, "year_time": year_time, "year_sent": year_sent,
		"year_spawned": year_spawned, "year_children_found": year_children_found,
		"debug_speed_index": debug_speed_index, "settings": settings,
		"tutorial_done": tutorial_done, "xiangqing": xiangqing, "talents": talents,
		"train_clock": train_clock, "year_stats": year_stats,
		"year_cancelled": year_cancelled, "era_seen": era_seen,
	}
	var temp := save_path + ".tmp"
	var f := FileAccess.open(temp, FileAccess.WRITE)
	if f == null:
		push_warning("存档失败：%s" % FileAccess.get_open_error())
		save_failed.emit()
		return
	f.store_string(JSON.stringify(data, "\t"))
	f.flush()
	var err := f.get_error()
	f.close()
	# 只有完整写入后才替换主存档。若本次从备份恢复，不能用坏档覆盖备份。
	if err == OK and not recovered_save and FileAccess.file_exists(save_path):
		err = DirAccess.rename_absolute(save_path, save_path + ".bak")
	if err == OK:
		err = DirAccess.rename_absolute(temp, save_path)
	if err != OK:
		push_warning("存档写入失败：%s" % error_string(err))
		save_failed.emit()
		return
	recovered_save = false


func _read_save(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var json := JSON.new()
	var err := json.parse(f.get_as_text())
	f.close()
	if err != OK:
		return {}
	var parsed = json.data
	if not parsed is Dictionary or not parsed.has("year"):
		return {}
	for key in ["year", "money", "reputation", "year_sent", "year_cancelled", "year_spawned",
			"year_time", "year_children_found", "total_sent_home", "train_clock", "xiangqing",
			"era_seen", "debug_speed_index"]:
		if parsed.has(key) and typeof(parsed[key]) not in [TYPE_FLOAT, TYPE_INT]:
			return {}
	if parsed.year < 1:
		return {}
	for key in ["levels", "settings", "talents", "year_stats"]:
		if not parsed.get(key, {}) is Dictionary:
			return {}
	for key in ["history", "railings"]:
		if not parsed.get(key, []) is Array:
			return {}
	for rail in parsed.get("railings", []):
		if not rail is Array or rail.size() != 4:
			return {}
		for coord in rail:
			if typeof(coord) not in [TYPE_FLOAT, TYPE_INT]:
				return {}
	for group in ["levels", "talents", "year_stats"]:
		for value in parsed.get(group, {}).values():
			if typeof(value) not in [TYPE_FLOAT, TYPE_INT]:
				return {}
	var st: Dictionary = parsed.get("settings", {})
	for key in ["master", "music", "sfx", "shake"]:
		if st.has(key) and typeof(st[key]) not in [TYPE_FLOAT, TYPE_INT]:
			return {}
	for key in ["upg_collapsed", "vibrate"]:
		if st.has(key) and not st[key] is bool:
			return {}
	if not parsed.get("tutorial_done", false) is bool:
		return {}
	var records: Array = parsed.get("history", [])
	if not records.is_empty():
		var last = records.back()
		if not last is Dictionary or not last.get("cards", []) is Array or not last.get("stats", {}) is Dictionary:
			return {}
		for key in ["year", "sent", "demand", "stranded", "grant", "reputation", "xiangqing", "cancelled", "era"]:
			if last.has(key) and typeof(last[key]) not in [TYPE_FLOAT, TYPE_INT]:
				return {}
		for value in last.get("stats", {}).values():
			if typeof(value) not in [TYPE_FLOAT, TYPE_INT]:
				return {}
	return parsed


func load_game() -> void:
	var d := _read_save(save_path)
	recovered_save = d.is_empty() and FileAccess.file_exists(save_path + ".bak")
	if recovered_save:
		d = _read_save(save_path + ".bak")
	if d.is_empty():
		if FileAccess.file_exists(save_path) or recovered_save:
			push_warning("无法读取存档")
		recovered_save = false
		return
	year = int(d.get("year", 1))
	money = float(d.get("money", Balance.START_MONEY))
	reputation = float(d.get("reputation", Balance.START_REP))
	var lv: Dictionary = d.get("levels", {})
	for k in lv.keys():
		if levels.has(k):
			levels[k] = clampi(int(lv[k]), 0, int(get_upgrade(k)["max"]))
	railings = d.get("railings", [])
	total_sent_home = int(d.get("total_sent_home", 0))
	history = d.get("history", [])
	year_time = float(d.get("year_time", 0.0))
	year_sent = int(d.get("year_sent", 0))
	year_spawned = int(d.get("year_spawned", 0))
	year_children_found = int(d.get("year_children_found", 0))
	var st: Dictionary = d.get("settings", {})
	for k in st.keys():
		settings[k] = st[k]
	tutorial_done = bool(d.get("tutorial_done", false))
	xiangqing = int(d.get("xiangqing", 0))
	var tdict: Dictionary = d.get("talents", {})
	for k in tdict.keys():
		if talents.has(k):
			talents[k] = clampi(int(tdict[k]), 0, int(get_talent(k)["max"]))
	train_clock = float(d.get("train_clock", year_time))
	year_stats = d.get("year_stats", {})
	# v3（v0.4）新增；v1/v2 老存档没有这些字段：退票数 0，过场从时代一算起（年份已在时代二/三的会补放过场）
	year_cancelled = int(d.get("year_cancelled", 0))
	era_seen = clampi(int(d.get("era_seen", 1)), 1, Balance.MAX_ERA)
	debug_speed_index = clampi(int(d.get("debug_speed_index", 0)), 0, Balance.DEBUG_SPEEDS.size() - 1)
