extends Control
## 星词汇 · Word Sky
## 夜空里有四颗 CEFR 词库星（A1 / A2 / B1 / B2）：
##  - 掌握一个词库的全部单词后，才解锁下一颗星
##  - 玩家越掌握一个词库，对应星星越亮
##  - 点击星星进入单词卡：进度在单词上方，拇指向上=记住了（收进掌握词库，不再出现），向下=没记住（稍后再出现）
##  - 单词可用系统 TTS 朗读；按键/触摸都有反馈动画

const MENU_SCENE := "res://menu.tscn"
const VIEW_SKY := 0
const VIEW_STUDY := 1
const FEEDBACK_DUR := 0.58

const LEVEL_ACCENTS := [
	Color(0.74, 0.88, 1.0),
	Color(1.0, 0.86, 0.64),
	Color(0.84, 0.79, 1.0),
	Color(1.0, 0.78, 0.74),
]

var W := 720.0
var H := 1280.0
var font: SystemFont
var title_font: SystemFont
var word_font: SystemFont

var _bg_tex: GradientTexture2D
var _glow_tex: GradientTexture2D
var _bg_stars: Array = []
var _anim_t := 0.0
var _view := VIEW_SKY
var _view_t := 1.0
var _level_index := 0
var _word_index := 0
var _word_t := 1.0

var _pressed_btn := ""
var _press_t := 1.0
var _hover_btn := ""
var _hover_star := -1

var _feedback := ""
var _feedback_t := 0.0
var _feedback_pos := Vector2.ZERO
var _particles: Array = []
var _star_pulse := 0.0
var _toast_text := ""
var _toast_t := 9.0
var _toast_color := Color(0.95, 0.80, 0.56)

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
	mouse_filter = Control.MOUSE_FILTER_STOP
	var vs := get_viewport_rect().size
	W = vs.x
	H = vs.y
	_build_fonts()
	_build_assets()
	_refresh_tts_voices()
	_parse_debug_args()
	if _debug_shot != "":
		_run_debug_shot()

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
	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(0.020, 0.036, 0.080),
		Color(0.035, 0.060, 0.118),
		Color(0.052, 0.062, 0.106),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.56, 1.0])
	_bg_tex = GradientTexture2D.new()
	_bg_tex.gradient = grad
	_bg_tex.width = 8
	_bg_tex.height = 256
	_bg_tex.fill_from = Vector2(0.0, 0.0)
	_bg_tex.fill_to = Vector2(0.0, 1.0)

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

	var rng := RandomNumberGenerator.new()
	rng.seed = 20261228
	for i in 86:
		_bg_stars.append({
			"pos": Vector2(rng.randf_range(12.0, W - 12.0), rng.randf_range(16.0, H * 0.90)),
			"r": rng.randf_range(0.6, 2.0),
			"base": rng.randf_range(0.10, 0.38),
			"amp": rng.randf_range(0.06, 0.24),
			"speed": rng.randf_range(0.35, 1.25),
			"phase": rng.randf_range(0.0, TAU),
			"warm": rng.randf() < 0.34,
		})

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
		elif _debug_click == "down":
			_press_thumb(false)
			await get_tree().create_timer(0.18).timeout
		elif _debug_click == "locked":
			_feedback = ""
			_show_toast("先完全掌握 A1 入门，才能点亮 A2 初级", Color(1.0, 0.72, 0.56))
			await get_tree().create_timer(0.25).timeout
		else:
			await get_tree().create_timer(_debug_wait).timeout
	else:
		await get_tree().create_timer(_debug_wait).timeout
		if _debug_click == "locked":
			_show_toast("先完全掌握 A1 入门，才能点亮 A2 初级", Color(1.0, 0.72, 0.56))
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
	_anim_t += dt
	_view_t = minf(1.0, _view_t + dt / 0.32)
	_word_t = minf(1.0, _word_t + dt / 0.30)
	_press_t = minf(1.0, _press_t + dt / 0.16)
	_toast_t += dt
	if _star_pulse > 0.0:
		_star_pulse = maxf(0.0, _star_pulse - dt * 1.2)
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
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_go_back()
		return
	if event is InputEventScreenTouch and event.pressed:
		_handle_tap(event.position)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not DisplayServer.is_touchscreen_available():
			_handle_tap(event.position)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()

func _handle_tap(pos: Vector2) -> void:
	if _feedback != "":
		return
	var back := _back_rect()
	if back.has_point(pos):
		_go_back()
		return
	if _view == VIEW_SKY:
		for i in VocabService.level_count():
			var c := _star_pos(i)
			if pos.distance_to(c) <= 74.0:
				if VocabService.is_unlocked(i):
					_open_level(i)
				else:
					var prev_id := VocabService.level_id(i - 1) if i > 0 else ""
					var prev_title := ""
					if i > 0 and i - 1 < VocabService.levels.size():
						prev_title = str(VocabService.levels[i - 1]["title"])
					_show_toast("先完全掌握 %s，才能点亮 %s" % [prev_title, str(VocabService.levels[i]["title"])], Color(1.0, 0.72, 0.56))
					_pressed_btn = "star_locked"
					_press_t = 0.0
					_toast_t = 0.0
				return
		return
	# 学习视图
	if _is_complete_view():
		if _complete_primary_rect().has_point(pos):
			if _next_level_index() >= 0:
				_open_level(_next_level_index())
			else:
				_go_back()
			return
		if _complete_secondary_rect().has_point(pos):
			_go_back()
			return
		return
	if _tts_rect().has_point(pos):
		_pressed_btn = "tts"
		_press_t = 0.0
		_speak_current()
		return
	if _thumb_rect(true).has_point(pos):
		_press_thumb(true)
		return
	if _thumb_rect(false).has_point(pos):
		_press_thumb(false)
		return

