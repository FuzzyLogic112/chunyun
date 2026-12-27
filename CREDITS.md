# 致谢与许可 / Credits

本项目代码以 MIT 许可发布（见 `LICENSE`）。下表列出所有第三方素材和代码的来源与许可；它们保留各自的许可。

## 字体

| 文件 | 来源 | 许可 |
|---|---|---|
| `assets/fonts/NotoSansSC-Regular.otf` | Noto Sans SC — https://github.com/notofonts/noto-cjk | SIL Open Font License 1.1（`assets/fonts/OFL.txt`） |

## 音频

| 文件 | 来源 | 许可 |
|---|---|---|
| `ui_click.ogg`、`buy.ogg`、`deny.ogg`、`alert.ogg`、`good.ogg` | Kenney · Interface Sounds — https://kenney.nl/assets/interface-sounds | CC0 1.0（`assets/audio/LICENSE-kenney-interface-sounds.txt`） |
| `stamp.ogg`、`board.ogg`、`luggage.ogg` | Kenney · Impact Sounds — https://kenney.nl/assets/impact-sounds | CC0 1.0（`assets/audio/LICENSE-kenney-impact-sounds.txt`） |
| `firework1.ogg`、`firework2.ogg` | rubberduck「25 CC0 bang / firework SFX」— https://opengameart.org/content/25-cc0-bang-firework-sfx | CC0 1.0 |
| `chime.ogg`、`beep.ogg`、`horn.ogg`、`whistle.ogg`、`firecrackers.ogg` | 本项目 `tools/synth_audio.py` 合成 | MIT（随本项目） |
| `bgm.ogg`、`bgm_fast.ogg`、`coin.ogg`、`thump.ogg` | 本项目 `tools/synth_bgm.py` 合成 | MIT（随本项目） |

每个文件对应的原始文件名、下载包地址见 `assets/audio/CREDITS.md`。CC0 不要求署名，这里照样感谢 Kenney 和 rubberduck。

## 代码

| 路径 | 来源 | 许可 | 用法 |
|---|---|---|---|
| `addons/idle_number_kit_lite/` | maindtim/idle-number-kit-lite — https://github.com/maindtim/idle-number-kit-lite | MIT（`addons/idle_number_kit_lite/LICENSE`） | 原样保留 |
| 人群模拟结构（`scripts/sim.gd`） | Loethor/boids-godot — https://github.com/Loethor/boids-godot | MIT | 只参考思路（Packed 数组 + 空间网格 + MultiMesh），未拷贝代码 |

## 引擎

Godot Engine 4.3 — https://godotengine.org （MIT）。导出的游戏包含 Godot 引擎及其第三方组件，许可见 https://godotengine.org/license
