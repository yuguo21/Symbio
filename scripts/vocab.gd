extends Control
## 星词汇 · Word Sky（白噪音场景内的透明叠加层，由 control_bar.gd 挂到所有场景）
## 右侧功能按钮列下方竖排四颗小词库星：绿 A1 / 蓝 A2 / 紫 B1 / 黄 B2，不显示文字
## 单击词库星：屏幕上淡入淡出一条提示；已解锁时单词直接显示在当前场景里
## 单词视图只保留：单词上方的进度条、单词、朗读小喇叭、单词下方的大拇指
## 每 15 个单词一组，进度条只看当前组；一组掌握完放礼花庆祝，然后自动开始下一组
## 拇指向上=记住了（收进掌握词库，不再出现），向下=没记住（留在本组稍后再出现），带反馈动画

const VIEW_SKY := 0
const VIEW_WORD := 1
const FEEDBACK_DUR := 0.58
const TOAST_DUR := 2.2
const STAR_STEP := 40.0
const STAR_HIT_R := 23.0

## A1 绿 / A2 蓝 / B1 紫 / B2 黄
const LEVEL_ACCENTS := [
	Color(0.42, 0.93, 0.60),
	Color(0.42, 0.74, 1.0),
	Color(0.72, 0.54, 1.0),
	Color(1.0, 0.85, 0.42),
]

var W := 720.0
var H := 1280.0
var font: SystemFont
var title_font: SystemFont
var word_font: SystemFont

var _glow_tex: GradientTexture2D
var _anim_t := 0.0
var _view := VIEW_SKY
var _view_t := 1.0
var _level_index := 0
var _word_index := -1
var _word_t := 1.0

var _pressed_btn := ""
var _press_t := 1.0
var _hover_btn := ""

var _feedback := ""
var _feedback_t := 0.0
var _particles: Array = []
var _star_pulse := 0.0
var _toast_text := ""
var _toast_t := 9.0
var _toast_color := Color(1.0, 0.90, 0.62)

## 一组 15 词掌握完后的礼花庆祝
var _celebrating := false
var _firework_t := 0.0
var _firework_dur := 2.0
var _firework_group := 0
var _firework_level := 0
var _firework_bursts: Array = []
var _firework_rng := RandomNumberGenerator.new()

var _tts_feature_ok := false
var _tts_available := false
var _tts_voices: Array = []
var _tts_voice_id := ""
var _tts_utt_id := 0
var _tts_retry := 0.0
var _tts_speaking := false

var _debug_open := -1
var _debug_click := ""
var _debug_shot := ""
var _debug_wait := 0.8

func _ready() -> void:
	# 透明叠加层：不挡白噪音场景的摇杆、按钮、宠物聊天；只拦截落在词库星/单词控件上的点击
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vs := get_viewport_rect().size
	W = vs.x
	H = vs.y
	_build_fonts()
	_build_assets()
	_refresh_tts_voices()
	_parse_debug_args()
	if _debug_shot != "":
		_run_debug_shot()

func _exit_tree() -> void:
	_tts_stop()

## 省电模式等需要临时收起星词汇叠加层；恢复时回到无单词显示状态
func set_suppressed(on: bool) -> void:
	if on:
		_tts_stop()
		if _view == VIEW_WORD:
			_close_word()
		visible = false
	else:
		visible = true

## 单词显示中（control_bar 用它在单词显示时挡住摇杆，避免点大拇指时人物跟着走）
func is_study_open() -> bool:
	return _view == VIEW_WORD

func _build_fonts() -> void:
	font = SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "SimHei", "Arial"])
	title_font = SystemFont.new()
	title_font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "SimHei", "Arial"])
	title_font.font_weight = 600
	word_font = SystemFont.new()
	word_font.font_names = PackedStringArray(["Georgia", "Palatino Linotype", "Noto Serif", "Times New Roman", "serif", "Microsoft YaHei", "Arial"])
	word_font.font_weight = 600

func _build_assets() -> void:
	var gg := Gradient.new()
	gg.offsets = PackedFloat32Array([0.0, 0.20, 0.52, 0.80, 1.0])
	gg.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.48),
		Color(1.0, 1.0, 1.0, 0.16),
		Color(1.0, 1.0, 1.0, 0.04),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	_glow_tex = GradientTexture2D.new()
	_glow_tex.gradient = gg
	_glow_tex.width = 256
	_glow_tex.height = 256
	_glow_tex.fill = GradientTexture2D.FILL_RADIAL
	_glow_tex.fill_from = Vector2(0.5, 0.5)
	_glow_tex.fill_to = Vector2(1.0, 0.5)

func _parse_debug_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--vocab-open:"):
			_debug_open = int(a.split(":")[1])
		elif a.begins_with("--vocab-click:"):
			_debug_click = a.split(":")[1]
		elif a.begins_with("--vocab-shot:"):
			_debug_shot = a.substr("--vocab-shot:".length())
		elif a.begins_with("--vocab-wait:"):
			_debug_wait = maxf(0.05, float(a.split(":")[1]))