func _go_back() -> void:
	if _view == VIEW_STUDY:
		_tts_stop()
		_feedback = ""
		_particles.clear()
		_view = VIEW_SKY
		_view_t = 0.0
	else:
		_tts_stop()
		get_tree().change_scene_to_file(MENU_SCENE)

func _open_level(idx: int) -> void:
	if idx < 0 or idx >= VocabService.level_count():
		return
	if not VocabService.is_unlocked(idx):
		return
	_tts_stop()
	_level_index = idx
	_view = VIEW_STUDY
	_view_t = 0.0
	_feedback = ""
	_particles.clear()
	_toast_t = 9.0
	_word_index = VocabService.ensure_cursor_word(idx)
	_word_t = 0.0
	_word_anim_reset()

func _word_anim_reset() -> void:
	_word_t = 0.0

func _is_complete_view() -> bool:
	return VocabService.remaining_count(_level_index) <= 0

func _next_level_index() -> int:
	var n := _level_index + 1
	if n < VocabService.level_count() and VocabService.is_unlocked(n):
		return n
	return -1

func _press_thumb(up: bool) -> void:
	if _feedback != "" or _is_complete_view() or _word_index < 0:
		return
	var w := VocabService.get_word(_level_index, _word_index)
	if w.is_empty():
		return
	_tts_stop()
	_feedback = "up" if up else "down"
	_feedback_t = 0.0
	_feedback_pos = _thumb_pos(up)
	_pressed_btn = "up" if up else "down"
	_press_t = 0.0
	_spawn_particles(up, _feedback_pos)
	if up:
		VocabService.mark_mastered(_level_index, str(w["key"]))
		_star_pulse = 1.0
	else:
		pass

func _finish_feedback() -> void:
	var kind := _feedback
	_feedback = ""
	_pressed_btn = ""
	_particles.clear()
	if kind == "up":
		_word_index = VocabService.advance_after_mastered(_level_index, _word_index)
	elif kind == "down":
		_word_index = VocabService.advance_after_miss(_level_index, _word_index)
	_word_t = 0.0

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

func _star_pos(i: int) -> Vector2:
	var top := 292.0
	var bottom := H - 336.0
	var row1 := top + (bottom - top) * 0.24
	var row2 := top + (bottom - top) * 0.72
	match i:
		0:
			return Vector2(W * 0.25, row1)
		1:
			return Vector2(W * 0.75, row1)
		2:
			return Vector2(W * 0.27, row2)
		_:
			return Vector2(W * 0.73, row2)

func _back_rect() -> Rect2:
	return Rect2(22.0, 30.0, 114.0, 48.0)

func _card_rect() -> Rect2:
	var extra := maxf(0.0, H - 1280.0) * 0.22
	var cw := minf(W - 64.0, 640.0)
	var ch := clampf(H * 0.49, 500.0, 640.0)
	return Rect2((W - cw) * 0.5, 228.0 + extra, cw, ch)

func _thumb_pos(up: bool) -> Vector2:
	var cr := _card_rect()
	return Vector2(W * 0.5 + (-134.0 if up else 134.0), cr.end.y + 88.0)

func _thumb_rect(up: bool) -> Rect2:
	var c := _thumb_pos(up)
	return Rect2(c.x - 68.0, c.y - 66.0, 136.0, 162.0)

func _tts_rect() -> Rect2:
	var cr := _card_rect()
	return Rect2(W * 0.5 - 78.0, cr.end.y - 94.0, 156.0, 46.0)

func _complete_primary_rect() -> Rect2:
	var cr := _card_rect()
	return Rect2(W * 0.5 - 152.0, cr.end.y - 164.0, 304.0, 54.0)

func _complete_secondary_rect() -> Rect2:
	var cr := _card_rect()
	return Rect2(W * 0.5 - 112.0, cr.end.y - 94.0, 224.0, 44.0)

func _feedback_shake_x() -> float:
	if _feedback != "down":
		return 0.0
	var k := clampf(_feedback_t / FEEDBACK_DUR, 0.0, 1.0)
	return sin(_feedback_t * 52.0) * 7.0 * (1.0 - k) * (1.0 - k)

# ---------- 绘制 ----------

func _draw() -> void:
	var t := _anim_t
	_draw_background(t)
	if _view == VIEW_SKY:
		_draw_sky_view(t)
	else:
		_draw_study_view(t)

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

func _draw_background(t: float) -> void:
	if _bg_tex != null:
		draw_texture_rect(_bg_tex, Rect2(0.0, 0.0, W, H), false)
	else:
		draw_rect(Rect2(0.0, 0.0, W, H), Color(0.03, 0.05, 0.10, 1.0))
	_draw_glow(Vector2(W * 0.18, H * 0.12), 380.0, Color(0.20, 0.34, 0.66, 0.15))
	_draw_glow(Vector2(W * 0.88, H * 0.44), 440.0, Color(0.40, 0.28, 0.56, 0.09))
	_draw_glow(Vector2(W * 0.46, H * 0.96), 520.0, Color(0.52, 0.36, 0.28, 0.11))

	for st in _bg_stars:
		var tw := sin(t * float(st["speed"]) + float(st["phase"]))
		var a := clampf(float(st["base"]) + tw * float(st["amp"]), 0.04, 0.68)
		var pos: Vector2 = st["pos"]
		var r := float(st["r"])
		var col := Color(0.98, 0.90, 0.76, a) if bool(st["warm"]) else Color(0.80, 0.88, 1.0, a)
		draw_circle(pos, r, col)
		if r > 1.7:
			var ray := 4.0 + 2.0 * (0.5 + 0.5 * tw)
			draw_line(pos - Vector2(ray, 0.0), pos + Vector2(ray, 0.0), Color(col.r, col.g, col.b, a * 0.42), 1.0, true)
			draw_line(pos - Vector2(0.0, ray), pos + Vector2(0.0, ray), Color(col.r, col.g, col.b, a * 0.42), 1.0, true)

	# 底部远山剪影，让夜空有落点
	var far := PackedVector2Array()
	far.append(Vector2(0.0, H))
	for x in range(0, int(W) + 1, 24):
		var y := (H - 132.0) + sin(float(x) * 0.012 + 0.7) * 18.0 + sin(float(x) * 0.033) * 5.0
		far.append(Vector2(float(x), y))
	far.append(Vector2(W, H))
	draw_colored_polygon(far, Color(0.045, 0.065, 0.108, 0.72))
	var near := PackedVector2Array()
	near.append(Vector2(0.0, H))
	for x in range(0, int(W) + 1, 24):
		var y2 := (H - 68.0) + sin(float(x) * 0.011 + 2.3) * 13.0 + sin(float(x) * 0.027 + 0.6) * 4.0
		near.append(Vector2(float(x), y2))
	near.append(Vector2(W, H))
	draw_colored_polygon(near, Color(0.028, 0.040, 0.068, 0.86))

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

