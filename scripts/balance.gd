class_name Balance
extends RefCounted
## 所有可调数值集中在这里，方便调平衡。时间单位：×1 倍速下的现实秒。

# ---------- 时间 ----------
const DAYS_PER_YEAR := 15            # 腊月十五 → 除夕
const SECONDS_PER_DAY := 60.0        # 15 天 × 60 秒 = 15 分钟一年
const DAY_NAMES: PackedStringArray = [
	"腊月十五", "腊月十六", "腊月十七", "腊月十八", "腊月十九",
	"腊月二十", "腊月廿一", "腊月廿二", "腊月廿三·小年", "腊月廿四",
	"腊月廿五", "腊月廿六", "腊月廿七", "腊月廿八", "除夕",
]
const DEBUG_SPEEDS: Array[float] = [1.0, 2.0, 5.0, 10.0]

# ---------- 人流 ----------
const BASE_DEMAND := 3000            # 第一年总旅客数
const DEMAND_GROWTH := 1.2           # 第 9 年以后每年 ×1.2
## v0.4：9 年人流表（v0.3 是每年 ×1.45，第 6 年就到 1.9 万人，车站物理上排不过来）。
## 每个时代内涨得快（×1.25 左右），跨时代时涨得少一点，让新时代的升级有机会把局面扳回来。
const DEMAND_BY_YEAR: Array[int] = [0, 3300, 5500, 7300, 6500, 7000, 7300, 9300, 9300, 9300]
const ARRIVAL_CUTOFF := 15.0         # 除夕最后 15 秒不再有新旅客到站（来了也赶不上车）

static func demand_for(year: int) -> int:
	if year < DEMAND_BY_YEAR.size():
		return DEMAND_BY_YEAR[year]
	return int(round(DEMAND_BY_YEAR[DEMAND_BY_YEAR.size() - 1] * pow(DEMAND_GROWTH, year - DEMAND_BY_YEAR.size() + 1)))
const MAX_AGENTS := 2400             # 同屏渲染上限（MultiMesh 实例数）；超出的在“站外排队”
const WALK_SPEED := 42.0             # 像素/秒

## 每天人流权重：前期稀疏，廿五后暴涨，最后三天高峰。
## v0.4：高峰尖度按“时代内第几年”涨（每个时代最后一年最尖），进新时代回落一截，再整体随时代略涨。
const PEAK_SLOPE := 1.0
const PEAK_SLOPE_IN_ERA: Array[float] = [0.0, 0.75, 0.45, 0.25]   # 时代内每年高峰变尖多少（时代一涨得最猛）
const PEAK_SLOPE_PER_ERA := 0.25     # 每个时代整体
static func day_weight(d: int, year := 1) -> float:
	if d < 10:
		return 1.0 + d * 0.15
	var slope := PEAK_SLOPE + PEAK_SLOPE_IN_ERA[era_of(year)] * (year_in_era(year) - 1) + PEAK_SLOPE_PER_ERA * (era_of(year) - 1)
	return 3.0 + (d - 10) * slope


# ---------- 时代（v0.4） ----------
const YEARS_PER_ERA := 3
const MAX_ERA := 3
const ERA_NAMES: PackedStringArray = ["", "绿皮车", "扩建", "电话与网络"]
const ERA_NUM: PackedStringArray = ["", "一", "二", "三"]
const ERA_PERIOD: PackedStringArray = ["", "1990 年代", "2000 年代", "2010 年前后"]
## 进入新时代时一次性的“翻新拨款”（经费），让玩家买得起本时代的质变升级
const ERA_BONUS: Array[float] = [0.0, 0.0, 1900.0, 1400.0]
## 各时代新升级的价格倍率（乘在 UPGRADE_COST_MULT 上）
const ERA_COST_MULT: Array[float] = [1.0, 1.0, 1.5, 1.4]

static func era_of(year: int) -> int:
	return clampi(1 + (year - 1) / YEARS_PER_ERA, 1, MAX_ERA)

## 时代内第几年（1..3）；第 10 年以后仍算时代三，继续往上数
static func year_in_era(year: int) -> int:
	return year - (era_of(year) - 1) * YEARS_PER_ERA

static func era_first_year(era: int) -> int:
	return (era - 1) * YEARS_PER_ERA + 1


# ---------- 特殊旅客（时代二起） ----------
## 每个时代：[老人, 抱娃, 民工大包] 占比
const SPECIAL_SHARE := [[0.0, 0.0, 0.0], [0.0, 0.0, 0.0], [0.10, 0.08, 0.14], [0.11, 0.08, 0.10]]
const ELDER_SPEED := 0.55            # 老人走路速度倍率
const SLOW_GATE_COST := 2.0          # 老人 / 抱娃在普通闸机检票要花 2 份时间
const BIG_BAG_SEATS := 2             # 民工大包：占 2 个座位、候车厅占 2 个位置
const BABY_REP_DRAIN := 0.0012       # 没有母婴候车室时，每个在排队的抱娃旅客每秒口碑 -
const GREEN_LANE_RATE := 2.2         # 绿色通道（人/秒），只走老人和抱娃，上车优先
const MOTHER_ROOM_GREEN := 0.8       # 母婴候车室每级：绿色通道 +人/秒
const HALL2_CAP := 900               # 新候车楼二层：候车容量 +900（二楼的人不显示，坐扶梯下来检票）
const HALL2_GATES := 2               # 新候车楼：检票口上限 +2
const CHILD_ERA_MULT: Array[float] = [1.0, 1.0, 0.55, 0.75]   # 走失儿童出现间隔倍率（时代二最常见）
const GANG_SIZE := [[1, 1], [1, 1], [2, 3], [2, 2]]          # 黄牛团伙人数（最少, 最多）
const CALL_TRAIN_DWELL := 12.0       # 手动加开的临客停靠时间（这期间正点车时刻表暂停，之后在空档里补回）
const CALL_MIN_GAP := 1.0            # 正点车马上就到（不到 1 秒）时不能叫
const FLOOR1_CAP_WITH_HALL2 := 450   # 盖了二层以后，一楼最多坐多少人，再多的上二楼