func _run_debug_shot() -> void:
	if _debug_open >= 0 and _debug_open < VocabService.level_count():
		_open_level(_debug_open)
		await get_tree().create_timer(0.45).timeout
		if _debug_click == "up":
			_press_thumb(true)
			await get_tree().create_timer(0.18).timeout
		elif _debug_click == "upgroup":
			_press_thumb(true)
			await get_tree().create_timer(0.60 + 0.55).timeout
		elif _debug_click == "aftergroup":
			_press_thumb(true)
			await get_tree().create_timer(0.62).timeout
			await get_tree().create_timer(_firework_dur + 0.30).timeout
		elif _debug_click == "down":
			_press_thumb(false)
			await get_tree().create_timer(0.18).timeout
		elif _debug_click == "close":
			_close_word()
			await get_tree().create_timer(0.25).timeout
		else:
			await get_tree().create_timer(_debug_wait).timeout
	else:
		await get_tree().create_timer(_debug_wait).timeout
		if _debug_click == "locked":
			_on_star_tap(1)
			await get_tree().create_timer(0.25).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		var out_path := _debug_shot
		if not out_path.is_absolute_path():
			out_path = ProjectSettings.globalize_path("res://" + out_path)
		DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
		img.save_png(out_path)
		print("[vocab] shot saved: ", out_path)
	get_tree().quit()

func _process(dt: float) -> void:
	if not visible:
		return
	_anim_t += dt
	_view_t = minf(1.0, _view_t + dt / 0.28)
	_word_t = minf(1.0, _word_t + dt / 0.26)
	_press_t = minf(1.0, _press_t + dt / 0.16)
	_toast_t += dt
	if _star_pulse > 0.0:
		_star_pulse = maxf(0.0, _star_pulse - dt * 1.2)
	if _celebrating:
		_firework_t += dt
		if _firework_t >= _firework_dur:
			_finish_celebration()
		queue_redraw()
		return
	if _feedback != "":
		_feedback_t += dt
		_update_particles(dt)
		if _feedback_t >= FEEDBACK_DUR:
			_finish_feedback()
	# 系统 TTS 在 Android 上可能是异步初始化的；没检测到时持续重试
	if not _tts_available:
		_tts_retry -= dt
		if _tts_retry <= 0.0:
			_tts_retry = 0.6
			_refresh_tts_voices()
	else:
		_tts_speaking = _tts_feature_ok and DisplayServer.tts_is_speaking()
	queue_redraw()

# ---------- 系统 TTS ----------

func _refresh_tts_voices() -> void:
	_tts_feature_ok = DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH)
	_tts_voices.clear()
	_tts_available = false
	if _tts_feature_ok:
		var raw = DisplayServer.tts_get_voices()
		if typeof(raw) == TYPE_ARRAY:
			for v in raw:
				if typeof(v) != TYPE_DICTIONARY:
					continue
				var vid := str(v.get("id", ""))
				if vid == "":
					continue
				_tts_voices.append({
					"id": vid,
					"name": str(v.get("name", vid)),
					"language": str(v.get("language", "")),
				})
	_tts_available = _tts_voices.size() > 0
	if _tts_available:
		var found := false
		for v in _tts_voices:
			if str(v.get("id", "")) == _tts_voice_id:
				found = true
				break
		if not found:
			_tts_voice_id = _default_tts_voice_id()
	else:
		_tts_voice_id = ""

func _default_tts_voice_id() -> String:
	for v in _tts_voices:
		var lang := str(v.get("language", "")).to_lower()
		if lang.begins_with("en"):
			return str(v.get("id", ""))
	if _tts_voices.size() > 0:
		return str(_tts_voices[0].get("id", ""))
	return ""

func _speak_current() -> void:
	if not _tts_available or not _tts_feature_ok or _word_index < 0:
		return
	var w := VocabService.get_word(_level_index, _word_index)
	if w.is_empty():
		return
	var say := str(w.get("word", "")).strip_edges()
	if say == "":
		return
	if _tts_voice_id == "":
		_tts_voice_id = _default_tts_voice_id()
	if _tts_voice_id == "":
		return
	_tts_utt_id += 1
	DisplayServer.tts_stop()
	# 语速略慢一点，更适合跟读
	DisplayServer.tts_speak(say, _tts_voice_id, 100, 1.0, 0.9, _tts_utt_id, true)
	_tts_speaking = true

func _tts_stop() -> void:
	_tts_utt_id += 1
	_tts_speaking = false
	if _tts_feature_ok:
		DisplayServer.tts_stop()

# ---------- 交互与状态 ----------

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		# 单词显示时，Esc 只收起单词；没有显示单词时不拦 Esc，让场景照常回主菜单
		if event.keycode == KEY_ESCAPE and _view == VIEW_WORD:
			_close_word()
			get_viewport().set_input_as_handled()
		return
	var pos := Vector2.ZERO
	var tap := false
	if event is InputEventScreenTouch and event.pressed:
		pos = event.position
		tap = true
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not DisplayServer.is_touchscreen_available():
			pos = event.position
			tap = true
	if tap and _handle_tap(pos):
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _view == VIEW_WORD:
			_close_word()

## 返回 true 表示这次点击被星词汇处理掉（不再传给摇杆 / 宠物 / 按钮）
func _handle_tap(pos: Vector2) -> bool:
	if _celebrating:
		return false
	# 右侧词库星永远优先：单词显示中也能点星星切换或收起
	var hit_star := -1
	var best := STAR_HIT_R
	for i in VocabService.level_count():
		var d := pos.distance_to(_star_pos(i))
		if d <= best:
			best = d
			hit_star = i
	if hit_star >= 0:
		_on_star_tap(hit_star)
		return true
	if _view == VIEW_WORD:
		if _feedback != "":
			return true
		if _tts_rect().has_point(pos):
			_pressed_btn = "tts"
			_press_t = 0.0
			_speak_current()
			return true
		if _thumb_rect(true).has_point(pos):
			_press_thumb(true)
			return true
		if _thumb_rect(false).has_point(pos):
			_press_thumb(false)
			return true
		return false
	return false

