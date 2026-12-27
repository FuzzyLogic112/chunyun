# 《春运》（Godot 4 / GDScript）

[![Release](https://img.shields.io/github/v/release/FuzzyLogic112/chunyun?label=Release&color=C83E2B)](https://github.com/FuzzyLogic112/chunyun/releases/latest)
[![Godot 4.3](https://img.shields.io/badge/Godot-4.3-478CBF?logo=godotengine&logoColor=white)](https://godotengine.org/)
[![Platform](https://img.shields.io/badge/Platform-Windows%20%7C%20Android-2E8555)](https://github.com/FuzzyLogic112/chunyun/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-E3B341)](LICENSE)

![《春运》Chunyun 游戏封面](screenshots/cover.png)

> **直接下载安装包（免装 Godot）**：前往 [GitHub Releases 最新版本](https://github.com/FuzzyLogic112/chunyun/releases/latest) 下载 Windows 单文件版 `chunyun-windows.exe` 或安卓手机安装包 `chunyun-android.apk`。

你是一座县城火车站的站长，要在除夕前把想回家的人送上车。一年循环 腊月十五 → 除夕（×1 倍速约 15 分钟），年终结算后进入下一年。
**三个时代、9 年**：第 1–3 年 **时代一「绿皮车」**（1990 年代）→ 第 4–6 年 **时代二「扩建」**（2000 年代）→ 第 7–9 年 **时代三「电话与网络」**（2010 年前后），每个时代车站翻新一次、带来新玩法。
当前版本 **v0.4**（2026-12-25）：时代二、三（二层候车楼、手动加开临客、黄牛团伙、特殊旅客 + 绿色通道 / 母婴候车室；电话 / 网上订票、自助取票机、抢票高峰、退改签、北上 / 南下多车次 + 换乘），时代过场动画，9 年重新平衡，乡情天赋 +4。改动明细见 `CHANGELOG.md`。

<p align="center">
  <img src="screenshots/era2_portrait.png" width="260" alt="时代二·扩建（竖屏）">
  <img src="screenshots/era3_portrait.png" width="260" alt="时代三·电话与网络（竖屏）">
  <img src="screenshots/era_transition.png" width="260" alt="时代过场标题卡">
</p>
<p align="center"><img src="screenshots/landscape.png" width="620" alt="横屏游戏画面（时代三）"></p>
<p align="center">
  <img src="screenshots/portrait.png" width="200" alt="时代一·绿皮车">
  <img src="screenshots/era_intro.png" width="200" alt="新时代新机制介绍页">
  <img src="screenshots/juice.png" width="200" alt="点击特效">
</p>

代码 MIT 许可（`LICENSE`），第三方字体 / 音频 / 插件的来源与许可见 `CREDITS.md`。

## 一、怎么打开和运行

1. 安装 Godot **4.3 或更新的 4.x**（标准版即可，不需要 .NET 版）：https://godotengine.org/download
2. 打开 Godot → “导入” → 选本文件夹里的 `project.godot` → “导入并编辑”。
3. 第一次打开会自动导入字体、图标和音频（几秒钟）。从 GitHub 新克隆的仓库没有 `.godot/` 缓存，第一次导入时控制台可能报一两行 “Cannot open file …fontdata”，导入完成后就不会再出现。按 **F5**（或右上角 ▶）运行。
4. 想看横屏：编辑器里 “项目 → 项目设置 → 显示 → 窗口” 把测试窗口改成 1280×720，或运行后直接拉宽窗口，界面会自动切换成横屏布局。
5. 不想装 Godot：Windows 直接运行发布页里的 `chunyun-windows.exe`（64 位，单文件）；安卓手机装 `chunyun-android.apk`（见第九节“安装 APK”）。

已在 Godot 4.3（Linux arm64，headless + 软件渲染）上验证（v0.4 重新跑过）：从干净解压的仓库导入无报错、脚本无报错、`--era-test` 一口气打完 9 年三个时代（每个时代的新机制都真的触发、过场能走完、存档往返）、新手教程能从头走到尾、9 年 × 4 种玩家画像的平衡模拟、老存档兼容、截图检查过时代二 / 三竖屏、横屏、过场标题卡和介绍页。

## 二、第一次玩

第一年开局会出现**新手教程**（6 步，可随时“跳过教程”，只出现一次；⚙ 设置里可以“重看新手教程”）：
① 点【售票1】卖票 → ② 点住【检票1】放人进站台 → ③ 列车进站后点车门塞人（教学期间这趟车会等你）→ ④ 买第一个升级 → 完成。
金色箭头和光圈会指向要点的地方。

## 三、操作

| 操作 | 鼠标 / 触屏 | 说明 |
|---|---|---|
| 售票 | 点 **售票亭**（红底金字“售票 N”） | 每点一下出 2 张票（飘出 +¥ 和纸片）；窗口自己也会慢慢出票 |
| 检票 | 点或**按住** **检票闸机**（搪瓷蓝牌“检票 N”） | 按住时快速放行（“滴”声）；站台满（700 人）时放不进去 |
| 上车 | 列车进站后点绿皮车的 **车门**（门上方黄灯闪 = 有人在排） | 每点一下塞进 2 人；列车员也会自动上人。列车进站时有汽笛和轻微震屏 |
| 护栏 | 升级面板右上角“护栏”按钮（或键盘 R），在广场/候车厅里**拖动**画一段 | 每段 10 经费，最多 12 段。**护栏会改道排队**：每段护栏归给离它最近的窗口/闸机，队伍顺着护栏两侧排成蛇形通道（地上有金色箭头指向窗口），行人会绕过护栏端头走，不再穿栏；每段被当作通道的护栏让对应窗口/闸机 +5%（最多 +30%）。“撤销”拆掉最后一段 |
| 抓黄牛 | 点戴墨镜、拿一把车票、头顶“黄牛！”的人（红圈是倒计时） | 黄牛在时售票变慢、口碑下降；30 秒内抓到有奖励 |
| 找孩子 | 在人群里找头顶“妈妈？”、星星绕圈的小孩 | 40 秒内找到：口碑 +5、经费奖励 |
| **大件行李** | 检票口前出现红白蓝条纹的大蛇皮袋，点 3 下搬开 | 堵住的那个闸机完全不放人；没人管的话约 28 秒后站务员才挪开（口碑 -1）|
| **暴雪晚点** | 无需操作（满屏飘雪，顶部显示停运倒计时） | 第 2 年起出现（第 2 年 1 次、之后每年 2 次），约 50 秒内列车时刻表停走、不再进站，人群在候车厅/站台积压，考验候车厅容量 |
| 升级 | 点升级卡片右侧的价格按钮；鼠标悬停卡片看“现在 → 升级后”的具体数值 | 10 项，成本指数增长；买得起的卡片金边 +“可升级” |
| 收起升级面板 | 面板左上角的箭头按钮 | 竖屏收成底部一条，车站放大到几乎全屏；横屏收成右侧窄条 |
| 乡情天赋 | 结算页“乡情天赋”按钮，或 ⚙ 设置 → 乡情天赋 | 见下文 |
| **加开临客**（时代二） | 站台左边的【加开临客 ×N】按钮（买“临客调度台”后出现） | 站台空着时点一下，马上来一趟临客停 12 秒；这期间正点车等着，之后在空档里补回时间。每天次数有限，挑站台最挤的时候叫 |
| **绿色通道**（时代二） | 无需操作（最左边单独一个闸机） | 老人（白头发）、抱娃（粉色襁褓）专走，上车优先；也可以点它加速 |
| **黄牛团伙**（时代二） | 每个戴墨镜的都要点 | 2–3 人一伙同时出现 |
| **抢票高峰**（时代三） | 广场左边红色【系统繁忙】机柜，连点 5 下 | 每天 8:00 放票：取票机停机、来的人订不到票、人潮提前涌来；点满扩容立刻恢复 |
| **退改签**（时代三） | 广场右边【退改签】气泡，点一下 | 一波人回窗口退票堵着；点了开专窗：马上办完，退票当场转卖给排队的人 |
| **方向**（时代三） | 站台右边【下一趟 北上 ⇄】 | 列车分北上 / 南下，站台上的人（围巾蓝 / 橙）只上同方向的车；按钮下面显示站台上南北各多少人，点一下切换下一趟的方向 |
| 暂停与设置 | 顶栏 ⚙、Esc 或安卓返回键 | 暂停计时，调整音量、震屏与手机震动，查看乡情天赋、重看教程或重置存档。点“继续春运”恢复。切到其他窗口会自动暂停。 |
| 倍速 | 点顶栏倍速按钮或设置菜单中的倍速，键盘 1/2/3/4 可直达 | ×1 / ×2 / ×5 / ×10 |

游戏会在年度结算时存档。下次打开可继续查看当年的故事、领取拨款并进入下一年。主存档 `user://chunyun_save.json` 损坏时会尝试恢复上一份 `.bak` 备份。

小人**围巾颜色表示状态**（横屏左栏有图例）：灰蓝=没票排队，橙=有票但候车厅满了在外面等，绿=候车，青=排队检票，米黄=站台等车，白=正在上车；时代三站台上 蓝=北上、橙红=南下。时代二起：白头发=老人，怀里粉色襁褓=抱娃，背特大蛇皮袋=民工大包。

## 三·五、三个时代

| | 时代一「绿皮车」第 1–3 年 | 时代二「扩建」第 4–6 年 | 时代三「电话与网络」第 7–9 年 |
|---|---|---|---|
| 新机制 | 排队买票、按住检票、点车门塞人、护栏通道、黄牛、走失儿童、大件行李、暴雪 | **二层候车楼**（扶梯上下）、**手动加开临客**、**黄牛团伙**、**特殊旅客**（老人慢 / 抱娃哭 / 大包占两座）+ **绿色通道 / 母婴候车室**、走失儿童更多 | **电话 / 网上订票**（到站只取票）、**自助取票机**换掉窗口、**抢票高峰**（8:00 放票系统繁忙）、**退改签**（开专窗转卖退票）、**北上 / 南下多车次** + **换乘旅客** |
| 新升级 | 10 项 | 9 项：新候车楼·二层、绿色通道、母婴候车室、临客调度台、大件托运处、空调车厢、车站联防队、计算机售票、广播寻人系统 | 9 项：电话订票、网上购票、自助取票机、服务器扩容、候补购票、站台扩建、智能调度屏、磁卡检票闸机、加长编组 |
| 车站样子 | 水磨石、木长椅、搪瓷站牌、绿皮车 | 瓷砖、蓝色连排椅、绿底灯箱、25G 空调红皮车 | 花岗岩、金属排椅 + 充电桩、LED 屏、白车身蓝腰带新涂装 + 电力机车 |

- 进新时代有一段**过场**：施工带扫过把旧车站翻新 → 旧站牌掉下、新站牌落下 → 新车鸣笛进站 → 时代标题卡 → “新时代 · 新机制”介绍页（可随时“跳过”）。还有一笔**翻新拨款**（时代二 +¥1,900、时代三 +¥1,400）。
- 老时代的升级全部保留；本时代的新升级在面板里排最前、标“新”。
- 每个时代内高峰一年比一年尖，**每个时代的最后一年（第 3、6、9 年）最难**；进入新时代、买上新升级后会缓过来。
- 第 10 年以后留在时代三，人流每年 ×1.2，可以一直玩下去。

## 四、乡情天赋（永久成长）

每年除夕按送回家人数发放**乡情**（每 250 人 ×(0.5 + 口碑/100) 得 1 点；普通玩家第 1 年约 17 点），永久保留（只有“重置存档”会清空）。天赋树 6 层 12 个节点（v0.4 新加最下面两层 4 个，和时代二、三有关），点亮上一层才能点下一层：

```
                 老站长经验（每年开春额外拨款 +80，3 级）
        窗口老手（出票 +12%）           检票老手（闸机 +0.4 人/秒）
群众口碑（口碑损失 -20%、拨款 +10%）  调度经验（每节车厢多载 10 人）  青年志愿者（车门 +0.4 人/秒）
                 除雪抢险队（暴雪 -25%）         搬运小分队（行李少点 1 下、清得更快）
调度能手（每天多 1 次临客）  铁路联防（黄牛团伙少 1 人、奖励 +50%）  老乡帮老乡（老人/抱娃检票快 25%）
                      网络老手（抢票高峰 -20%、订票比例 +5%）
```
老存档照常读：新节点从 0 级开始。

## 五、音效、音乐与手感

- **背景音乐**（v0.3）：132 BPM 的过年锣鼓——唢呐 / 笛子吹五声音阶主旋律，扬琴分解和弦，大鼓、镲、小锣、大锣、堂鼓滚奏，段尾一小挂鞭炮；16 小节约 29 秒无缝循环。**每年最后三天（廿七、廿八、除夕）**自动交叉淡入 150 BPM 的“除夕版”：唢呐加厚、鼓镲更密、每 8 小节一挂鞭炮。
- **音效**：车站广播“叮咚”（走失儿童、暴雪）、检票“滴”、售票盖章、塞人上车、绿皮车汽笛（进站）、列车员哨子（开车）、黄牛/行李提示音、升级成功/买不起、除夕结算的鞭炮 + 烟花。点击时多层叠加：售票 = 盖章 + 低频闷击 + 铜钱叮铃，车门 = 塞人 + 闷击 + 铜钱，抓黄牛 = 好事提示 + 闷击 + 铜钱 + 鞭炮。
- **手感**：成功点击有顿帧（画面冻住 35–120 毫秒）、被点的售票亭 / 检票牌 / 车门压扁再弹起并闪白、冲击波圆环和四散纸片；列车进站 / 开车、抓黄牛、搬开行李时大幅震屏；安卓手机在关键时刻震动。震屏强度和震动开关在 ⚙ 里调。
- 音量在 ⚙ 设置里调，存进存档。
- 来源见第八节和 `assets/audio/CREDITS.md`。

## 六、玩法数值（都在 `scripts/balance.gd`）

- **人流**：9 年表 `DEMAND_BY_YEAR` = 3,300 / 5,500 / 7,300 ｜ 6,500 / 7,000 / 7,300 ｜ 9,300 / 9,300 / 9,300（竖线 = 时代分界），第 10 年起每年 ×1.2（`DEMAND_GROWTH`）。除夕最后 15 秒不再有新旅客到站（`ARRIVAL_CUTOFF`）。同屏上限 2,400 人（MultiMesh），多出来的显示为“站外排队”。
- **高峰尖度**（难度的主旋钮）：每天人流权重前稀后密，廿五后暴涨；最后几天的斜率 = `PEAK_SLOPE`(1.0) + `PEAK_SLOPE_IN_ERA`[时代]（时代一 0.75 / 时代二 0.45 / 时代三 0.25）×（时代内第几年 − 1）+ `PEAK_SLOPE_PER_ERA`(0.25) ×（时代 − 1）。所以每个时代最后一年最尖，进新时代回落一截。
- **时代**：每 3 年一个（`YEARS_PER_ERA`），进新时代一次性**翻新拨款** `ERA_BONUS`：时代二 +¥1,900、时代三 +¥1,400；新升级价格再乘 `ERA_COST_MULT`：时代二 ×1.5、时代三 ×1.4。
- **列车**：每天 3 趟（临客可加），每趟 4 节 × 70 人；每趟停靠 12 秒（`TRAIN_DWELL`，车次太密时最多占间隔的 75%）。手动加开的临客停 12 秒，期间正点时刻表暂停、之后补回。
- **基础速率**：窗口自动出票 0.62 张/秒、闸机 0.58 人/秒、列车员 0.65 人/秒/门；点窗口出 2 张、点车门塞 2 人、按住闸机 4.5 人/秒。
- **经费**：卖一张票 +0.6，送上车一人 +1.4 ×（0.5 + 口碑/100）。升级价格整体 ×3.0（`UPGRADE_COST_MULT`）。开局经费 90（够买第一个升级）。年度拨款 = 300 × 年份 × 口碑/60（“群众口碑”天赋每级 +10%）。
- **口碑** 0–100：送人上车慢慢涨；黄牛跑掉、孩子没找到、行李没人管、宝宝哭（没有母婴候车室时）会扣；年终按滞留比例扣分。
- **时代二 / 三**：特殊旅客占比 `SPECIAL_SHARE`（时代二 老人 10% / 抱娃 8% / 大包 14%），绿色通道 2.2 人/秒、二层 +900 座；电话订票 +15%/级、网上购票 +20%/级（最多 85%），取票机 6 张/秒/机位，抢票高峰 18 秒、点 5 下恢复，退改签每 75–125 秒一波（约 5%）。

### 平衡测试（脚本化玩家，`--balance=<画像>`）

| 画像 | 说明 |
|---|---|
| idle 挂机 | 不点、不买 |
| clicker 只点不买 | 每秒约 2 次操作，从不升级 |
| average 普通玩家 | 每秒约 2 次操作，随手点最挤的地方；每 15 秒买一次最便宜的升级（进新时代先攒钱买介绍页点名的质变升级）；事件反应 3–35 秒、偶尔漏掉；临客站台六成满才叫；年终买天赋 |
| optimal 老练玩家 | 每秒约 5 次操作，盯瓶颈点；每 4 秒按“各环节处理能力 / 人流”找短板买升级；事件 1–10 秒内处理；临客挑站台最挤时叫、每天用满 |

v0.4 最终数值，送达率（%，9 年，seed 1、2 平均）：

| 画像 | Y1 | Y2 | Y3 | Y4 | Y5 | Y6 | Y7 | Y8 | Y9 |
|---|---|---|---|---|---|---|---|---|---|
| idle | 27.7 | 16.8 | 12.6 | 11.5 | 11.0 | 10.6 | 11.3 | 11.4 | 11.4 |
| clicker（不买升级） | 62.0 | 38.9 | 27.9 | 30.5 | 28.4 | 26.6 | 21.1 | 20.6 | 21.4 |
| average | 90.7 | 89.6 | 83.9 | 90.1 | 83.4 | 81.4 | 88.2 | 85.9 | 80.3 |
| optimal | 95.8 | 95.8 | 95.1 | 96.6 | 93.5 | 90.0 | 92.0 | 89.0 | 88.3 |

普通玩家：第 1 年约 91%，每个时代最后一年（第 3、6、9 年）81–84%，进新时代回升 6–7 个点；老练玩家高 3–11 个点。同一个种子重跑会有 ±3–8 个百分点的波动。v0.3 的旧数值（每年 ×1.45，第 6 年普通玩家只剩约 52%）见 `CHANGELOG.md`。

## 七、项目结构

```
project.godot              竖屏 720×1280 基准，横屏自动换成 1280×720 基准；GL Compatibility 渲染
scenes/main.tscn           入口场景（其余节点都在脚本里搭）
scripts/main.gd            搭世界、相机适配（竖屏/横屏取景不同）、输入、护栏拖拽、点击反馈/震屏、年终流程；开发用自测参数
scripts/sim.gd             车站模拟：旅客数据（Packed 数组）、排队、护栏通道 + 绕栏寻路、检票、列车（时刻表时钟）、
                           事件（黄牛/走失儿童/大件行李/暴雪）、空间网格分离、MultiMesh 渲染、年度数据；
                           v0.4：特殊旅客、绿色通道、二层候车楼、手动临客、黄牛团伙、订票/取票机、抢票高峰、退改签、北上/南下 + 换乘
scripts/station_view.gd    代码绘制的车站美术，分 4 层：静态 / 动态 / 叠加（事件、飘字、纸片粒子、雪）/ 灯光；三套时代皮肤
scripts/crowd.gdshader     人群着色器
scripts/hud.gd             顶栏、车站广播 LED、升级卡片（可收起、悬停提示）、设置菜单（音量）、结算页（年度数据 + 乡情）
scripts/audio.gd           Autoload「Sfx」：音效池、背景音乐、Master/Music/SFX 三条总线
scripts/ui/ui_theme.gd     ★ 统一视觉：调色板、字号层级、Godot Theme。改配色只改这一个文件
scripts/ui/tutorial.gd     新手教程浮层（说明卡 + 跳动箭头）
scripts/ui/era_ceremony.gd 时代过场（v0.4）：翻新前截图 → 施工带扫过 → 换站牌 → 新车进站 → 时代标题卡 → “新时代·新机制”介绍页；可跳过
scripts/ui/talent_panel.gd 乡情天赋树面板
scripts/ui/*.gd            其他界面小部件（图标、滚动数字、日历、进度条、LED、车票卡、结算背景）
scripts/game_state.gd      Autoload「GS」：经费、口碑、升级、乡情天赋、设置、年度数据、JSON 存档（v3，兼容 v1 / v2）、时代（era() / era_seen）
scripts/balance.gd         全部可调数值（含 9 年人流表、时代参数）
scripts/stories.gd         年终返乡故事卡（每个时代 10 张）
scripts/fmt.gd             数字格式化
scripts/dev/bot.gd         平衡测试 / 时代测试用的脚本化玩家（不影响正常游玩）
tools/synth_audio.py       程序合成音效的脚本（python3 tools/synth_audio.py assets/audio；纯 Python）
tools/synth_bgm.py         程序合成背景音乐 + 铜钱/闷击音效（python3 tools/synth_bgm.py assets/audio；需要 numpy 和 ffmpeg）
screenshots/               截图（README 用）
LICENSE / CREDITS.md       代码 MIT；第三方素材来源与许可
.gitignore                 忽略 .godot/、导出产物、keystore 和导出凭据
assets/audio/              音频 + CREDITS.md + Kenney 许可文本
```

从本分支运行自测、平衡模拟、压测和截图时，游戏会使用单独的临时存档。`--load-test` 会读本机进度。旧版本运行开发命令前请备份存档。
- `godot --headless --path . res://tests/play.tscn -- --regression-test --portrait` 测试读档、临客调度、暂停、输入和结算。将 `--portrait` 换成 `--landscape` 验证横屏。
- `godot --headless --path . -- --selftest`：模拟玩家点一整年，打印结算并进入第二年
- `godot --headless --path . -- --balance=average --years=9 [--seed=1] [--verbose-bal]`：平衡模拟（idle / clicker / average / optimal），每年打印一行 `BAL ... pct=...`
- `godot --headless --path . -- --era-test [--years=9] [--seed=3] [--profile=optimal]`：老练玩家脚本一口气打 9 年，检查时代切换、每个时代的新机制都触发（临客、绿色通道、团伙、二楼、抢票、退改签、换乘、取票、过场 ×2）、年中存档往返，最后打印 `ERATEST PASS` / `FAIL`
- `godot --headless --path . -- --load-test`：不清档，读本机存档并打印年份 / 时代 / 天赋 / 是否该补放时代过场（测老存档兼容）
- `godot --headless --path . -- --tutorial-test`：自动走一遍新手教程
- `godot --headless --path . -- --stress [--norails]`：第 6 年人流、2,400 人同屏、带 8 段护栏，打印每帧耗时
- `godot --path . -- --shot=/tmp/a.png [--shot-year=N] [--shot-day=11.5] [--shot-settle] [--shot-menu] [--shot-talents] [--shot-collapsed] [--shot-snow] [--shot-lanes] [--shot-juice] [--shot-tutorial=1]`：截图（需要窗口 / 显示器；`--shot-year` 按年份自动买上各时代的关键升级；横屏加 `--resolution 1280x720`）
- `godot --path . -- --shot=/tmp/c.png --shot-ceremony=<秒>|intro [--shot-year=6]`：时代过场截图（默认第 3 → 4 年进时代二，`--shot-year=6` 看时代三；`intro` 是介绍页）
- `godot --headless --path . -- --export-theme --stress`：把 ui_theme.gd 重新导出成 assets/theme/chunyun_theme.tres

## 八、复用了什么（按“先找现成的”原则）

| 用途 | 来源 | 许可 | 怎么用的 |
|---|---|---|---|
| 界面音效（点击、确认、错误、提示、好事） | Kenney · Interface Sounds：https://kenney.nl/assets/interface-sounds | CC0 | 挑了 5 个 ogg 原样使用 |
| 盖章、塞人、搬行李 | Kenney · Impact Sounds：https://kenney.nl/assets/impact-sounds | CC0 | 挑了 3 个 ogg 原样使用 |
| 除夕烟花 | OpenGameArt · rubberduck「25 CC0 bang / firework SFX」：https://opengameart.org/content/25-cc0-bang-firework-sfx | CC0 | 挑了 2 个 ogg |
| 广播叮咚、检票滴、汽笛、哨子、鞭炮 | 自己合成（`tools/synth_audio.py`） | 随项目 | 没找到合适的 CC0 绿皮车汽笛/中国车站叮咚，干脆合成 |
| 背景音乐（锣鼓 + 唢呐/笛子）、铜钱、闷击 | 自己合成（`tools/synth_bgm.py`） | 随项目 | 先找了现成的春节曲子：Pixabay 的许可不允许单独再分发音频（公开仓库不行）且多登记了 Content ID；CC BY 的 Alex-Productions《Chinese New Year》不能无缝循环；OpenGameArt 的 CC0 东方曲没有锣鼓年味。候选清单见 `assets/audio/CREDITS.md` |
| 大数 + 数字格式化 | [maindtim/idle-number-kit-lite](https://github.com/maindtim/idle-number-kit-lite) | MIT | `addons/` 原样保留 |
| 人群底座思路 | [Loethor/boids-godot](https://github.com/Loethor/boids-godot) | MIT | 参考结构（Packed 数组 + 空间网格 + MultiMesh），未拷贝代码 |
| 中文字体 | [Noto Sans SC](https://github.com/notofonts/noto-cjk) | SIL OFL 1.1 | 全局字体 |

新手教程、护栏通道寻路、天赋树都是在现有代码上加的（没有合适的 Godot 现成插件能直接套进这个代码绘制的场景里：常见教程插件依赖场景树里的 Control 节点，而车站是 `_draw` 画出来的）。

## 九、导出与安装

导出前先在编辑器里 “编辑器 → 管理导出模板 → 下载并安装”（Godot 4.3.stable 的模板），并在仓库旁边建好 `../build/` 文件夹（或在导出对话框里改路径）。两个预设导出时都会排除 `screenshots/`、`tools/`、`*.md`。

### PR 试玩包
GitHub Actions 会为 PR 导出独立试玩包。Windows 存档放在 `春运 Chunyun Preview` 目录，安卓包名为 `com.chunyun.game.preview`，与正式版独立。安卓试玩包每次构建使用临时签名，后续构建可能无法覆盖安装。卸载试玩包会清除试玩进度。

### Windows
“项目 → 导出” → 选 **Windows Desktop** → “导出项目”，默认输出 `../build/chunyun-windows.exe`（单文件，资源内嵌，约 90 MB）。rcedit 的警告可以忽略（只影响 exe 图标/版本信息）。
命令行：`godot --headless --path . --export-release "Windows Desktop" ../build/chunyun-windows.exe`

### Android
1. 装 **JDK 17**（例如 Eclipse Temurin 17）和 **Android SDK**：用 Android Studio，或只装 command-line tools 后执行
   `sdkmanager "platform-tools" "build-tools;34.0.0" "platforms;android-34"`。
2. Godot “编辑器 → 编辑器设置 → 导出 → Android”：填 **Java SDK Path**（JDK 17 目录）和 **Android SDK Path**。
3. **生成你自己的签名密钥**（仓库里不带任何密钥和密码，`*.keystore` 已被 .gitignore 忽略）：
   ```bash
   keytool -genkeypair -v -keystore chunyun-release.keystore -alias chunyun \
     -keyalg RSA -keysize 2048 -validity 10000
   ```
   按提示设置密码。密钥文件放在仓库外面（或至少别提交），丢了就没法给已安装的版本发更新。
4. “项目 → 导出” → 选 **Android** 预设 → “密钥库” 一栏填 Release 的路径、别名（chunyun）和密码。Godot 4.3 会把这些存在 `.godot/export_credentials.cfg`（已忽略，不会进仓库）。
   只想自己装着玩：Release 一栏可以留空，导出对话框里勾选 “Export With Debug”，Godot 会用编辑器自带的 debug keystore 签名（命令行用 `--export-debug`）。
5. 预设已经配好：包名 `com.chunyun.game`、应用名“春运”、只打 **arm64-v8a**、屏幕方向跟随传感器（竖屏横屏都行）、**震动权限**、最低 Android 5.0（SDK 21）/ 目标 SDK 34、不需要 Gradle。导出到 `../build/chunyun-android.apk`。
   命令行：`godot --headless --path . --export-release "Android" ../build/chunyun-android.apk`
6. 校验：`apksigner verify --verbose chunyun-android.apk`、`aapt dump badging chunyun-android.apk | grep native-code`（应为 `arm64-v8a`）。

### 安装 APK（安卓手机）
1. 把 `chunyun-android.apk` 传到手机（微信/QQ 文件传输、数据线、网盘都行）。
2. 在手机上点开这个文件。第一次会提示“禁止安装未知来源应用”，按提示进入设置，给你用来打开它的 App（文件管理 / 浏览器 / 微信）打开 **“允许安装未知应用” / “允许来自此来源”**，返回再点“安装”。
   （小米/华为/OPPO/vivo 可能还会弹“安全检测”或要求登录账号确认，选“继续安装”；华为“纯净模式”需要先临时关闭。）
3. 需要 64 位（arm64）安卓手机，Android 5.0 以上；近几年的手机都满足。装好后桌面出现“春运”。
4. 升级新版本时，必须用同一把密钥签名的 APK 才能覆盖安装；否则先卸载旧版（存档会丢）。

### Steam
Windows 导出包 + Steamworks 上传；成就/云存档需另装 GodotSteam，未接入。

### 发布到 GitHub
仓库根目录就是本文件夹（`project.godot` 所在处）：
```bash
git init && git add . && git commit -m "春运 v0.4"
git remote add origin git@github.com:<你>/chunyun.git && git push -u origin main
```
`.gitignore` 已经忽略 `.godot/`、`build/`、`*.apk`、`*.exe`、`*.keystore`、`export_credentials.cfg`。安装包建议放到 GitHub Releases 里，不要提交进仓库。

## 十、已知不足 / 下一步

- **平衡只用脚本化玩家测过**，没有真人试玩。时代三（第 7、8 年）“老练玩家”只比“普通玩家”高 3–4 个点：脚本里的老练玩家在时代三先攒钱买网上购票和智能调度屏（很贵），普通玩家先买站台扩建 / 候补购票反而更划算 —— 是脚本策略的问题，真人会自己摸索；想拉开差距可以再调 `ERA_COST_MULT` 或改 `scripts/dev/bot.gd` 的 `_buy_smart`。同一种子重跑波动 ±3–8 个点（第 8 年最明显）。
- 第 10 年以后人流每年 ×1.2，没有做平衡测试（只是“可以一直玩”）。
- 时代过场、二层扶梯、方向切换按钮、抢票 / 退改签气泡的手感只在截图和无界面测试里验证过，没有真人在手机上点过。
- 音效和音乐在沙箱里只验证了“能加载、能导出、自测不报错”，以及频谱/循环接缝检查，没有实际听过（无声卡）；合成的唢呐、锣鼓、汽笛音色需要真人耳朵把关。
- Android 包在 CI 中检查签名、包名和架构（apksigner / aapt）。手机帧率、震动手感仍需真机验证。Windows exe 尚未配置自定义图标和版本信息。
- 护栏通道：一个窗口的多段护栏会按距离串成一条队；画得很乱（交叉、贴墙）时队形会难看，但不会卡死。绕栏寻路只绕一次端头。
- 横屏时车站受高度限制，收起升级面板后两侧露出站外场景。横屏升级卡片名字过长会省略号收尾。
- 年中退出不保存站内每个人的位置（重新从广场进站）；教程只在第一年开头、没看过时出现，时代二 / 三的新机制只有介绍页没有手把手教程。
- 美术全部代码绘制；性能：桌面 CPU 上 2,400 人约 5 ms/帧，手机需真机测。
- 下一步：时代二 / 三的分步教程、更多事件（证件忘带）、短视频录制模式、Steam 成就 / 云存档。