func _draw_sky_view(t: float) -> void:
	var rv := clampf(_view_t, 0.0, 1.0)
	var e := rv * rv * (3.0 - 2.0 * rv)
	var yo := (1.0 - e) * 16.0

	# 返回菜单
	_draw_back_pill("‹ 菜单")

	# 标题区
	_draw_text_center(font, "S Y M B I O   ·   W O R D   S K Y", W * 0.5, 112.0 + yo, 12, Color(0.80, 0.72, 0.58, 0.86))
	_draw_text_center(title_font, "星词汇", W * 0.5, 170.0 + yo, 52, Color(0.985, 0.955, 0.885, 0.98))
	var breath := 0.72 + 0.16 * sin(t * 0.8)
	_draw_text_center(font, "每掌握一个单词，夜空里的星就会亮一点", W * 0.5, 208.0 + yo, 15, Color(0.70, 0.79, 0.92, breath))

	# 星座连线
	var pts: Array = []
	for i in VocabService.level_count():
		pts.append(_star_pos(i))
	if pts.size() >= 4:
		var links := [[0, 1], [1, 3], [3, 2], [2, 0], [0, 3]]
		for ln in links:
			var a: Vector2 = pts[int(ln[0])]
			var b: Vector2 = pts[int(ln[1])]
			draw_line(a + Vector2(0.0, yo), b + Vector2(0.0, yo), Color(0.70, 0.78, 0.95, 0.10 + 0.035 * sin(t * 0.7)), 1.2, true)

	for i in VocabService.level_count():
		_draw_level_star(i, t, yo, e)

	# 底部总进度与提示
	var pr := Rect2(42.0, H - 252.0, W - 84.0, 154.0)
	_draw_round(pr, Color(0.045, 0.068, 0.118, 0.80), Color(0.76, 0.83, 0.95, 0.14), 22, 1)
	var all_m := VocabService.total_all_mastered()
	var all_t := VocabService.total_all_words()
	var pct := 0.0 if all_t <= 0 else float(all_m) / float(all_t)
	draw_string(font, Vector2(pr.position.x + 24.0, pr.position.y + 38.0), "词汇星座进度", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.94, 0.84, 0.66, 0.92))
	var cnt := "已掌握 %d / %d" % [all_m, all_t]
	var cw := font.get_string_size(cnt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	draw_string(font, Vector2(pr.end.x - 24.0 - cw, pr.position.y + 38.0), cnt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.82, 0.88, 0.96, 0.88))
	var bar := Rect2(pr.position.x + 24.0, pr.position.y + 52.0, pr.size.x - 48.0, 9.0)
	_draw_round(bar, Color(0.60, 0.70, 0.86, 0.13), Color(0, 0, 0, 0), 4, 0)
	if pct > 0.0:
		_draw_round(Rect2(bar.position.x, bar.position.y, maxf(9.0, bar.size.x * pct), bar.size.y), Color(0.96, 0.82, 0.58, 0.94), Color(0, 0, 0, 0), 4, 0)
		_draw_glow(Vector2(bar.position.x + maxf(9.0, bar.size.x * pct), bar.position.y + 4.5), 14.0, Color(1.0, 0.86, 0.60, 0.55))
	var hint := "点击星星开始背单词 · 完全掌握一个词库后解锁下一颗星"
	var hint_col := Color(0.62, 0.71, 0.84, 0.86)
	if _toast_t < 3.2 and _toast_text != "":
		var fade := clampf(minf(_toast_t / 0.18, (3.2 - _toast_t) / 0.35), 0.0, 1.0)
		hint = _toast_text
		hint_col = Color(_toast_color.r, _toast_color.g, _toast_color.b, 0.95 * fade)
	_draw_text_center(font, hint, W * 0.5, pr.position.y + 108.0, 13, hint_col)