func _on_star_tap(i: int) -> void:
	if i < 0 or i >= VocabService.level_count():
		return
	var lv: Dictionary = VocabService.levels[i]
	var title := str(lv["title"])
	var accent: Color = LEVEL_ACCENTS[i % LEVEL_ACCENTS.size()]
	if not VocabService.is_unlocked(i):
		var prev_title := ""
		if i > 0 and i - 1 < VocabService.levels.size():
			prev_title = str(VocabService.levels[i - 1]["title"])
		_show_toast("未解锁 · 先掌握 %s" % prev_title, Color(1.0, 0.72, 0.56))
		_pressed_btn = "star_locked"
		_press_t = 0.0
		return
	# 正在看这个词库时再点同一颗星：收起单词显示
	if _view == VIEW_WORD and _level_index == i:
		_close_word()
		_show_toast("%s · 已收起" % title, accent)
		return
	if VocabService.is_complete(i):
		_close_word()
		_show_toast("%s · 已全部掌握" % title, accent)
		return
	_open_level(i)

func _open_level(idx: int) -> void:
	if idx < 0 or idx >= VocabService.level_count():
		return
	if not VocabService.is_unlocked(idx):
		return
	if VocabService.remaining_count(idx) <= 0:
		return
	_tts_stop()
	_level_index = idx
	_view = VIEW_WORD
	_view_t = 0.0
	_feedback = ""
	_particles.clear()
	_word_index = VocabService.ensure_cursor_word(idx)
	_word_t = 0.0
	var lv: Dictionary = VocabService.levels[idx]
	var accent: Color = LEVEL_ACCENTS[idx % LEVEL_ACCENTS.size()]
	var grp := VocabService.group_of_word(idx, _word_index)
	_show_toast("%s · 第 %d 组" % [str(lv["title"]), grp + 1], accent)

func _close_word() -> void:
	_tts_stop()
	_celebrating = false
	_firework_bursts.clear()
	_feedback = ""
	_particles.clear()
	_view = VIEW_SKY
	_view_t = 0.0
	queue_redraw()

func _press_thumb(up: bool) -> void:
	if _view != VIEW_WORD or _feedback != "" or _word_index < 0:
		return
	var w := VocabService.get_word(_level_index, _word_index)
	if w.is_empty():
		return
	_tts_stop()
	_feedback = "up" if up else "down"
	_feedback_t = 0.0
	_pressed_btn = "up" if up else "down"
	_press_t = 0.0
	_spawn_particles(up, _thumb_pos(up))
	if up:
		VocabService.mark_mastered(_level_index, str(w["key"]))
		_star_pulse = 1.0

func _finish_feedback() -> void:
	var kind := _feedback
	_feedback = ""
	_pressed_btn = ""
	_particles.clear()
	if kind == "up":
		var grp := VocabService.group_of_word(_level_index, _word_index)
		if VocabService.is_group_complete(_level_index, grp):
			# 这一组 15 个单词全部掌握：放礼花庆祝，动画结束后自动开始下一组
			_start_celebration(_level_index, grp)
			return
		var nxt := VocabService.advance_after_mastered(_level_index, _word_index)
		if nxt < 0:
			_start_celebration(_level_index, grp)
			return
		_word_index = nxt
	elif kind == "down":
		var nxt2 := VocabService.advance_after_miss(_level_index, _word_index)
		if nxt2 >= 0:
			_word_index = nxt2
	_word_t = 0.0

# ---------- 一组结束的礼花庆祝 ----------

func _start_celebration(level_idx: int, group_idx: int) -> void:
	_tts_stop()
	_celebrating = true
	_firework_t = 0.0
	_firework_level = level_idx
	_firework_group = group_idx
	_firework_bursts.clear()
	_particles.clear()
	_feedback = ""
	_pressed_btn = ""
	_star_pulse = 1.0
	_firework_rng.seed = hash("%d:%d:%d" % [level_idx, group_idx, Time.get_ticks_msec()])
	var accent: Color = LEVEL_ACCENTS[level_idx % LEVEL_ACCENTS.size()]
	var palette: Array = [accent, Color(1.0, 0.86, 0.50), Color(1.0, 0.62, 0.55), Color(0.62, 0.92, 1.0), Color(0.92, 0.82, 1.0)]
	var burst_count := 3
	var last_end := 0.0
	for bi in burst_count:
		var delay := 0.06 + float(bi) * 0.40
		var center := Vector2(
			W * (0.24 + 0.52 * _firework_rng.randf()),
			H * (0.20 + 0.16 * _firework_rng.randf())
		)
		var base_col: Color = palette[bi % palette.size()]
		if bi > 0:
			base_col = palette[(bi + 1 + _firework_rng.randi() % 2) % palette.size()]
		var parts: Array = []
		var cnt := 36 + (bi % 2) * 8
		for pi in cnt:
			var ang := TAU * float(pi) / float(cnt) + _firework_rng.randf_range(-0.09, 0.09)
			var speed := _firework_rng.randf_range(105.0, 255.0)
			var col := base_col
			if pi % 3 == 0:
				col = palette[_firework_rng.randi() % palette.size()]
			var life := _firework_rng.randf_range(0.78, 1.32)
			parts.append({
				"vel": Vector2(cos(ang), sin(ang)) * speed,
				"life": life,
				"size": _firework_rng.randf_range(2.0, 4.6),
				"col": col,
				"twinkle": _firework_rng.randf() < 0.35,
				"phase": _firework_rng.randf_range(0.0, TAU),
			})
			if life + delay > last_end:
				last_end = life + delay
		var launch_x := center.x + _firework_rng.randf_range(-W * 0.12, W * 0.12)
		var launch_y := H * (0.58 + 0.07 * _firework_rng.randf())
		_firework_bursts.append({
			"delay": delay,
			"center": center,
			"launch": Vector2(clampf(launch_x, W * 0.12, W * 0.88), launch_y),
			"launch_dur": 0.34,
			"parts": parts,
			"ring": bi % 2 == 0,
		})
	_firework_dur = last_end + 0.35
	_show_toast("第 %d 组完成！" % (group_idx + 1), accent)

