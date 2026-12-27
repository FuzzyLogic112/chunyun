# 音频来源

| 文件 | 来源 | 许可 |
|---|---|---|
| ui_click.ogg（原 click_002）、buy.ogg（confirmation_002）、deny.ogg（error_004）、alert.ogg（question_002）、good.ogg（maximize_004） | Kenney · Interface Sounds — https://kenney.nl/assets/interface-sounds （下载包：https://kenney.nl/media/pages/assets/interface-sounds/fa43c1dd4d-1677589452/kenney_interface-sounds.zip ，SHA-256 f2193d07…c81232） | CC0 1.0（见 LICENSE-kenney-interface-sounds.txt） |
| stamp.ogg（impactWood_light_002）、board.ogg（impactSoft_medium_001）、luggage.ogg（impactPlank_medium_002） | Kenney · Impact Sounds — https://kenney.nl/assets/impact-sounds （下载包：https://kenney.nl/media/pages/assets/impact-sounds/87b4ddecda-1677589768/kenney_impact-sounds.zip ，SHA-256 029d734a…5de77f8） | CC0 1.0（见 LICENSE-kenney-impact-sounds.txt） |
| firework1.ogg（fw_01）、firework2.ogg（fw_04） | OpenGameArt · rubberduck「25 CC0 bang / firework SFX」— https://opengameart.org/content/25-cc0-bang-firework-sfx （https://opengameart.org/sites/default/files/25-CC0-bang-sfx.zip） | CC0 1.0 |
| chime.ogg（广播叮咚）、beep.ogg（检票“滴”）、horn.ogg（内燃机车汽笛）、whistle.ogg（列车员哨子）、firecrackers.ogg（一挂鞭炮） | 本项目 `tools/synth_audio.py` 程序合成（纯 Python，无采样） | MIT（随本项目） |
| bgm.ogg（背景音乐，132 BPM 锣鼓 + 唢呐/笛子）、bgm_fast.ogg（除夕版，150 BPM）、coin.ogg（铜钱叮铃）、thump.ogg（低频闷击） | 本项目 `tools/synth_bgm.py` 程序合成（numpy，无采样）— v0.3 | MIT（随本项目） |

CC0 不要求署名，这里照样感谢 Kenney 和 rubberduck。

## v0.3 背景音乐选型记录

想优先用现成的 CC0 / 宽松许可春节曲子，查过的候选与没用的原因：

| 候选 | 链接 | 许可 | 没用的原因 |
|---|---|---|---|
| Pixabay 多首 “Chinese New Year”（StudioKolomna、MFCC、HitsLab、AudioCoffee 等） | https://pixabay.com/music/china-chinese-new-year-468916 、https://pixabay.com/music/instrumental-chinese-new-year-461846/ | Pixabay Content License | 不允许把音频文件单独再分发（公开 GitHub 仓库 = 再分发）；页面标注 “Content ID Registered”，发短视频可能被认领 |
| Alex-Productions《Chinese New Year》 | https://www.free-stock-music.com/alex-productions-chinese-new-year.html | CC BY 3.0 | 131 BPM 很合适，但是有前奏和结尾的完整曲子，不能无缝循环 |
| Pro Sensory《China Town》 | https://opengameart.org/content/china-town | CC0 | 东方风但不是锣鼓过年味，节奏偏慢 |
| Spring Spring《Chipnese》 | https://opengameart.org/content/chipnese | CC0 | 8-bit 芯片音乐，和画风不搭 |

结论：继续程序合成（`tools/synth_bgm.py`），节奏、循环点、除夕加速版都能精确控制，版权干净。