func _draw_level_star(i: int, t: float, yo: float, rv: float) -> void:
	if i < 0 or i >= VocabService.level_count():
		return
	var lv: Dictionary = VocabService.levels[i]
	var unlocked := VocabService.is_unlocked(i)
	var p := VocabService.progress_ratio(i)
	var accent: Color = LEVEL_ACCENTS[i % LEVEL_ACCENTS.size()]
	var center := _star_pos(i) + Vector2(0.0, yo)
	var full := unlocked and VocabService.is_complete(i)
	var pulse := 0.86 + 0.14 * sin(t * 1.35 + float(i) * 1.7)
	var hover := _hover_star == i

	if not unlocked:
		var dim := Color(0.48, 0.56, 0.70)
		_draw_glow(center, 92.0, Color(0.38, 0.48, 0.68, 0.14))
		_draw_glow(center, 52.0, Color(0.45, 0.56, 0.76, 0.12))
		draw_arc(center, 58.0, 0.0, TAU, 64, Color(0.55, 0.64, 0.78, 0.16), 2.5, true)
		var outer := 30.0
		var rot := -PI * 0.5 + sin(t * 0.4 + i) * 0.03
		draw_colored_polygon(_star_points(center, outer, outer * 0.44, 5, rot), Color(dim.r, dim.g, dim.b, 0.62))
		draw_colored_polygon(_star_points(center, outer * 0.55, outer * 0.24, 5, rot), Color(0.74, 0.81, 0.92, 0.32))
		# 小锁徽标放在星角旁，不挡住整颗星
		var badge := center + Vector2(21.0, -21.0)
		draw_circle(badge, 16.0, Color(0.035, 0.05, 0.09, 0.94))
		draw_arc(badge, 16.0, 0.0, TAU, 32, Color(0.66, 0.75, 0.90, 0.50), 1.6, true)
		_draw_lock(badge, Color(0.82, 0.87, 0.96, 0.94), 0.74)
		_draw_star_labels(i, center, accent, p, false, 0.62)
		return

	# 解锁星：亮度随掌握进度 p 增加
	var bright := 0.55 + 0.45 * pow(p, 0.72)
	var halo_r := (66.0 + 38.0 * p + (10.0 if hover else 0.0)) * (0.94 + 0.06 * pulse)
	_draw_glow(center, halo_r * 2.15, Color(accent.r, accent.g, accent.b, (0.10 + 0.26 * p) * pulse))
	_draw_glow(center, halo_r * 1.16, Color(accent.r, accent.g, accent.b, (0.18 + 0.34 * p) * pulse))
	if full:
		var extra := 0.5 + 0.5 * sin(t * 2.1 + i)
		_draw_glow(center, 132.0 + 14.0 * extra, Color(1.0, 0.86, 0.60, 0.16 + 0.10 * extra))
	elif _star_pulse > 0.0 and _level_index == i:
		_draw_glow(center, 120.0, Color(accent.r, accent.g, accent.b, 0.18 * _star_pulse))

	# 进度环
	var ring_r := 58.0
	draw_arc(center, ring_r, 0.0, TAU, 64, Color(0.70, 0.80, 0.96, 0.14), 2.5, true)
	if p > 0.004:
		draw_arc(center, ring_r, -PI * 0.5, -PI * 0.5 + TAU * p, 64, Color(accent.r, accent.g, accent.b, 0.88), 4.0, true)
		var ang := -PI * 0.5 + TAU * p
		var dot := center + Vector2(cos(ang), sin(ang)) * ring_r
		draw_circle(dot, 4.2, Color(1.0, 0.95, 0.82, 0.95))
		_draw_glow(dot, 16.0, Color(accent.r, accent.g, accent.b, 0.42))

	# 星芒
	var ray_len := 38.0 + 30.0 * p + (8.0 if hover else 0.0)
	for k in 4:
		var ang2 := float(k) * PI * 0.5 + PI * 0.25
		var d := Vector2(cos(ang2), sin(ang2))
		draw_line(center + d * 22.0, center + d * ray_len, Color(accent.r, accent.g, accent.b, 0.16 + 0.24 * p), 1.8, true)
	if full:
		for k in 4:
			var ang3 := float(k) * PI * 0.5 + sin(t * 0.6 + i) * 0.12
			var d3 := Vector2(cos(ang3), sin(ang3))
			draw_line(center + d3 * 22.0, center + d3 * 72.0, Color(1.0, 0.90, 0.68, 0.30), 1.6, true)

	# 五角星本体
	var outer := 30.0 + 5.0 * p + (2.5 if hover else 0.0)
	var rot := -PI * 0.5 + sin(t * 0.55 + i * 1.3) * 0.04
	var star_col := Color(accent.r, accent.g, accent.b, 0.62 + 0.38 * bright)
	draw_colored_polygon(_star_points(center, outer, outer * 0.44, 5, rot), star_col)
	draw_colored_polygon(_star_points(center, outer * 0.58, outer * 0.25, 5, rot), Color(1.0, 0.97, 0.88, 0.48 + 0.44 * p))
	draw_circle(center, 4.5 + 2.5 * p, Color(1.0, 0.99, 0.94, 0.85 + 0.15 * p))
	if full:
		# 完全掌握：环绕的小星点
		for k in 6:
			var a2 := t * 0.6 + float(k) * TAU / 6.0
			var sp := center + Vector2(cos(a2), sin(a2)) * (68.0 + 4.0 * sin(t * 1.7 + k))
			draw_circle(sp, 2.4, Color(1.0, 0.90, 0.64, 0.78))

	_draw_star_labels(i, center, accent, p, true, 1.0, full)

func _draw_star_labels(i: int, center: Vector2, accent: Color, p: float, unlocked: bool, dim_alpha: float, full: bool = false) -> void:
	var lv: Dictionary = VocabService.levels[i]
	var id := str(lv["id"])
	var stage := str(lv["stage"])
	var title := "%s · %s" % [id, stage]
	var title_col := Color(0.98, 0.95, 0.88, dim_alpha) if unlocked else Color(0.60, 0.68, 0.80, dim_alpha)
	_draw_text_center(title_font, title, center.x, center.y + 91.0, 23, title_col)
	if not unlocked:
		var need := "未解锁"
		if i > 0:
			need = "未解锁 · 先掌握 %s" % VocabService.level_id(i - 1)
		_draw_text_center(font, need, center.x, center.y + 115.0, 13, Color(0.62, 0.70, 0.83, 0.72))
	else:
		var cnt := "已掌握 %d / %d" % [VocabService.mastered_count(i), VocabService.total_words(i)]
		var ccol := Color(accent.r, accent.g, accent.b, 0.94) if not full else Color(1.0, 0.90, 0.66, 0.98)
		_draw_text_center(font, cnt, center.x, center.y + 115.0, 14, ccol)
	_draw_text_center(font, str(lv["desc"]), center.x, center.y + 137.0, 12, Color(0.62, 0.71, 0.84, 0.74 if unlocked else 0.46))