func _finish_celebration() -> void:
	if not _celebrating:
		return
	_celebrating = false
	_firework_bursts.clear()
	var lvl := _firework_level
	var grp := _firework_group
	if lvl < 0 or lvl >= VocabService.level_count():
		_close_word()
		return
	var lv: Dictionary = VocabService.levels[lvl]
	var accent: Color = LEVEL_ACCENTS[lvl % LEVEL_ACCENTS.size()]
	if VocabService.is_complete(lvl):
		_close_word()
		_star_pulse = 1.0
		var msg := "%s 全部掌握！" % str(lv["title"])
		if lvl + 1 < VocabService.level_count():
			msg += " %s 已解锁" % str(VocabService.levels[lvl + 1]["title"])
		_show_toast(msg, accent)
		return
	var nxt := VocabService.find_next_group_word(lvl, grp)
	if nxt < 0:
		# 兜底：找整级里任意未掌握词
		nxt = VocabService.find_unmastered(lvl, 0, true)
	if nxt < 0:
		_close_word()
		return
	_level_index = lvl
	_word_index = nxt
	VocabService.set_cursor(lvl, nxt, true)
	_word_t = 0.0
	_view_t = 1.0
	var new_grp := VocabService.group_of_word(lvl, nxt)
	_show_toast("%s · 第 %d 组" % [str(lv["title"]), new_grp + 1], accent)

func _show_toast(text: String, color: Color) -> void:
	_toast_text = text
	_toast_color = color
	_toast_t = 0.0

func _spawn_particles(up: bool, center: Vector2) -> void:
	_particles.clear()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in 16:
		var ang := rng.randf_range(-PI, PI)
		if up:
			ang = rng.randf_range(-PI * 0.95, -PI * 0.05)
			if rng.randf() < 0.25:
				ang = rng.randf_range(-PI, PI)
		var speed := rng.randf_range(70.0, 220.0)
		var warm := Color(1.0, 0.85, 0.55) if up else Color(1.0, 0.62, 0.52)
		if up and rng.randf() < 0.35:
			warm = Color(0.72, 0.95, 0.78)
		_particles.append({
			"pos": center + Vector2(rng.randf_range(-10.0, 10.0), rng.randf_range(-10.0, 10.0)),
			"vel": Vector2(cos(ang), sin(ang)) * speed + Vector2(0.0, -50.0 if up else 20.0),
			"life": rng.randf_range(0.32, 0.58),
			"age": 0.0,
			"size": rng.randf_range(2.0, 5.5),
			"col": warm,
			"diamond": rng.randf() < 0.45,
		})

func _update_particles(dt: float) -> void:
	for p in _particles:
		p["age"] = float(p["age"]) + dt
		p["pos"] = p["pos"] + p["vel"] * dt
		p["vel"] = p["vel"] * Vector2(1.0, 1.0) + Vector2(0.0, 170.0) * dt
	var keep: Array = []
	for p in _particles:
		if float(p["age"]) < float(p["life"]):
			keep.append(p)
	_particles = keep

# ---------- 布局 ----------

func _top_box() -> Control:
	var p := get_parent()
	if p != null:
		var v = p.get("top_box")
		if v != null and v is Control:
			return v
	return null

func _star_pos(i: int) -> Vector2:
	# 和右上角功能按钮放在同一列：紧贴按钮列下方竖排，每颗星更小、不显示文字
	var tb := _top_box()
	var cx := W - 56.0
	var top := 168.0
	if tb != null and tb.visible:
		var r: Rect2 = tb.get_global_rect()
		cx = r.position.x + r.size.x * 0.5
		top = r.end.y + 34.0
	return Vector2(cx, top + float(i) * STAR_STEP)

func _word_center_y() -> float:
	return H * 0.32

func _progress_bar_rect() -> Rect2:
	var bw := minf(W - 140.0, 420.0)
	return Rect2(W * 0.5 - bw * 0.5, _word_center_y() - 108.0, bw, 8.0)

func _tts_center() -> Vector2:
	return Vector2(W * 0.5, _word_center_y() + 86.0)

func _tts_rect() -> Rect2:
	var c := _tts_center()
	return Rect2(c.x - 28.0, c.y - 28.0, 56.0, 56.0)

func _thumb_pos(up: bool) -> Vector2:
	return Vector2(W * 0.5 + (-94.0 if up else 94.0), _word_center_y() + 190.0)

func _thumb_rect(up: bool) -> Rect2:
	var c := _thumb_pos(up)
	return Rect2(c.x - 44.0, c.y - 44.0, 88.0, 88.0)

func _feedback_shake_x() -> float:
	if _feedback != "down":
		return 0.0
	var k := clampf(_feedback_t / FEEDBACK_DUR, 0.0, 1.0)
	return sin(_feedback_t * 52.0) * 7.0 * (1.0 - k) * (1.0 - k)

# ---------- 绘制 ----------

func _draw() -> void:
	var t := _anim_t
	if _view == VIEW_WORD:
		_draw_word_overlay(t)
	_draw_stars(t)
	_draw_toast()

func _draw_glow(center: Vector2, radius: float, color: Color) -> void:
	if _glow_tex != null:
		draw_texture_rect(_glow_tex, Rect2(center.x - radius, center.y - radius, radius * 2.0, radius * 2.0), false, color)

