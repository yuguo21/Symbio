extends Node2D
## 宠物头顶对话框：贴在小猫/小狗/小猪/小鹿头顶，显示宠物回复玩家的内容
## 淡入淡出；支持流式更新（模型逐字生成时实时刷新，生成完再计时淡出）
## 气泡高度固定，完整内容保留在 _lines 里；显示窗口自动滚动到底部，永远显示最新的一行
## 本地原点 (0,0) = 气泡尾巴尖，正好落在宠物头顶

const FS := 13
const LINE_H := 18.0
const MAX_TEXT_W := 210.0
const PAD := Vector2(11.0, 8.0)
const TAIL_H := 11.0
const MAX_LINES := 8

var font: SystemFont
var text := ""
var alpha := 0.0

var _lines: Array = []       # 已完成换行的全部行（不截断）
var _cur_line := ""          # 当前正在拼的最后一行
var _target := 0.0
var _hold := 0.0
var _sticky := false
var _sb: StyleBoxFlat

func _ready() -> void:
	_ensure_font()
	_sb = StyleBoxFlat.new()
	_sb.set_border_width_all(1)
	_sb.set_corner_radius_all(10)
	visible = false
	z_index = 6

func _ensure_font() -> void:
	if font != null:
		return
	font = SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "SimHei", "Arial"])

## 开始流式回复：立刻淡入显示第一段文字，保持显示直到 finish
func begin_stream(t: String) -> void:
	_sticky = true
	_hold = 0.0
	_target = 1.0
	visible = true
	_set_text(t)

func set_stream(t: String) -> void:
	_sticky = true
	_target = 1.0
	visible = true
	_set_text(t)

## 一次性显示完整一句话，停留一会儿后自动淡出
func show_text(t: String) -> void:
	_sticky = false
	_hold = clampf(3.4 + float(t.length()) * 0.12, 3.4, 10.0)
	_target = 1.0
	visible = true
	_set_text(t)

func hide_now() -> void:
	_sticky = false
	_hold = 0.0
	_target = 0.0
	alpha = 0.0
	text = ""
	_lines.clear()
	_cur_line = ""
	visible = false
	queue_redraw()

func is_showing() -> bool:
	return visible and _target > 0.0

func _set_text(t: String) -> void:
	if t == text:
		return
	# 流式回复每轮都是“旧文本 + 新增文本”：只追加新字符，避免长回复每来一个字就把全文重排一遍
	if not t.begins_with(text):
		_lines.clear()
		_cur_line = ""
		text = ""
	var start := text.length()
	text = t
	_wrap_append(t.substr(start))
	queue_redraw()

func _process(dt: float) -> void:
	if not visible:
		return
	if _target > alpha:
		alpha = minf(1.0, alpha + dt * 5.0)       # 约 0.2 秒淡入
	else:
		alpha = maxf(0.0, alpha - dt * 2.4)       # 约 0.4 秒淡出
	if not _sticky:
		_hold -= dt
		if _hold <= 0.0:
			_target = 0.0
	if alpha <= 0.005 and _target <= 0.0:
		visible = false
	queue_redraw()

func _wrap_append(s: String) -> void:
	if s == "":
		return
	_ensure_font()
	for i in s.length():
		var ch := s.substr(i, 1)
		if ch == "\r":
			continue
		if ch == "\n":
			_lines.append(_cur_line)
			_cur_line = ""
			continue
		var cand := _cur_line + ch
		if _cur_line != "" and font.get_string_size(cand, HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x > MAX_TEXT_W:
			# 标点不单独掉到下一行：允许标点悬挂在行尾
			if _is_punct(ch):
				_cur_line = cand
			else:
				_lines.append(_cur_line)
				_cur_line = ch
		else:
			_cur_line = cand

## 滚动到最底部后当前可见的行：只取完整行列表的最后 MAX_LINES 行（含正在流式拼的最后一行）
func _visible_lines() -> Array:
	var out: Array = []
	var total := _lines.size()
	var start := maxi(0, total - MAX_LINES)
	for i in range(start, total):
		out.append(str(_lines[i]))
	if _cur_line != "" or _lines.is_empty():
		out.append(_cur_line)
	if out.size() > MAX_LINES:
		out = out.slice(out.size() - MAX_LINES)
	if out.is_empty():
		out.append("")
	return out

func _is_punct(ch: String) -> bool:
	return ch in ["。", "，", "、", "；", "：", "！", "？", "…", "—", "～", "”", "’", "》", "」", "）", ".", ",", "!", "?", ";", ":", ")", "~"]

func _draw() -> void:
	if font == null or alpha <= 0.01:
		return
	var vis := _visible_lines()
	var a := clampf(alpha, 0.0, 1.0)
	var maxw := 0.0
	for ln in vis:
		maxw = maxf(maxw, font.get_string_size(str(ln), HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x)
	var box_w := maxf(maxw + PAD.x * 2.0, 44.0)
	var box_h := float(vis.size()) * LINE_H + PAD.y * 2.0
	var bx := -box_w * 0.5
	var by := -box_h - TAIL_H
	_sb.bg_color = Color(0.07, 0.09, 0.13, 0.92 * a)
	_sb.border_color = Color(0.56, 0.74, 0.96, 0.82 * a)
	draw_style_box(_sb, Rect2(bx, by, box_w, box_h))
	# 指向宠物的小尾巴
	draw_colored_polygon(PackedVector2Array([
		Vector2(-6.0, by + box_h - 1.0), Vector2(6.0, by + box_h - 1.0), Vector2(0.0, 0.0),
	]), Color(0.07, 0.09, 0.13, 0.92 * a))
	draw_line(Vector2(-5.5, by + box_h), Vector2(0.0, 0.0), Color(0.56, 0.74, 0.96, 0.82 * a), 1.0)
	draw_line(Vector2(5.5, by + box_h), Vector2(0.0, 0.0), Color(0.56, 0.74, 0.96, 0.82 * a), 1.0)
	draw_line(Vector2(-5.5, by + box_h), Vector2(5.5, by + box_h), Color(0.56, 0.74, 0.96, 0.82 * a), 1.0)
	# 文字（始终从可见窗口的最底部往上排，新的内容在下面）
	var baseline := by + PAD.y + FS
	for i in vis.size():
		var ln := str(vis[i])
		var w := font.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x
		draw_string(font, Vector2(-w * 0.5, baseline + float(i) * LINE_H), ln, HORIZONTAL_ALIGNMENT_LEFT, -1, FS, Color(0.93, 0.96, 1.0, a))