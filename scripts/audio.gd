extends Node
## 音效与背景音乐（Autoload 名：Sfx）。
## 音量分三条总线：Master / Music / SFX，数值存在 GS.settings（⚙ 菜单里调）。
## 素材来源见 README「复用了什么」：Kenney（CC0）、OpenGameArt rubberduck（CC0）、tools/synth_audio.py 程序合成。

const DIR := "res://assets/audio/"
const FILES := {
	"chime": "chime.ogg", "beep": "beep.ogg", "horn": "horn.ogg", "whistle": "whistle.ogg",
	"firecrackers": "firecrackers.ogg", "stamp": "stamp.ogg", "board": "board.ogg",
	"luggage": "luggage.ogg", "click": "ui_click.ogg", "buy": "buy.ogg", "deny": "deny.ogg",
	"alert": "alert.ogg", "good": "good.ogg", "firework1": "firework1.ogg", "firework2": "firework2.ogg",
	"coin": "coin.ogg", "thump": "thump.ogg",
}
## 每个音效的基础音量（dB），把响度拉齐
const VOL := {
	"chime": -6.0, "beep": -15.0, "horn": -5.0, "whistle": -12.0, "firecrackers": -2.0,
	"stamp": 0.0, "board": -4.0, "luggage": -2.0, "click": -8.0, "buy": -5.0, "deny": -6.0,
	"alert": -10.0, "good": -5.0, "firework1": 4.0, "firework2": 4.0,
	"coin": -9.0, "thump": -3.0,
}
## 同一个音效的最短间隔（秒），防止连点时糊成一片
const MIN_GAP := {"stamp": 0.06, "beep": 0.14, "board": 0.07, "luggage": 0.08, "click": 0.05, "chime": 2.5, "horn": 1.5, "whistle": 1.0, "alert": 1.0, "coin": 0.05, "thump": 0.05}

var streams := {}
var pool: Array[AudioStreamPlayer] = []
var music: AudioStreamPlayer
## 除夕前几天换成更快更满的锣鼓版（bgm_fast.ogg），两个播放器交叉淡入淡出
var music_fast: AudioStreamPlayer
var intense := false
var _xfade: Tween
var _last_vibe := 0.0
var last := {}
## 无界面 / 哑音频驱动（自测、截图）时不放声音：Godot 4.3 的 Dummy 驱动不跑混音线程，播放过的流退出时会被报成泄漏
var enabled := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_args()
	enabled = DisplayServer.get_name() != "headless" and not ("Dummy" in args)
	_ensure_bus("Music")
	_ensure_bus("SFX")
	for k in FILES:
		var path: String = DIR + FILES[k]
		if ResourceLoader.exists(path):
			streams[k] = load(path)
	for i in 14:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		pool.append(p)
	music = AudioStreamPlayer.new()
	music.bus = "Music"
	music.volume_db = -6.0
	add_child(music)
	music.stream = _load_loop("bgm.ogg")
	music_fast = AudioStreamPlayer.new()
	music_fast.bus = "Music"
	music_fast.volume_db = -60.0
	add_child(music_fast)
	music_fast.stream = _load_loop("bgm_fast.ogg")
	apply_volumes()
	if music.stream and enabled:
		music.play()


func _load_loop(file: String) -> AudioStream:
	var st = load(DIR + file) if ResourceLoader.exists(DIR + file) else null
	if st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true
	return st


## 切换到“除夕版”背景音乐（更快、锣鼓更密、鞭炮）；on=false 切回平时版
func set_intense(on: bool) -> void:
	if on == intense:
		return
	intense = on
	if not enabled or music == null or music_fast == null or music_fast.stream == null:
		return
	var to_p := music_fast if on else music
	var from_p := music if on else music_fast
	if not to_p.playing:
		to_p.volume_db = -40.0
		to_p.play()
	if _xfade and _xfade.is_valid():
		_xfade.kill()
	_xfade = create_tween().set_parallel(true)
	_xfade.tween_property(to_p, "volume_db", -6.0, 2.5)
	_xfade.tween_property(from_p, "volume_db", -50.0, 2.5)
	_xfade.chain().tween_callback(from_p.stop)


## 一次播几个声音叠在一起（例：盖章 + 铜钱 + 闷击），delays 是各自的延迟秒数
func layer(names: Array, delays: Array = [], extra_db := 0.0) -> void:
	for i in names.size():
		var d: float = float(delays[i]) if i < delays.size() else 0.0
		var nm: String = names[i]
		if d <= 0.0:
			play(nm, 0.07, extra_db)
		elif enabled:
			get_tree().create_timer(d, true, false, true).timeout.connect(func(): play(nm, 0.07, extra_db))


## 手机震动（只在 Android/iOS 上、且设置里“震动”开着时）。ms 是时长；min_gap 防止连点时一直震
func vibrate(ms: int, min_gap := 0.06) -> void:
	if not bool(GS.settings.get("vibrate", true)):
		return
	if not (OS.has_feature("android") or OS.has_feature("ios")):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_vibe < min_gap:
		return
	_last_vibe = now
	Input.vibrate_handheld(ms)


func _ensure_bus(name: String) -> void:
	if AudioServer.get_bus_index(name) == -1:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, name)
		AudioServer.set_bus_send(i, "Master")


static func _db(v: float) -> float:
	return linear_to_db(maxf(v, 0.0001))


func apply_volumes() -> void:
	var s: Dictionary = GS.settings
	for pair in [["Master", "master"], ["Music", "music"], ["SFX", "sfx"]]:
		var i := AudioServer.get_bus_index(pair[0])
		var v := float(s.get(pair[1], 0.8))
		AudioServer.set_bus_volume_db(i, _db(v))
		AudioServer.set_bus_mute(i, v <= 0.001)


func set_volume(key: String, v: float) -> void:
	GS.settings[key] = clampf(v, 0.0, 1.0)
	apply_volumes()


## 播放一个音效；pitch_jitter 让重复的声音不那么机械
func play(name: String, pitch_jitter := 0.05, extra_db := 0.0) -> void:
	if not enabled or not streams.has(name):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if MIN_GAP.has(name) and now - float(last.get(name, -99.0)) < float(MIN_GAP[name]):
		return
	last[name] = now
	var p: AudioStreamPlayer = null
	for q in pool:
		if not q.playing:
			p = q
			break
	if p == null:
		p = pool[0]
		pool.push_back(pool.pop_front())
	p.stream = streams[name]
	p.volume_db = float(VOL.get(name, 0.0)) + extra_db
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.play()


## 除夕结算：一挂鞭炮 + 两朵烟花
func celebrate() -> void:
	play("firecrackers", 0.0)
	get_tree().create_timer(1.2).timeout.connect(func(): play("firework1", 0.03))
	get_tree().create_timer(2.6).timeout.connect(func(): play("firework2", 0.03))
	get_tree().create_timer(3.4).timeout.connect(func(): play("firecrackers", 0.04, -4.0))


## 退出时先停掉所有播放器并释放音频流（否则 Godot 会在退出时报“资源泄漏”）
func _exit_tree() -> void:
	stop_all()


func stop_all() -> void:
	for p in pool:
		p.stop()
		p.stream = null
	for m in [music, music_fast]:
		if m:
			m.stop()
			m.stream = null
	streams.clear()