func _draw_back_pill(label: String) -> void:
	var r := _back_rect()
	_draw_round(r, Color(0.07, 0.10, 0.16, 0.62), Color(0.80, 0.86, 0.96, 0.18), 22, 1)
	_draw_text_center(font, label, r.position.x + r.size.x * 0.5, r.position.y + 30.0, 15, Color(0.86, 0.91, 0.98, 0.92))

func _draw_lock(center: Vector2, col: Color, sc: float) -> void:
	# 锁梁
	draw_arc(center + Vector2(0.0, -6.0) * sc, 6.5 * sc, PI, TAU, 16, col, 2.6 * sc, true)
	draw_line(center + Vector2(-6.5, -6.0) * sc, center + Vector2(-6.5, 0.0) * sc, col, 2.6 * sc, true)
	draw_line(center + Vector2(6.5, -6.0) * sc, center + Vector2(6.5, 0.0) * sc, col, 2.6 * sc, true)
	# 锁身
	draw_rect(Rect2(center + Vector2(-10.5, -1.0) * sc, Vector2(21.0, 16.0) * sc), Color(0.05, 0.07, 0.12, 0.92))
	draw_rect(Rect2(center + Vector2(-10.5, -1.0) * sc, Vector2(21.0, 16.0) * sc), col, false, 2.2 * sc)
	draw_circle(center + Vector2(0.0, 6.0) * sc, 2.2 * sc, col)

func _draw_study_view(t: float) -> void:
	var cr := _card_rect()
	var lv: Dictionary = VocabService.levels[_level_index]
	var accent: Color = LEVEL_ACCENTS[_level_index % LEVEL_ACCENTS.size()]
	var id := str(lv["id"])
	var stage := str(lv["stage"])
	var rv := clampf(_view_t, 0.0, 1.0)
	var e := rv * rv * (3.0 - 2.0 * rv)
	var yo := (1.0 - e) * 16.0

	_draw_back_pill("‹ 星座")
	_draw_text_center(title_font, "%s · %s" % [id, stage], W * 0.5, 64.0 + yo, 23, Color(0.985, 0.955, 0.885, 0.98))
	_draw_text_center(font, str(lv["desc"]), W * 0.5, 98.0 + yo, 13, Color(0.68, 0.77, 0.90, 0.88))

	# 单词上方：已掌握 / 未掌握 + 进度条
	var mastered := VocabService.mastered_count(_level_index)
	var total := VocabService.total_words(_level_index)
	var remain := maxi(0, total - mastered)
	var p := VocabService.progress_ratio(_level_index)
	var p_top := 130.0 + yo
	var left_txt := "已掌握 %d" % mastered
	var right_txt := "未掌握 %d" % remain
	draw_string(font, Vector2(52.0, p_top), left_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.98, 0.86, 0.62, 0.96))
	var rw := font.get_string_size(right_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	draw_string(font, Vector2(W - 52.0 - rw, p_top), right_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.70, 0.80, 0.94, 0.90))
	var bar := Rect2(52.0, p_top + 14.0, W - 104.0, 10.0)
	_draw_round(bar, Color(0.62, 0.72, 0.88, 0.14), Color(0, 0, 0, 0), 5, 0)
	if p > 0.0:
		var fill_w := maxf(10.0, bar.size.x * p)
		_draw_round(Rect2(bar.position.x, bar.position.y, fill_w, bar.size.y), Color(accent.r, accent.g, accent.b, 0.92), Color(0, 0, 0, 0), 5, 0)
		_draw_glow(Vector2(bar.position.x + fill_w, bar.position.y + 5.0), 18.0 + 10.0 * _star_pulse, Color(accent.r, accent.g, accent.b, 0.55 + 0.25 * _star_pulse))
	_draw_text_center(font, "掌握进度 %.1f%% · 共 %d 词" % [p * 100.0, total], W * 0.5, p_top + 50.0, 12, Color(0.64, 0.73, 0.87, 0.82))

	if _is_complete_view():
		_draw_complete_view(t, cr, accent, yo)
	else:
		_draw_word_view(t, cr, accent, yo)
	_draw_feedback_overlay()
	_draw_study_hint()