# ---------- 电话与网络（时代三） ----------
const BOOK_PHONE_STEP := 0.15        # 电话订票：每级 +15% 旅客到站前已订好票
const BOOK_ONLINE_STEP := 0.2        # 网上购票：每级 +20%
const BOOK_MAX := 0.85
const PICKUP_COST := 0.5             # 订好票的人在人工窗口取票，只占半张票的时间
const MACHINE_RATE := 6.0            # 每个自助取票机位（两台机器）每秒出票
const RUSH_HOUR := 8.0               # 每天 8:00 放票，抢票高峰
const RUSH_DURATION := 18.0          # 系统繁忙持续秒数（取票机停机、网上订不到票、人潮提前涌来）
const RUSH_TAPS := 5                 # 点几下“扩容”立刻恢复
const RUSH_PULL_RATE := 9.0          # 抢票高峰期间，每秒多涌来的人（从后面几天提前过来）
const REFUND_INTERVAL := Vector2(75.0, 125.0)
const REFUND_SHARE := 0.05           # 一波退改签：候车的人里约 5%
const TRANSFER_SHARE := 0.08         # 换乘旅客占全年要回家的人的比例（随列车下到站台，不用买票）
const PLATFORM_STEP := 300           # 站台扩建：每级 +300 人

# ---------- 售票 ----------
const BASE_WINDOWS := 2
const MAX_WINDOWS := 8
const CLERK_RATE := 0.62              # 每个窗口自动售票（张/秒）
const CLICK_TICKETS := 2             # 点一下窗口出几张票
const CLERK_STEP := 0.3              # 售票员熟练度：每级 +30%

# ---------- 候车 / 检票 ----------
const BASE_HALL_CAP := 500
const BASE_GATES := 2
const MAX_GATES := 6
const GATE_BASE_AUTO := 0.58          # 老检票员自动放行（人/秒/闸）
const GATE_HOLD_RATE := 4.5          # 长按闸机放行速度（人/秒）
const PLATFORM_CAP := 700
const AUTOGATE_STEP := 0.9           # 自动检票闸机：每级 +人/秒/闸
const HALL_STEP := 300               # 扩建候车厅：每级 +人

# ---------- 列车 ----------
const BASE_TRAINS_PER_DAY := 3
const BASE_CARS := 4
const MAX_CARS := 12
const SEATS_PER_CAR := 70            # 含站票
const DOORS_PER_CAR := 2
const TRAIN_DWELL := 12.0            # 每趟车停靠时间（含 1.5 秒进站动画）；v0.4 从 14 降到 12，给手动临客留出空档
const MAX_DWELL_FRACTION := 0.75     # 车次很密时，停靠最多占车次间隔的比例（留时间给进出站）
const DOOR_BASE_AUTO := 0.65          # 列车员自动上车（人/秒/门）
const DOOR_CLICK := 2                # 点一下车门塞进几个人
const STAFF_STEP := 0.6              # 站务员：每级 每门 +人/秒
const BROADCAST_STEP := 0.15         # 广播引导：每级走路 +15%

# ---------- 经济 ----------
const MONEY_PER_TICKET := 0.6
const MONEY_PER_BOARD := 1.4
const UPGRADE_COST_MULT := 3.0       # 所有升级价格整体倍率（调难度最省事的旋钮）
const START_MONEY := 90.0
const START_REP := 60.0
const BASE_GRANT := 300.0            # 年度拨款基数 × 年份 × 口碑/60
const RAILING_COST := 10.0
const MAX_RAILINGS := 12
const RAILING_MAX_LEN := 180.0
const LANE_BONUS := 0.05             # 每段“被当成排队通道”的护栏：对应窗口售票 +5%
const LANE_BONUS_MAX := 0.30
const XQ_PER_SENT := 250.0           # 乡情：每送回家 250 人 ×(0.5+口碑/100) 得 1 点

# ---------- 事件 ----------
const SCALPER_INTERVAL := Vector2(55.0, 110.0)
const SCALPER_DURATION := 30.0
const CHILD_INTERVAL := Vector2(80.0, 150.0)
const CHILD_DURATION := 40.0

# 大件行李：堵住一个检票口，点几下搬开；没人管的话一段时间后站务员搬走
const LUGGAGE_INTERVAL := Vector2(100.0, 170.0)
const LUGGAGE_CLICKS := 3
const LUGGAGE_AUTO_CLEAR := 28.0

# 暴雪晚点：一段时间内没有列车进站（时刻表停走），候车厅和站台会积压
const SNOW_FROM_YEAR := 2            # 第几年开始出现
const SNOW_DURATION := 50.0
## 每年暴雪次数
static func snow_count(year: int) -> int:
	if year < SNOW_FROM_YEAR:
		return 0
	return 1 if year < 3 else 2