func _draw_round(rect: Rect2, bg: Color, border: Color, radius: int, border_w: int = 1) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	draw_style_box(sb, rect)

func _draw_text_center(f: Font, text: String, cx: float, baseline_y: float, fs: int, col: Color) -> float:
	var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(f, Vector2(cx - tw * 0.5, baseline_y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	return tw

func _star_points(center: Vector2, outer: float, inner: float, points: int = 5, rot: float = -PI * 0.5) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in points * 2:
		var r := outer if i % 2 == 0 else inner
		var a := rot + PI * float(i) / float(points)
		pts.append(center + Vector2(cos(a), sin(a)) * r)
	return pts

# ---- 右侧四颗小词库星 ----

func _draw_stars(t: float) -> void:
	for i in VocabService.level_count():
		_draw_level_star(i, t)

func _draw_level_star(i: int, t: float) -> void:
	if i < 0 or i >= VocabService.level_count():
		return
	var lv: Dictionary = VocabService.levels[i]
	var unlocked := VocabService.is_unlocked(i)
	var p := VocabService.progress_ratio(i)
	var accent: Color = LEVEL_ACCENTS[i % LEVEL_ACCENTS.size()]
	var center := _star_pos(i)
	var full := unlocked and VocabService.is_complete(i)
	var active := _view == VIEW_WORD and _level_index == i
	var pulse := 0.86 + 0.14 * sin(t * 1.35 + float(i) * 1.7)

	if not unlocked:
		# 未解锁：暗色但保留自己的色相，右上方一枚小锁
		_draw_glow(center, 27.0, Color(accent.r, accent.g, accent.b, 0.16))
		var outer := 14.0
		var rot := -PI * 0.5 + sin(t * 0.4 + i) * 0.03
		draw_colored_polygon(_star_points(center, outer, outer * 0.44, 5, rot), Color(accent.r * 0.55, accent.g * 0.55, accent.b * 0.55, 0.90))
		draw_colored_polygon(_star_points(center, outer * 0.55, outer * 0.24, 5, rot), Color(0.74, 0.81, 0.92, 0.28))
		var badge := center + Vector2(10.5, -10.5)
		draw_circle(badge, 7.5, Color(0.035, 0.05, 0.09, 0.94))
		draw_arc(badge, 7.5, 0.0, TAU, 24, Color(0.66, 0.75, 0.90, 0.55), 1.3, true)
		_draw_lock(badge, Color(0.82, 0.87, 0.96, 0.94), 0.42)
		return

	# 解锁星：亮度随掌握进度增加
	var bright := 0.52 + 0.48 * pow(p, 0.72)
	var halo_r := (25.0 + 15.0 * p + (7.0 if active else 0.0)) * (0.94 + 0.06 * pulse)
	_draw_glow(center, halo_r * 1.95, Color(accent.r, accent.g, accent.b, (0.12 + 0.26 * p) * pulse + (0.10 if active else 0.0)))
	_draw_glow(center, halo_r * 1.05, Color(accent.r, accent.g, accent.b, (0.20 + 0.36 * p) * pulse))
	if full:
		var extra := 0.5 + 0.5 * sin(t * 2.1 + i)
		_draw_glow(center, 44.0 + 8.0 * extra, Color(1.0, 0.90, 0.60, 0.18 + 0.12 * extra))
	elif _star_pulse > 0.0 and _level_index == i:
		_draw_glow(center, 46.0, Color(accent.r, accent.g, accent.b, 0.22 * _star_pulse))

	# 细进度环
	var ring_r := 21.0
	draw_arc(center, ring_r, 0.0, TAU, 40, Color(0.78, 0.85, 0.96, 0.16), 1.8, true)
	if p > 0.004:
		draw_arc(center, ring_r, -PI * 0.5, -PI * 0.5 + TAU * p, 40, Color(accent.r, accent.g, accent.b, 0.92), 2.6, true)
		var ang := -PI * 0.5 + TAU * p
		var dot := center + Vector2(cos(ang), sin(ang)) * ring_r
		draw_circle(dot, 2.4, Color(1.0, 0.96, 0.86, 0.96))
		_draw_glow(dot, 10.0, Color(accent.r, accent.g, accent.b, 0.46))

	# 小星芒
	var ray_len := 18.0 + 10.0 * p + (4.0 if active else 0.0)
	for k in 4:
		var ang2 := float(k) * PI * 0.5 + PI * 0.25
		var d := Vector2(cos(ang2), sin(ang2))
		draw_line(center + d * 11.0, center + d * ray_len, Color(accent.r, accent.g, accent.b, 0.18 + 0.30 * p), 1.4, true)

	# 五角星本体（比原来小一半）
	var outer := 13.5 + 2.5 * p + (1.5 if active else 0.0)
	var rot2 := -PI * 0.5 + sin(t * 0.55 + i * 1.3) * 0.045
	draw_colored_polygon(_star_points(center, outer, outer * 0.44, 5, rot2), Color(accent.r, accent.g, accent.b, 0.72 + 0.28 * bright))
	draw_colored_polygon(_star_points(center, outer * 0.56, outer * 0.24, 5, rot2), Color(1.0, 0.98, 0.92, 0.48 + 0.42 * p))
	draw_circle(center, 2.4 + 1.2 * p, Color(1.0, 0.99, 0.94, 0.88 + 0.12 * p))
	if full:
		for k in 5:
			var a2 := t * 0.6 + float(k) * TAU / 5.0
			var sp := center + Vector2(cos(a2), sin(a2)) * (28.0 + 2.5 * sin(t * 1.7 + k))
			draw_circle(sp, 1.8, Color(1.0, 0.92, 0.66, 0.82))

func _draw_lock(center: Vector2, col: Color, sc: float) -> void:
	draw_arc(center + Vector2(0.0, -6.0) * sc, 6.5 * sc, PI, TAU, 16, col, 2.6 * sc, true)
	draw_line(center + Vector2(-6.5, -6.0) * sc, center + Vector2(-6.5, 0.0) * sc, col, 2.6 * sc, true)
	draw_line(center + Vector2(6.5, -6.0) * sc, center + Vector2(6.5, 0.0) * sc, col, 2.6 * sc, true)
	draw_rect(Rect2(center + Vector2(-10.5, -1.0) * sc, Vector2(21.0, 16.0) * sc), Color(0.05, 0.07, 0.12, 0.94))
	draw_rect(Rect2(center + Vector2(-10.5, -1.0) * sc, Vector2(21.0, 16.0) * sc), col, false, 2.2 * sc)
	draw_circle(center + Vector2(0.0, 6.0) * sc, 2.2 * sc, col)

# ---- 场景内单词显示 ----

func _draw_word_overlay(t: float) -> void:
	var w := VocabService.get_word(_level_index, _word_index)
	if w.is_empty():
		return
	var accent: Color = LEVEL_ACCENTS[_level_index % LEVEL_ACCENTS.size()]
	var e := clampf(_view_t, 0.0, 1.0)
	e = e * e * (3.0 - 2.0 * e)

	# 单词上方：进度条（只看当前 15 词小组，不显示数字文字）
	_draw_progress_bar(accent, e)
	if _celebrating:
		_draw_fireworks()
		return

	# 单词直接叠在场景里，带深色描影，保证在复杂背景上也清晰
	var word_disp := str(w["word"])
	var ease_w := clampf(_word_t, 0.0, 1.0)
	ease_w = ease_w * ease_w * (3.0 - 2.0 * ease_w)
	var slide_y := (1.0 - ease_w) * 14.0
	var wy := _word_center_y() + slide_y
	var ox := _feedback_shake_x()
	var max_w := W - 180.0
	var fs := 96
	while fs > 36 and word_font.get_string_size(word_disp, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > max_w:
		fs -= 4
	var tw := word_font.get_string_size(word_disp, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var asc := word_font.get_ascent(fs)
	var th := word_font.get_height(fs)
	var baseline := wy + asc - th * 0.5
	var wx := W * 0.5 + ox - tw * 0.5
	var wa := e * (0.25 + 0.75 * ease_w)
	# 深色柔光 + 单词自身的色相光晕
	_draw_glow(Vector2(W * 0.5 + ox, wy), minf(330.0, tw * 0.62 + 80.0), Color(0.01, 0.015, 0.03, 0.46 * wa))
	_draw_glow(Vector2(W * 0.5 + ox, wy), minf(270.0, tw * 0.55 + 60.0), Color(accent.r, accent.g, accent.b, 0.16 * wa))
	# 厚一点的深色描影（八个方向）
	for off in [Vector2(-3.0, 0.0), Vector2(3.0, 0.0), Vector2(0.0, 3.0), Vector2(0.0, -2.0), Vector2(-2.0, 2.0), Vector2(2.0, 2.0), Vector2(-2.0, -2.0), Vector2(2.0, -2.0), Vector2(0.0, 5.0)]:
		draw_string(word_font, Vector2(wx + off.x, baseline + off.y), word_disp, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.0, 0.0, 0.01, 0.58 * wa))
	draw_string(word_font, Vector2(wx, baseline), word_disp, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.995, 0.975, 0.92, wa))

	# 单词下方：小喇叭（只显示喇叭图标）+ 大拇指
	_draw_tts_icon(accent, e)
	_draw_thumb_icon_button(true, accent, t, e)
	_draw_thumb_icon_button(false, accent, t, e)
	_draw_feedback_overlay()

func _draw_progress_bar(accent: Color, alpha: float) -> void:
	var r := _progress_bar_rect()
	var grp := VocabService.group_of_word(_level_index, _word_index)
	var p := VocabService.group_progress_ratio(_level_index, grp)
	_draw_round(Rect2(r.position.x - 3.0, r.position.y - 3.0, r.size.x + 6.0, r.size.y + 6.0), Color(0.0, 0.0, 0.0, 0.26 * alpha), Color(0, 0, 0, 0), 7, 0)
	_draw_round(Rect2(r.position.x, r.position.y, r.size.x, r.size.y), Color(0.02, 0.03, 0.06, 0.56 * alpha), Color(0.88, 0.92, 1.0, 0.28 * alpha), 4, 1)
	if p > 0.0:
		var fw := maxf(r.size.y, r.size.x * p)
		_draw_round(Rect2(r.position.x, r.position.y, fw, r.size.y), Color(accent.r, accent.g, accent.b, 0.96 * alpha), Color(0, 0, 0, 0), 4, 0)
		_draw_glow(Vector2(r.position.x + fw, r.position.y + r.size.y * 0.5), 16.0 + 8.0 * _star_pulse, Color(accent.r, accent.g, accent.b, (0.55 + 0.25 * _star_pulse) * alpha))

## 一组 15 词完成：三枚礼花依次升空绽放（纯绘制，不依赖外部素材）
func _draw_fireworks() -> void:
	var t := _firework_t
	for b in _firework_bursts:
		var delay := float(b["delay"])
		var launch: Vector2 = b["launch"]
		var center: Vector2 = b["center"]
		var ld := float(b["launch_dur"])
		var launch_start := delay - ld
		if t >= launch_start and t < delay:
			var k := clampf((t - launch_start) / ld, 0.0, 1.0)
			var ke := 1.0 - pow(1.0 - k, 2.0)
			var pos := launch.lerp(center, ke)
			for j in 6:
				var kk := clampf(ke - float(j) * 0.055, 0.0, 1.0)
				var ppos := launch.lerp(center, kk)
				draw_circle(ppos, 3.0 - 0.35 * float(j), Color(1.0, 0.88, 0.58, (0.72 - 0.10 * float(j)) * minf(1.0, k * 3.0)))
			_draw_glow(pos, 28.0, Color(1.0, 0.86, 0.55, 0.55))
			draw_circle(pos, 3.5, Color(1.0, 0.97, 0.88, 0.98))
		var lt := t - delay
		if lt < 0.0:
			continue
		# 爆开瞬间的中心闪光
		if lt < 0.24:
			var fa := 1.0 - lt / 0.24
			_draw_glow(center, 90.0 + 65.0 * (lt / 0.24), Color(1.0, 0.94, 0.78, 0.55 * fa))
		# 一圈向外扩散的光环
		if bool(b["ring"]) and lt < 0.66:
			var rk := clampf(lt / 0.66, 0.0, 1.0)
			draw_arc(center, 10.0 + 105.0 * rk, 0.0, TAU, 48, Color(1.0, 0.92, 0.72, 0.38 * (1.0 - rk)), 2.0, true)
		for p in b["parts"]:
			var life := float(p["life"])
			if lt >= life:
				continue
			var u := clampf(lt / life, 0.0, 1.0)
			var vel: Vector2 = p["vel"]
			var grav := Vector2(0.0, 54.0)
			var pos := center + vel * lt + grav * 0.5 * lt * lt
			var pt := maxf(0.0, lt - 0.085)
			var prev := center + vel * pt + grav * 0.5 * pt * pt
			var fade := pow(1.0 - u, 1.25)
			var tw := 1.0
			if bool(p["twinkle"]):
				tw = 0.55 + 0.45 * sin(lt * 24.0 + float(p["phase"]))
			var col: Color = p["col"]
			var alpha := clampf(fade * tw, 0.0, 1.0)
			if alpha <= 0.01:
				continue
			var sz := float(p["size"])
			draw_line(prev, pos, Color(col.r, col.g, col.b, alpha * 0.55), maxf(1.0, sz * 0.8), true)
			draw_circle(pos, sz * (0.55 + 0.45 * fade), Color(col.r, col.g, col.b, alpha))
			if u < 0.25:
				_draw_glow(pos, 10.0 + sz * 4.0, Color(col.r, col.g, col.b, alpha * 0.32))

func _draw_tts_icon(accent: Color, alpha: float) -> void:
	var c := _tts_center()
	var pressed := _pressed_btn == "tts" and _press_t < 1.0
	var sc := 1.0 - 0.10 * sin(clampf(_press_t, 0.0, 1.0) * PI)
	var col := Color(0.96, 0.94, 0.88, 0.96 * alpha) if _tts_available else Color(0.62, 0.68, 0.76, 0.60 * alpha)
	if _tts_speaking and _tts_available:
		col = Color(accent.r, accent.g, accent.b, 0.98 * alpha)
	_draw_glow(c, 32.0 * sc, Color(0.0, 0.0, 0.0, 0.34 * alpha))
	_draw_speaker(c, col, 1.22 * sc, _tts_speaking and _tts_available)
	if pressed:
		draw_arc(c, 22.0 + 8.0 * _press_t, 0.0, TAU, 32, Color(col.r, col.g, col.b, 0.35 * (1.0 - _press_t)), 1.6, true)

func _draw_speaker(center: Vector2, col: Color, sc: float, waves: bool) -> void:
	var pts := PackedVector2Array([
		center + Vector2(-13.0, -5.0) * sc,
		center + Vector2(-7.0, -5.0) * sc,
		center + Vector2(1.0, -12.0) * sc,
		center + Vector2(1.0, 12.0) * sc,
		center + Vector2(-7.0, 5.0) * sc,
		center + Vector2(-13.0, 5.0) * sc,
	])
	draw_colored_polygon(pts, col)
	if waves:
		var wob := 0.5 + 0.5 * sin(_anim_t * 7.0)
		draw_arc(center + Vector2(2.0, 0.0) * sc, 9.0 * sc, -0.72, 0.72, 12, Color(col.r, col.g, col.b, 0.55 + 0.4 * wob), 2.0 * sc, true)
		draw_arc(center + Vector2(2.0, 0.0) * sc, 15.0 * sc, -0.72, 0.72, 16, Color(col.r, col.g, col.b, 0.30 + 0.3 * (1.0 - wob)), 2.0 * sc, true)
	else:
		draw_arc(center + Vector2(2.0, 0.0) * sc, 9.0 * sc, -0.72, 0.72, 12, Color(col.r, col.g, col.b, col.a * 0.55), 2.0 * sc, true)

func _draw_thumb_icon_button(up: bool, accent: Color, t: float, alpha: float) -> void:
	var center := _thumb_pos(up)
	var is_pressed := _feedback != "" and ((_feedback == "up" and up) or (_feedback == "down" and not up))
	var is_press_anim := _pressed_btn == ("up" if up else "down") and _press_t < 1.0
	var sc := 1.05
	if is_pressed:
		var k := clampf(_feedback_t / 0.28, 0.0, 1.0)
		sc = 1.05 + 0.12 * sin(k * PI) - 0.04 * k
	elif is_press_anim:
		sc = 1.05 - 0.07 * sin(clampf(_press_t, 0.0, 1.0) * PI)
	var base_col := Color(0.95, 0.97, 1.0, 0.96 * alpha) if up else Color(0.92, 0.94, 0.98, 0.96 * alpha)
	var active_col := Color(0.55, 0.96, 0.66) if up else Color(1.0, 0.60, 0.50)
	var col := base_col
	if is_pressed:
		col = Color(active_col.r, active_col.g, active_col.b, 0.98 * alpha)
	elif _hover_btn == ("up" if up else "down"):
		col = Color(1.0, 0.98, 0.92, 0.98 * alpha)
	_draw_glow(center, 50.0 * sc, Color(0.0, 0.0, 0.0, 0.36 * alpha))
	if is_pressed:
		var k2 := clampf(_feedback_t / FEEDBACK_DUR, 0.0, 1.0)
		_draw_glow(center, 72.0, Color(active_col.r, active_col.g, active_col.b, 0.26 * (1.0 - k2)))
		draw_arc(center, 36.0 + 38.0 * k2, 0.0, TAU, 48, Color(active_col.r, active_col.g, active_col.b, 0.62 * (1.0 - k2)), 2.8, true)
		draw_arc(center, 36.0 + 16.0 * k2, 0.0, TAU, 48, Color(active_col.r, active_col.g, active_col.b, 0.34 * (1.0 - k2)), 1.6, true)
	_draw_thumb_icon(center, up, col, sc)

func _draw_thumb_icon(center: Vector2, up: bool, col: Color, sc: float) -> void:
	var sy := 1.0 if up else -1.0
	var pts_data := [
		Vector2(-16.0, 4.0), Vector2(-16.0, -4.0), Vector2(-11.0, -6.0), Vector2(-8.0, -23.0),
		Vector2(-2.0, -31.0), Vector2(7.0, -31.0), Vector2(10.0, -25.0), Vector2(6.0, -12.0),
		Vector2(19.0, -10.0), Vector2(26.0, -3.0), Vector2(26.0, 10.0), Vector2(20.0, 21.0),
		Vector2(4.0, 25.0), Vector2(-10.0, 23.0), Vector2(-16.0, 17.0),
	]
	var pts := PackedVector2Array()
	for p in pts_data:
		pts.append(center + Vector2(p.x, p.y * sy) * sc)
	draw_colored_polygon(pts, Color(col.r, col.g, col.b, 0.14))
	var outline := pts.duplicate()
	outline.append(pts[0])
	draw_polyline(outline, col, 2.6 * sc, true)
	var f1: Vector2 = center + Vector2(4.0, 1.0 * sy) * sc
	var f2: Vector2 = center + Vector2(19.0, 1.0 * sy) * sc
	draw_line(f1, f2, Color(col.r, col.g, col.b, col.a * 0.5), 2.0 * sc, true)
	var f3: Vector2 = center + Vector2(4.0, 9.0 * sy) * sc
	var f4: Vector2 = center + Vector2(18.0, 9.0 * sy) * sc
	draw_line(f3, f4, Color(col.r, col.g, col.b, col.a * 0.4), 1.6 * sc, true)
	var cc: Vector2 = center + Vector2(-24.0, 8.0 * sy) * sc
	draw_rect(Rect2(cc.x - 5.0 * sc, cc.y - 18.0 * sc, 10.0 * sc, 36.0 * sc), col, false, 2.5 * sc)

func _draw_feedback_overlay() -> void:
	if _feedback == "":
		return
	var up := _feedback == "up"
	var k := clampf(_feedback_t / FEEDBACK_DUR, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - k, 3.0)
	var col := Color(0.70, 0.96, 0.78) if up else Color(1.0, 0.66, 0.56)
	for p in _particles:
		var age := float(p["age"])
		var life := float(p["life"])
		var a := clampf(1.0 - age / life, 0.0, 1.0)
		var pc: Color = p["col"]
		var pp: Vector2 = p["pos"]
		var sz := float(p["size"]) * (0.6 + 0.6 * a)
		if bool(p["diamond"]):
			draw_colored_polygon(_star_points(pp, sz * 1.8, sz * 0.45, 4, 0.0), Color(pc.r, pc.g, pc.b, a))
		else:
			draw_circle(pp, sz, Color(pc.r, pc.g, pc.b, a))
	if up:
		# 向上时星星位置同步轻轻亮一下
		var c := _star_pos(_level_index)
		draw_arc(c, 24.0 + 18.0 * e, 0.0, TAU, 32, Color(col.r, col.g, col.b, 0.42 * (1.0 - k)), 1.6, true)

# ---- 点击词库星时的淡入淡出提示 ----

func _draw_toast() -> void:
	if _toast_t >= TOAST_DUR or _toast_text == "":
		return
	var fade_in := clampf(_toast_t / 0.18, 0.0, 1.0)
	var fade_out := clampf((TOAST_DUR - _toast_t) / 0.55, 0.0, 1.0)
	var a := minf(fade_in, fade_out)
	if a <= 0.0:
		return
	var fs := 14
	var tw := font.get_string_size(_toast_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var pw := tw + 44.0
	var ph := 34.0
	var px := (W - pw) * 0.5
	var py := 150.0 + (1.0 - fade_in) * 6.0
	var tc := _toast_color
	_draw_round(Rect2(px, py, pw, ph), Color(0.03, 0.05, 0.09, 0.80 * a), Color(tc.r, tc.g, tc.b, 0.55 * a), 17, 1)
	_draw_text_center(font, _toast_text, W * 0.5, py + 22.0, fs, Color(0.98, 0.96, 0.90, a))