func _draw_word_view(t: float, cr: Rect2, accent: Color, yo: float) -> void:
	var w := VocabService.get_word(_level_index, _word_index)
	if w.is_empty():
		return
	var ox := _feedback_shake_x()
	var cr2 := Rect2(cr.position.x + ox, cr.position.y + yo, cr.size.x, cr.size.y)
	var p := VocabService.progress_ratio(_level_index)
	var full := VocabService.is_complete(_level_index)
	var pulse := 0.86 + 0.14 * sin(t * 1.4)

	# 卡片外发光与玻璃质感
	_draw_glow(cr2.get_center(), cr2.size.x * 0.78, Color(accent.r, accent.g, accent.b, 0.12 + 0.12 * p + 0.12 * _star_pulse))
	_draw_round(Rect2(cr2.position.x, cr2.position.y + 10.0, cr2.size.x, cr2.size.y), Color(0.0, 0.0, 0.0, 0.24), Color(0, 0, 0, 0), 30, 0)
	_draw_round(cr2, Color(0.055, 0.080, 0.132, 0.88), Color(accent.r, accent.g, accent.b, 0.30 + 0.22 * p + 0.18 * _star_pulse), 30, 1)
	_draw_round(cr2.grow(-11.0), Color(0.10, 0.14, 0.21, 0.22), Color(0.86, 0.90, 0.98, 0.08), 22, 1)
	# 四角小星饰
	for corner in [Vector2(28.0, 28.0), Vector2(cr2.end.x - 28.0, cr2.position.y + 28.0), Vector2(cr2.position.x + 28.0, cr2.end.y - 28.0), Vector2(cr2.end.x - 28.0, cr2.end.y - 28.0)]:
		draw_colored_polygon(_star_points(corner, 5.0, 2.0, 4, 0.0), Color(accent.r, accent.g, accent.b, 0.42))

	# 顶部小标
	_draw_text_center(font, "O X F O R D   3 0 0 0   ·   C E F R   %s" % VocabService.level_id(_level_index), W * 0.5 + ox, cr2.position.y + 42.0, 11, Color(0.82, 0.74, 0.60, 0.78))

	# 反馈提示条（卡片顶部）
	if _feedback != "":
		var fk := clampf(_feedback_t / FEEDBACK_DUR, 0.0, 1.0)
		var fa := clampf(minf(_feedback_t / 0.10, (FEEDBACK_DUR - _feedback_t) / 0.18), 0.0, 1.0)
		var up := _feedback == "up"
		var chip_col := Color(0.22, 0.36, 0.28, 0.92 * fa) if up else Color(0.42, 0.22, 0.20, 0.92 * fa)
		var border := Color(0.72, 0.96, 0.78, 0.72 * fa) if up else Color(1.0, 0.68, 0.58, 0.72 * fa)
		var msg := "✦  记住了 · 已收进掌握词库" if up else "还没记住 · 稍后再遇见它"
		var cw := font.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 48.0
		var chip := Rect2(W * 0.5 + ox - cw * 0.5, cr2.position.y + 58.0 - 6.0 * (1.0 - fk), cw, 32.0)
		_draw_round(chip, chip_col, border, 16, 1)
		_draw_text_center(font, msg, W * 0.5 + ox, chip.position.y + 22.0, 14, Color(0.97, 0.96, 0.90, 0.96 * fa))

	# 单词背后极淡的星轨水印，让卡片留白也有层次
	var halo_c := Vector2(W * 0.5 + ox, cr2.position.y + cr2.size.y * 0.385)
	var wm_col := Color(accent.r, accent.g, accent.b, 0.055)
	var wm_pts := _star_points(halo_c, 162.0, 68.0, 5, -PI * 0.5 + 0.18)
	var wm_closed := wm_pts.duplicate()
	wm_closed.append(wm_pts[0])
	draw_polyline(wm_closed, wm_col, 1.4, true)
	draw_arc(halo_c, 148.0, -PI * 0.92, -PI * 0.08, 40, Color(accent.r, accent.g, accent.b, 0.075), 1.2, true)
	for si in 5:
		var sa := _anim_t * 0.10 + float(si) * 1.37
		var sp := halo_c + Vector2(cos(sa), sin(sa) * 0.56) * (176.0 + 12.0 * sin(_anim_t * 0.8 + si))
		var sa2 := 0.32 + 0.28 * (0.5 + 0.5 * sin(_anim_t * 1.1 + float(si) * 1.7))
		draw_circle(sp, 1.8, Color(1.0, 0.93, 0.74, sa2))

	# 单词本体
	var word_disp := str(w["word"])
	var pos_txt := str(w["pos"])
	var note := str(w["note"])
	var ease_w := _word_t * _word_t * (3.0 - 2.0 * _word_t)
	var slide_y := (1.0 - ease_w) * 18.0
	var word_cy := cr2.position.y + cr2.size.y * 0.385 + slide_y
	var max_w := cr2.size.x - 96.0
	var fs := 92
	while fs > 40 and word_font.get_string_size(word_disp, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > max_w:
		fs -= 4
	var tw := word_font.get_string_size(word_disp, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var asc := word_font.get_ascent(fs)
	var th := word_font.get_height(fs)
	var baseline := word_cy + asc - th * 0.5
	var wx := W * 0.5 + ox - tw * 0.5
	var wa := 0.25 + 0.75 * ease_w
	# 背后一层柔光，让字浮起来
	_draw_glow(Vector2(W * 0.5 + ox, word_cy), minf(300.0, tw * 0.62 + 70.0), Color(accent.r, accent.g, accent.b, 0.14 + 0.10 * p))
	for off in [Vector2(-2.0, 0.0), Vector2(2.0, 0.0), Vector2(0.0, 3.0)]:
		draw_string(word_font, Vector2(wx + off.x, baseline + off.y), word_disp, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(accent.r, accent.g, accent.b, 0.075 * wa))
	draw_string(word_font, Vector2(wx, baseline + 4.0), word_disp, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.0, 0.0, 0.0, 0.35 * wa))
	draw_string(word_font, Vector2(wx, baseline), word_disp, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.99, 0.965, 0.90, wa))

	# 装饰线
	var orn_y := cr2.position.y + cr2.size.y * 0.535
	var orn_col := Color(accent.r, accent.g, accent.b, 0.34)
	draw_line(Vector2(W * 0.5 + ox - 92.0, orn_y), Vector2(W * 0.5 + ox - 25.0, orn_y), orn_col, 1.0, true)
	draw_line(Vector2(W * 0.5 + ox + 25.0, orn_y), Vector2(W * 0.5 + ox + 92.0, orn_y), orn_col, 1.0, true)
	draw_colored_polygon(_star_points(Vector2(W * 0.5 + ox, orn_y), 5.0, 2.0, 4, 0.0), Color(accent.r, accent.g, accent.b, 0.62))

	# 词性与英文释义
	var pos_y := cr2.position.y + cr2.size.y * 0.60
	_draw_text_center(font, pos_txt, W * 0.5 + ox, pos_y, 21, Color(0.94, 0.80, 0.56, 0.92))
	if note != "":
		_draw_text_center(font, "· %s ·" % note, W * 0.5 + ox, pos_y + 29.0, 14, Color(0.66, 0.76, 0.90, 0.78))

	# 朗读按钮
	_draw_tts_button(cr2, accent)

	# 拇指向上 / 向下（透明按钮）
	_draw_thumb_button(true, accent, t)
	_draw_thumb_button(false, accent, t)

func _draw_tts_button(cr: Rect2, accent: Color) -> void:
	var r := Rect2(cr.position.x + cr.size.x * 0.5 - 78.0, cr.position.y + cr.size.y - 94.0, 156.0, 46.0)
	var pressed := _pressed_btn == "tts" and _press_t < 1.0
	var sc := 1.0 - 0.05 * sin(clampf(_press_t, 0.0, 1.0) * PI)
	var rr := Rect2(r.position.x + r.size.x * (1.0 - sc) * 0.5, r.position.y + r.size.y * (1.0 - sc) * 0.5, r.size.x * sc, r.size.y * sc)
	if _tts_available:
		var bg := Color(accent.r, accent.g, accent.b, 0.10 if not pressed else 0.18)
		var bd := Color(accent.r, accent.g, accent.b, 0.38 + 0.20 * sin(_anim_t * 2.0 if _tts_speaking else 0.0))
		if _tts_speaking:
			bg = Color(accent.r, accent.g, accent.b, 0.17 + 0.05 * sin(_anim_t * 4.0))
			bd = Color(accent.r, accent.g, accent.b, 0.60)
		_draw_round(rr, bg, bd, 23, 1)
		var col := Color(0.96, 0.93, 0.85, 0.96)
		_draw_speaker(Vector2(rr.position.x + 41.0, rr.position.y + rr.size.y * 0.5), col, 0.88, _tts_speaking)
		var label := "朗读中…" if _tts_speaking else "朗读"
		draw_string(font, Vector2(rr.position.x + 65.0, rr.position.y + 29.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)
	else:
		_draw_round(rr, Color(0.08, 0.10, 0.15, 0.40), Color(0.40, 0.46, 0.56, 0.35), 23, 1)
		_draw_speaker(Vector2(rr.position.x + 41.0, rr.position.y + rr.size.y * 0.5), Color(0.52, 0.58, 0.68, 0.68), 0.88, false)
		draw_string(font, Vector2(rr.position.x + 65.0, rr.position.y + 29.0), "无语音", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.52, 0.58, 0.68, 0.72))

func _draw_thumb_button(up: bool, accent: Color, t: float) -> void:
	var center := _thumb_pos(up)
	var is_pressed := _feedback != "" and ((_feedback == "up" and up) or (_feedback == "down" and not up))
	var is_press_anim := _pressed_btn == ("up" if up else "down") and _press_t < 1.0
	var sc := 1.0
	if is_pressed:
		var k := clampf(_feedback_t / 0.28, 0.0, 1.0)
		sc = 1.0 + 0.10 * sin(k * PI) - 0.04 * k
	elif is_press_anim:
		sc = 1.0 - 0.06 * sin(clampf(_press_t, 0.0, 1.0) * PI)
	var base_col := Color(0.90, 0.94, 0.99) if up else Color(0.86, 0.88, 0.94)
	var active_col := Color(0.70, 0.96, 0.78) if up else Color(1.0, 0.66, 0.56)
	var col := base_col
	if is_pressed:
		col = active_col
	elif _hover_btn == ("up" if up else "down"):
		col = Color(1.0, 0.98, 0.92)
	col.a = 0.86
	var ring_r := 52.0 * sc
	if is_pressed:
		var k2 := clampf(_feedback_t / FEEDBACK_DUR, 0.0, 1.0)
		_draw_glow(center, 84.0, Color(active_col.r, active_col.g, active_col.b, 0.30 * (1.0 - k2)))
	# 透明按钮：几乎透明的底 + 细描边
	draw_circle(center, ring_r, Color(1.0, 1.0, 1.0, 0.018))
	draw_arc(center, ring_r, 0.0, TAU, 64, Color(col.r, col.g, col.b, 0.34 if not is_pressed else 0.92), 2.2, true)
	draw_arc(center, ring_r - 7.0, 0.0, TAU, 64, Color(col.r, col.g, col.b, 0.09), 1.0, true)
	if is_pressed:
		var k3 := clampf(_feedback_t / FEEDBACK_DUR, 0.0, 1.0)
		draw_arc(center, ring_r + 10.0 + 38.0 * k3, 0.0, TAU, 64, Color(active_col.r, active_col.g, active_col.b, 0.62 * (1.0 - k3)), 3.0, true)
	var brace := 0.92 + (0.08 * sin(clampf(_press_t, 0.0, 1.0) * PI))
	_draw_thumb_icon(center, up, col, sc * brace)
	var label := "记住了" if up else "还没记住"
	var lab_col := Color(0.94, 0.94, 0.88, 0.94) if not is_pressed else Color(active_col.r, active_col.g, active_col.b, 0.98)
	_draw_text_center(font, label, center.x, center.y + 88.0, 16, lab_col)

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
		draw_arc(center + Vector2(2.0, 0.0) * sc, 9.0 * sc, -0.72, 0.72, 12, Color(col.r, col.g, col.b, col.a * 0.5), 2.0 * sc, true)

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
	draw_colored_polygon(pts, Color(col.r, col.g, col.b, 0.10))
	var outline := pts.duplicate()
	outline.append(pts[0])
	draw_polyline(outline, col, 2.5 * sc, true)
	# 指关节线
	var f1: Vector2 = center + Vector2(4.0, 1.0 * sy) * sc
	var f2: Vector2 = center + Vector2(19.0, 1.0 * sy) * sc
	draw_line(f1, f2, Color(col.r, col.g, col.b, col.a * 0.45), 2.0 * sc, true)
	var f3: Vector2 = center + Vector2(4.0, 9.0 * sy) * sc
	var f4: Vector2 = center + Vector2(18.0, 9.0 * sy) * sc
	draw_line(f3, f4, Color(col.r, col.g, col.b, col.a * 0.35), 1.6 * sc, true)
	# 袖口
	var cc: Vector2 = center + Vector2(-24.0, 8.0 * sy) * sc
	draw_rect(Rect2(cc.x - 5.0 * sc, cc.y - 18.0 * sc, 10.0 * sc, 36.0 * sc), col, false, 2.5 * sc)

func _draw_feedback_overlay() -> void:
	if _feedback == "":
		return
	var up := _feedback == "up"
	var k := clampf(_feedback_t / FEEDBACK_DUR, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - k, 3.0)
	var col := Color(0.70, 0.96, 0.78) if up else Color(1.0, 0.66, 0.56)
	var c := _feedback_pos
	# 扩散圆环
	draw_arc(c, 54.0 + 64.0 * e, 0.0, TAU, 64, Color(col.r, col.g, col.b, 0.55 * (1.0 - k)), 3.0, true)
	draw_arc(c, 54.0 + 30.0 * e, 0.0, TAU, 64, Color(col.r, col.g, col.b, 0.30 * (1.0 - k)), 1.6, true)
	# 粒子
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
	# 按钮下方飘字
	var txt := "+1 已掌握" if up else "再记一次"
	var rise := 16.0 * e
	var tx := c.x
	var ty := c.y + 124.0 - rise
	_draw_text_center(font, txt, tx, ty, 15, Color(col.r, col.g, col.b, clampf(1.0 - k * 1.05, 0.0, 1.0)))

func _draw_study_hint() -> void:
	var hint := "点「朗读」听发音 · 拇指向上=记住了，向下=还没记住"
	if _is_complete_view():
		hint = "已全部掌握 · 下一颗词库星已为你点亮" if _next_level_index() >= 0 else "四颗词库星已全部点亮"
	_draw_text_center(font, hint, W * 0.5, H - 56.0, 12, Color(0.60, 0.69, 0.82, 0.78))

func _draw_complete_view(t: float, cr: Rect2, accent: Color, yo: float) -> void:
	var cr2 := Rect2(cr.position.x, cr.position.y + yo, cr.size.x, cr.size.y)
	var lv: Dictionary = VocabService.levels[_level_index]
	var id := str(lv["id"])
	var stage := str(lv["stage"])
	_draw_glow(cr2.get_center(), cr2.size.x * 0.8, Color(accent.r, accent.g, accent.b, 0.17))
	_draw_round(Rect2(cr2.position.x, cr2.position.y + 10.0, cr2.size.x, cr2.size.y), Color(0.0, 0.0, 0.0, 0.24), Color(0, 0, 0, 0), 30, 0)
	_draw_round(cr2, Color(0.055, 0.080, 0.132, 0.90), Color(accent.r, accent.g, accent.b, 0.55), 30, 1)
	_draw_round(cr2.grow(-11.0), Color(0.10, 0.14, 0.21, 0.22), Color(0.86, 0.90, 0.98, 0.08), 22, 1)

	var center := Vector2(W * 0.5, cr2.position.y + cr2.size.y * 0.27)
	var pulse := 0.86 + 0.14 * sin(t * 1.5)
	_draw_glow(center, 150.0, Color(accent.r, accent.g, accent.b, 0.34 * pulse))
	_draw_glow(center, 88.0, Color(1.0, 0.90, 0.68, 0.30 * pulse))
	for k in 4:
		var ang := float(k) * PI * 0.5 + sin(t * 0.5) * 0.10
		var d := Vector2(cos(ang), sin(ang))
		draw_line(center + d * 42.0, center + d * 92.0, Color(1.0, 0.90, 0.68, 0.36), 1.8, true)
	draw_colored_polygon(_star_points(center, 52.0, 23.0, 5, -PI * 0.5 + sin(t * 0.55) * 0.04), Color(accent.r, accent.g, accent.b, 0.96))
	draw_colored_polygon(_star_points(center, 31.0, 13.0, 5, -PI * 0.5), Color(1.0, 0.98, 0.90, 0.78))
	for k in 8:
		var a2 := t * 0.55 + float(k) * TAU / 8.0
		var sp := center + Vector2(cos(a2), sin(a2)) * (76.0 + 5.0 * sin(t * 1.8 + k))
		draw_circle(sp, 2.6, Color(1.0, 0.91, 0.66, 0.82))

	_draw_text_center(title_font, "%s 全部掌握！" % id, W * 0.5, cr2.position.y + cr2.size.y * 0.48, 30, Color(0.99, 0.95, 0.86, 0.98))
	var sub := "你点亮了 %s 词库星 · 已掌握 %d 词" % [stage, VocabService.mastered_count(_level_index)]
	_draw_text_center(font, sub, W * 0.5, cr2.position.y + cr2.size.y * 0.54, 14, Color(0.76, 0.84, 0.95, 0.86))
	var nxt := _next_level_index()
	if nxt >= 0:
		var nv: Dictionary = VocabService.levels[nxt]
		_draw_text_center(font, "下一颗星已点亮：%s · %s" % [str(nv["id"]), str(nv["stage"])], W * 0.5, cr2.position.y + cr2.size.y * 0.60, 15, Color(accent.r, accent.g, accent.b, 0.95))
	else:
		_draw_text_center(font, "四颗词库星已全部点亮，夜空为你闪耀。", W * 0.5, cr2.position.y + cr2.size.y * 0.60, 15, Color(accent.r, accent.g, accent.b, 0.95))

	var pr := _complete_primary_rect()
	var label := "进入下一词库 →" if nxt >= 0 else "返回星空"
	_draw_round(pr, Color(accent.r, accent.g, accent.b, 0.22), Color(accent.r, accent.g, accent.b, 0.68), 27, 1)
	_draw_text_center(font, label, W * 0.5, pr.position.y + 34.0, 17, Color(0.99, 0.96, 0.90, 0.98))
	var sr := _complete_secondary_rect()
	_draw_round(sr, Color(0.08, 0.11, 0.17, 0.50), Color(0.76, 0.83, 0.95, 0.18), 22, 1)
	_draw_text_center(font, "返回星空", W * 0.5, sr.position.y + 28.0, 14, Color(0.78, 0.85, 0.95, 0.88))