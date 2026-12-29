extends Control
## Symbio · 主页使用说明文档（全屏阅读层）
## 由 menu.gd 挂载；点主页左上角「使用说明」打开，内容用通俗的话介绍全部模块：
## 白噪音（缓解焦虑、集中精神）、单词星（掌握全部单词后的效果）、卜算（大模型逻辑 × 六爻）、宠物陪伴
## 支持触摸/鼠标拖动、惯性滑动、滚轮、Esc/系统返回键关闭

const MARGIN := 16.0
const HEADER_H := 116.0
const BOTTOM_PAD := 30.0

const C_GOLD := Color(0.95, 0.82, 0.58)
const C_IVORY := Color(0.94, 0.91, 0.84)
const C_BODY := Color(0.83, 0.86, 0.91)
const C_MUTED := Color(0.58, 0.64, 0.74)
const C_BLUE := Color(0.58, 0.78, 0.96)
const C_GREEN := Color(0.72, 0.86, 0.58)
const C_DIVINE := Color(0.92, 0.74, 0.42)
const C_PET := Color(0.94, 0.70, 0.63)
const C_LAV := Color(0.74, 0.74, 0.92)

var W := 720.0
var H := 1280.0
var font: SystemFont
var bold_font: SystemFont
var _scroll: ScrollContainer
var _content: VBoxContainer
var _close_btn: Button
var _panel_rect := Rect2(16.0, 16.0, 688.0, 1248.0)
var _panel_sb: StyleBoxFlat
var _glow_tex: GradientTexture2D
var _stars: Array = []

var _dragging := false
var _drag_touch := -1
var _drag_mouse := false
var _drag_last_y := 0.0
var _drag_last_ms := 0
var _drag_vel := 0.0
var _drag_moved := 0.0
var _pressed_in_content := false

var _debug_scroll := -1
var _debug_drag := 0.0
var _debug_wait := 0.6
var _debug_shot := ""

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	set_process(false)
	W = maxf(360.0, size.x)
	H = maxf(420.0, size.y)
	font = SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "SimHei", "Arial"])
	bold_font = SystemFont.new()
	bold_font.font_names = font.font_names
	bold_font.font_weight = 600
	_build_ambient()
	_build_ui()
	_layout()
	resized.connect(_on_resized)
	_parse_args()

func _build_ambient() -> void:
	var gg := Gradient.new()
	gg.offsets = PackedFloat32Array([0.0, 0.24, 0.58, 0.84, 1.0])
	gg.colors = PackedColorArray([
		Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.40), Color(1, 1, 1, 0.12),
		Color(1, 1, 1, 0.025), Color(1, 1, 1, 0.0),
	])
	_glow_tex = GradientTexture2D.new()
	_glow_tex.gradient = gg
	_glow_tex.width = 256
	_glow_tex.height = 256
	_glow_tex.fill = GradientTexture2D.FILL_RADIAL
	_glow_tex.fill_from = Vector2(0.5, 0.5)
	_glow_tex.fill_to = Vector2(1.0, 0.5)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261229
	for i in 34:
		_stars.append({
			"x": rng.randf(),
			"y": rng.randf_range(0.0, 0.14),
			"r": rng.randf_range(0.6, 1.5),
			"a": rng.randf_range(0.14, 0.42),
		})

func _build_ui() -> void:
	_panel_sb = StyleBoxFlat.new()
	_panel_sb.bg_color = Color(0.040, 0.060, 0.098, 0.985)
	_panel_sb.border_color = Color(0.68, 0.73, 0.84, 0.30)
	_panel_sb.set_border_width_all(1)
	_panel_sb.set_corner_radius_all(18)
	_panel_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	_panel_sb.shadow_size = 26
	_panel_sb.anti_aliasing = true

	# 关闭按钮（右上角，保留足够触摸面积）
	_close_btn = Button.new()
	_close_btn.text = "关闭"
	_close_btn.focus_mode = Control.FOCUS_NONE
	_close_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_close_btn.add_theme_font_override("font", font)
	_close_btn.add_theme_font_size_override("font_size", 14)
	_close_btn.add_theme_color_override("font_color", Color(0.88, 0.90, 0.95))
	_close_btn.add_theme_color_override("font_hover_color", Color(1.0, 0.96, 0.86))
	_close_btn.add_theme_color_override("font_pressed_color", Color(1.0, 0.94, 0.80))
	_close_btn.add_theme_stylebox_override("normal", _btn_sb(Color(0.10, 0.14, 0.21, 0.90), Color(0.62, 0.70, 0.84, 0.42)))
	_close_btn.add_theme_stylebox_override("hover", _btn_sb(Color(0.16, 0.22, 0.32, 0.96), Color(0.86, 0.80, 0.62, 0.78)))
	_close_btn.add_theme_stylebox_override("pressed", _btn_sb(Color(0.20, 0.17, 0.12, 0.96), Color(0.92, 0.82, 0.58, 0.86)))
	_close_btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_close_btn.pressed.connect(close)
	add_child(_close_btn)

	# 滚动阅读区
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.follow_focus = false
	_scroll.scroll_deadzone = 0
	# 触摸/鼠标拖动统一由本层 _input 处理，避免与 ScrollContainer 内置拖动互相打架
	_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_scroll)

	var bar := _scroll.get_v_scroll_bar()
	bar.custom_minimum_size = Vector2(6.0, 0.0)
	var sb_track := StyleBoxFlat.new()
	sb_track.bg_color = Color(0.48, 0.56, 0.70, 0.10)
	sb_track.set_corner_radius_all(3)
	sb_track.content_margin_left = 0.0
	sb_track.content_margin_right = 0.0
	var sb_grab := StyleBoxFlat.new()
	sb_grab.bg_color = Color(0.76, 0.68, 0.52, 0.68)
	sb_grab.set_corner_radius_all(3)
	sb_grab.content_margin_left = 0.0
	sb_grab.content_margin_right = 0.0
	var sb_grab_h := StyleBoxFlat.new()
	sb_grab_h.bg_color = Color(0.92, 0.80, 0.58, 0.88)
	sb_grab_h.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("scroll", sb_track)
	bar.add_theme_stylebox_override("scroll_focus", sb_track)
	bar.add_theme_stylebox_override("grabber", sb_grab)
	bar.add_theme_stylebox_override("grabber_highlight", sb_grab_h)
	bar.add_theme_stylebox_override("grabber_pressed", sb_grab_h)

	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 14)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll.add_child(_content)

	_build_content()

func _btn_sb(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.anti_aliasing = true
	return sb

func _on_resized() -> void:
	if is_inside_tree() and size.x > 1.0 and size.y > 1.0:
		_layout()
		queue_redraw()

func _layout() -> void:
	W = maxf(360.0, size.x)
	H = maxf(420.0, size.y)
	var pw := minf(W - MARGIN * 2.0, 760.0)
	_panel_rect = Rect2((W - pw) * 0.5, MARGIN, pw, H - MARGIN * 2.0)
	if _close_btn != null:
		_close_btn.position = Vector2(_panel_rect.end.x - 14.0 - 72.0, _panel_rect.position.y + 14.0)
		_close_btn.size = Vector2(72.0, 40.0)
	if _scroll != null:
		_scroll.position = Vector2(_panel_rect.position.x + 12.0, _panel_rect.position.y + HEADER_H - 2.0)
		_scroll.size = Vector2(pw - 24.0, H - MARGIN - HEADER_H + 2.0 - BOTTOM_PAD)

# ---------- 内容 ----------

func _mk_label(text: String, fs: int, col: Color, bold: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", bold_font if bold else font)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.add_theme_constant_override("line_spacing", 6)
	return l

func _add_paragraph(vb: VBoxContainer, text: String) -> void:
	vb.add_child(_mk_label(text, 14, C_BODY))

func _add_bullet(vb: VBoxContainer, text: String, accent: Color) -> void:
	var hb := HBoxContainer.new()
	hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_theme_constant_override("separation", 9)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dot := Label.new()
	dot.text = "·"
	dot.custom_minimum_size = Vector2(10.0, 0.0)
	dot.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.add_theme_font_override("font", bold_font)
	dot.add_theme_font_size_override("font_size", 18)
	dot.add_theme_color_override("font_color", accent)
	hb.add_child(dot)
	var l := _mk_label(text, 13, Color(0.80, 0.84, 0.90))
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(l)
	vb.add_child(hb)

func _add_card(no: String, title: String, tag: String, accent: Color, paras: Array, bullets: Array, tail_paras: Array = [], tail_bullets: Array = [], after_paras: Array = []) -> void:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.060, 0.086, 0.132, 0.94)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.30)
	sb.set_border_width_all(1)
	sb.border_width_left = 3
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	sb.content_margin_top = 15.0
	sb.content_margin_bottom = 17.0
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.22)
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0.0, 3.0)
	sb.anti_aliasing = true
	panel.add_theme_stylebox_override("panel", sb)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 8)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vb)

	# 标题行：小序号 + 标题
	var head := HBoxContainer.new()
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_theme_constant_override("separation", 10)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if no != "":
		var nl := Label.new()
		nl.text = no
		nl.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		nl.custom_minimum_size = Vector2(24.0, 0.0)
		nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nl.add_theme_font_override("font", bold_font)
		nl.add_theme_font_size_override("font_size", 13)
		nl.add_theme_color_override("font_color", Color(accent.r, accent.g, accent.b, 0.92))
		head.add_child(nl)
	var tl := _mk_label(title, 20 if no != "" else 22, C_IVORY, true)
	head.add_child(tl)
	vb.add_child(head)
	if tag != "":
		var tag_l := _mk_label(tag, 12, Color(accent.r, accent.g, accent.b, 0.92), true)
		vb.add_child(tag_l)

	for p in paras:
		_add_paragraph(vb, str(p))
	for b in bullets:
		_add_bullet(vb, str(b), accent)
	for p in tail_paras:
		_add_paragraph(vb, str(p))
	for b in tail_bullets:
		_add_bullet(vb, str(b), accent)
	for p in after_paras:
		_add_paragraph(vb, str(p))

	_content.add_child(panel)

func _build_content() -> void:
	_add_card(
		"",
		"慢慢用，它会陪你走一段路",
		"SYMBIO · 用户使用说明",
		C_GOLD,
		[
			"Symbio 是一个有 AI 陪伴的成长工具：想放松时，让声音陪你待一会儿；想进步时，用单词星背几个单词；想说话时，有宠物在身边；心里有事时，也可以认真地卜一卦。",
			"它没有广告，不用注册。收藏、聊天记录、人设、记忆、单词进度和验卦簿都只保存在你自己的设备里。",
		],
		[
			"怎么开始：在主页列表里，对任意一个场景连续轻点两下，就会走进去。",
			"主页左上角「收藏夹」只留下你点过星标的场景；旁边的「使用说明」就是这份文档，随时可以回来翻。",
			"第一次使用宠物、或第一次进入未内置音频的场景时，需要联网下载一次；下载好以后可以离线使用。",
		]
	)

	_add_card(
		"导览",
		"先认识几个入口",
		"按钮都在哪，一眼找到",
		Color(0.64, 0.74, 0.90),
		[],
		[
			"主页：中间是 125 个声音世界，按住列表上下滑动；每张卡片右侧的星星用来收藏或取消收藏。",
			"场景右上角：「卜算」问卦 ·「省电」只留声音 ·「调音」展开十路调音台 ·「收藏」收藏当前场景；再往下四颗星是单词星。",
			"场景底部：「返回开始」·「手电」·「定时退出」·「自动走路」·「宠物模块」；宠物出现后，底部输入框旁还有「人设」「记忆」「聊天记录」。",
			"走路：在场景里按住屏幕左右拖动，虚拟摇杆会跟着手指走；摇杆向下按住 1.5 秒切到下一个场景，向上按住 1.5 秒回到上一个场景（不用回主页也能一路逛）。",
		]
	)

	_add_card(
		"01",
		"白噪音 · 让心慢下来，让注意力回来",
		"缓解焦虑 · 集中精神",
		C_BLUE,
		[
			"这里有 125 个声音世界：雨天的屋檐、夜晚的公路、星空、海边、篝火、图书馆……有 11 个手工制作的世界，也有 114 个 myNoise 风格的声音场景。每个场景都由多层环境声叠加而成，声音还会跟着你走过的路段变化。",
			"心里焦虑、静不下来的时候，戴上耳机，把注意力轻轻放到雨声、风声、海浪声和脚步上——这些熟悉、连续、有规律的声音，能让紧绷的神经慢慢松下来，给情绪一个缓冲的地方。工作、学习需要专注时，它也能隔开周围的打扰，帮你更快进入状态、把精神收回到眼前的一件事上。",
		],
		[
			"调音台：十路声音可以分别调大调小，只留下让你舒服的那几层。",
			"定时退出：可选 5 / 15 / 30 / 60 分钟，到点自动回到主页，适合睡前或专注计时。",
			"自动走路：不用一直推摇杆，让角色自己往前走。",
			"手电筒：部分场景里可以开关手电，光束照到的地方会显出别人留在坐标上的文字。",
			"省电模式：只保留声音和调音台，关掉全部动画，适合长时间播放。",
			"收藏：喜欢的场景点「收藏」，以后在主页「收藏夹」里一眼找到。",
		],
		[
			"轻量版只内置了前 10 个场景的音频，其他场景第一次进入时会自动下载音频包；下载一次，之后离线也能听。",
		]
	)

	_add_card(
		"02",
		"单词星 · 把 3315 个核心词一颗颗点亮",
		"四颗星：A1 入门 → A2 初级 → B1 中级 → B2 中高级",
		C_GREEN,
		[
			"每个场景右上角都有四颗词库星：绿色 A1 入门（904 词）、蓝色 A2 初级（872 词）、紫色 B1 中级（810 词）、黄色 B2 中高级（729 词）。",
			"点一下星星，这个等级的单词会直接出现在画面里：上方是这一组的进度条，小喇叭点一下能听发音，单词下方是两个大拇指。",
		],
		[
			"大拇指朝上：这个词我记住了，它会进入「已掌握词库」，以后不再出现。",
			"大拇指朝下：还没记住，没关系，下次打开它还会来见你，直到你真正记住为止。",
			"每 15 个单词是一组，只看眼前这一组，不用背着整体进度。学会一个，进度条就往前走一格；一组全部掌握，会放一枚礼花庆祝，再自动进入下一组。",
		],
		[
			"掌握得越多，对应的星星就越亮；只有完全掌握当前词库，下一颗星才会解锁。",
			"当你把四颗星全部点亮，会发生什么？",
		],
		[
			"你收齐了从入门到中高级的 3315 个核心词汇，日常交流、出行、工作、学习里最常见的英文基础词基本都在手里了。",
			"读英文内容时，不再每走几步就撞到一个生词，能把注意力从「这个词什么意思」转到「整句话在说什么」；听简单对话、开口表达也会更顺、更有底气。",
			"四颗星全亮，是你给自己的第一块扎实的词汇地基：之后无论继续进阶还是用英语做更多事，都已经有了底子。",
		],
		[
			"学习进度自动保存在本机，今天没背完，明天打开还在。",
		]
	)

	_add_card(
		"03",
		"卜算 · 用大模型的思路，认真问一卦",
		"大模型逻辑 × 六爻 · 验卦簿",
		C_DIVINE,
		[
			"点场景右上角的金色「卜算」就能进入问卦。静下心写下此刻最想问的一件事（最多 60 字），点「掷卦」：香炉青烟里八卦盘缓缓转动，六爻从下往上、一爻一爻落成，最后把这一卦记进「验卦簿」。",
			"它和普通摇签不一样的地方，是整套起卦回路照着大模型计算答案的方式搭出来：",
		],
		[
			"一次只走一步：大模型一次只预测下一个字；问卦一次只定一爻，从初爻到上爻，六步成卦。",
			"每一步都按概率抽：大模型的候选词各有分数、按概率选出；问卦的四象（老阴、少阴、少阳、老阳）也按 1:3:3:1 的概率抽取，动爻是自己“冒出来”的，不是提前写死的。",
			"最后统一装卦解读：大模型把前文装进上下文里继续推；问卦把六爻配上纳甲、六亲、六神、世应，再得出本卦、变卦、动爻和走向。",
			"它不假装读懂你：你的问题只进验卦簿留作对照，不参与起卦计算——这一步是故意空着的，卦不替你做决定。",
		],
		[
			"卦成后，你能看到：",
		],
		[
			"本卦与变卦、动爻在哪一爻、卦义与卦变走向；",
			"六爻各自配好的干支、六亲、六神，以及世爻、应爻；",
			"一段白话的「观象」提示，帮你看这一卦在提醒什么；",
			"每次掷卦都会自动记进「验卦簿」，保留所问原话、起卦时间和日干支；每次显示 3 条，点一下可回看完整卦象、上下翻页。验卦簿最多留最近 60 条，存在本机不上传。选中某条后，点右上角「删卦」可以删去它；删前会再确认一次，删去后不可恢复。",
			"验卦簿右上角有「解卦」按钮：选中一条卦录后点击，会把所问与卦签交给本机小模型 Qwen3.5-0.8B，给出一段白话解读；解读会单独存在本机，可随时重看或重新解卦。还没下载模型时会提示先下载宠物模块。删除卦录时，对应的解读也会一并移除。",
		],
		[
			"传统民俗文化，仅供参玩，不作决断依据。把它当成一面帮你静下来想清楚的镜子就好。",
		]
	)

	_add_card(
		"04",
		"宠物 · 住在耳边的小伙伴",
		"四种宠物 · 本地小模型 · 人设与长期记忆",
		C_PET,
		[
			"底部「宠物模块」第一次使用时会下载宠物与本地小模型（Qwen3.5-0.8B）。准备好后，小狗、小猫、小猪、小鹿会住进每个场景；点底部按钮可以在四种宠物之间切换，也可以关掉。",
		],
		[
			"每只宠物有自己的作息：小狗每 15 分钟、小猫每 30 分钟、小猪每 45 分钟、小鹿每 60 分钟会主动冒个泡，陪你说话、提醒你歇一歇。",
			"在底部输入框给宠物发消息，它会在头顶气泡里回复；气泡内容可以上下滑动，永远停在最新的一句。点宠物，它还会叫一声、小跑过来找你。",
			"人设：点「人设」给每只宠物单独写一份设定（比如英语老师、中文老师，或任何你喜欢的性格），保存后聊天就会按这份设定来；留空则按原本方式聊天。",
			"长期记忆：每只宠物各记各的。聊天后它会在后台把重要的事整理成记忆；点「记忆」可以查看约定（我代表用户，你代表助手），也可以手动新增、修改、删除某一条记忆。",
			"聊天记录：打开记录面板能回看你和宠物说过的话，字号可以选大 / 中 / 小；还能开启「朗读」，默认关闭，手机有系统文字转语音（TTS）时可开启并选择音色，让手机读出宠物的回复。",
		]
	)

	_add_card(
		"",
		"关于 Symbio",
		"陪你走一段路，也陪你慢慢生长",
		C_LAV,
		[
			"Symbio 不想让你一直盯着屏幕。放松的时候听一会儿声音，专注的时候背几个单词，想聊天的时候叫上宠物，心里有事的时候认真问一卦——剩下的时间，去过自己的生活。",
		],
		[
			"数据都在本机：收藏、聊天记录、人设、记忆、单词进度和验卦簿都保存在你的设备上；卸载应用会一起清除，重要的内容记得自己备份。",
			"白噪音用于放松与专注陪伴，不替代医疗或心理治疗；如果焦虑持续影响生活，请及时寻求专业帮助。",
			"卜算属于传统民俗文化，仅供参玩，不作决断依据。",
		]
	)

	var end_l := _mk_label("— 文档结束 · 今天也轻一点 —", 11, Color(0.50, 0.56, 0.66, 0.80))
	end_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(end_l)

# ---------- 开关与滚动 ----------

func open() -> void:
	if visible:
		return
	visible = true
	set_process(true)
	modulate.a = 0.0
	_scroll.scroll_vertical = 0
	_dragging = false
	_drag_mouse = false
	_drag_vel = 0.0
	_layout()
	queue_redraw()

func close() -> void:
	if not visible:
		return
	visible = false
	set_process(false)
	_dragging = false
	_drag_mouse = false
	_drag_vel = 0.0

func scroll_to(px: int) -> void:
	if _scroll != null:
		_scroll.scroll_vertical = maxi(0, px)

func _in_scroll(pos: Vector2) -> bool:
	return _scroll != null and Rect2(_scroll.position, _scroll.size).has_point(pos)

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if _in_scroll(event.position) and not _close_btn.get_global_rect().has_point(event.position):
				_dragging = true
				_drag_touch = event.index
				_drag_last_y = event.position.y
				_drag_last_ms = Time.get_ticks_msec()
				_drag_vel = 0.0
				_drag_moved = 0.0
				get_viewport().set_input_as_handled()
		elif _dragging and event.index == _drag_touch:
			_dragging = false
			_drag_touch = -1
			# 松手前如果手指已经停了一会儿，就把速度清掉，避免“停住再松手”还继续飘
			if Time.get_ticks_msec() - _drag_last_ms > 90:
				_drag_vel = 0.0
			get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenDrag and _dragging and event.index == _drag_touch:
		_apply_drag(event.position.y)
		get_viewport().set_input_as_handled()
		return
	if DisplayServer.is_touchscreen_available():
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed and _in_scroll(event.position):
			_scroll.scroll_vertical = maxi(0, _scroll.scroll_vertical - 72)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed and _in_scroll(event.position):
			_scroll.scroll_vertical += 72
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and _in_scroll(event.position) and not _close_btn.get_global_rect().has_point(event.position):
				_drag_mouse = true
				_drag_last_y = event.position.y
				_drag_last_ms = Time.get_ticks_msec()
				_drag_vel = 0.0
				_drag_moved = 0.0
			elif not event.pressed and _drag_mouse:
				_drag_mouse = false
	elif event is InputEventMouseMotion and _drag_mouse:
		_apply_drag(event.position.y)

func _apply_drag(y: float) -> void:
	var now := Time.get_ticks_msec()
	var dt := maxf(float(now - _drag_last_ms) / 1000.0, 0.001)
	var dy := y - _drag_last_y
	_drag_last_y = y
	_drag_last_ms = now
	_drag_moved += absf(dy)
	_scroll.scroll_vertical = maxi(0, _scroll.scroll_vertical - int(round(dy)))
	_drag_vel = lerpf(_drag_vel, -dy / dt, 0.5)

func _process(dt: float) -> void:
	if not visible:
		return
	if size.x > 1.0 and (absf(size.x - W) > 0.5 or absf(size.y - H) > 0.5):
		_layout()
	if modulate.a < 1.0:
		modulate.a = minf(1.0, modulate.a + dt / 0.18)
		queue_redraw()
	# 松手惯性
	if not _dragging and not _drag_mouse and absf(_drag_vel) > 30.0:
		_scroll.scroll_vertical = maxi(0, _scroll.scroll_vertical - int(round(_drag_vel * dt)))
		_drag_vel *= exp(-dt * 4.8)
		if absf(_drag_vel) < 30.0:
			_drag_vel = 0.0

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and visible:
		close()

# ---------- 绘制 ----------

func _draw() -> void:
	var rv := clampf(modulate.a, 0.0, 1.0)
	# 压暗主页
	draw_rect(Rect2(0, 0, W, H), Color(0.012, 0.018, 0.034, 0.82 * rv), true)
	# 文档面板
	var pr := _panel_rect
	draw_style_box(_panel_sb, pr)

	# 面板顶部暖光
	if _glow_tex != null:
		var gw := pr.size.x * 1.15
		draw_texture_rect(_glow_tex, Rect2(pr.position.x + (pr.size.x - gw) * 0.5, pr.position.y - 180.0, gw, 470.0), false, Color(0.60, 0.70, 0.92, 0.13 * rv))
		draw_texture_rect(_glow_tex, Rect2(pr.position.x + pr.size.x - 320.0, pr.position.y - 150.0, 420.0, 350.0), false, Color(0.96, 0.82, 0.58, 0.11 * rv))

	# 顶部小星点
	for s in _stars:
		var p := Vector2(pr.position.x + float(s["x"]) * pr.size.x, pr.position.y + float(s["y"]) * pr.size.y + 6.0)
		draw_circle(p, float(s["r"]), Color(0.86, 0.90, 1.0, float(s["a"]) * rv))

	# 细金/银边角
	var ic := pr.grow(-6.0)
	var bl := 18.0
	var bc := Color(0.78, 0.74, 0.62, 0.34 * rv)
	draw_line(Vector2(ic.position.x, ic.position.y + bl), Vector2(ic.position.x, ic.position.y), bc, 1.2, true)
	draw_line(Vector2(ic.position.x, ic.position.y), Vector2(ic.position.x + bl, ic.position.y), bc, 1.2, true)
	draw_line(Vector2(ic.end.x - bl, ic.position.y), Vector2(ic.end.x, ic.position.y), bc, 1.2, true)
	draw_line(Vector2(ic.end.x, ic.position.y), Vector2(ic.end.x, ic.position.y + bl), bc, 1.2, true)
	draw_line(Vector2(ic.position.x, ic.end.y - bl), Vector2(ic.position.x, ic.end.y), bc, 1.2, true)
	draw_line(Vector2(ic.position.x, ic.end.y), Vector2(ic.position.x + bl, ic.end.y), bc, 1.2, true)
	draw_line(Vector2(ic.end.x - bl, ic.end.y), Vector2(ic.end.x, ic.end.y), bc, 1.2, true)
	draw_line(Vector2(ic.end.x, ic.end.y - bl), Vector2(ic.end.x, ic.end.y), bc, 1.2, true)

	# 标题
	var tx := pr.position.x + 22.0
	var ty := pr.position.y + 44.0
	var kicker := "SYMBIO · 使用说明"
	draw_string(bold_font, Vector2(tx, ty), kicker, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.84, 0.74, 0.52, 0.95 * rv))
	var title := "使用说明"
	draw_string(bold_font, Vector2(tx, ty + 36.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 27, Color(0.96, 0.93, 0.86, rv))
	var tw := bold_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x
	draw_string(font, Vector2(tx + tw + 14.0, ty + 33.0), "把每个功能，用大白话说清楚", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.62, 0.68, 0.78, 0.88 * rv))

	# 标题下的分隔线
	var dy := pr.position.y + HEADER_H - 10.0
	draw_line(Vector2(pr.position.x + 22.0, dy), Vector2(W * 0.5 - 22.0, dy), Color(0.72, 0.68, 0.58, 0.24 * rv), 1.0, true)
	draw_line(Vector2(W * 0.5 + 22.0, dy), Vector2(pr.end.x - 22.0, dy), Color(0.72, 0.68, 0.58, 0.24 * rv), 1.0, true)
	draw_circle(Vector2(W * 0.5, dy), 2.2, Color(0.92, 0.82, 0.60, 0.60 * rv))

	# 底部渐隐，提示下面还有内容
	if _scroll != null:
		var sr := Rect2(_scroll.position, _scroll.size)
		var fade_h := 26.0
		var steps := 10
		for i in steps:
			var a := float(i) / float(steps - 1)
			var yy := sr.end.y - fade_h + fade_h * float(i) / float(steps)
			draw_rect(Rect2(sr.position.x, yy, sr.size.x - 8.0, fade_h / float(steps) + 0.5), Color(0.040, 0.060, 0.098, 0.90 * a * rv), true)

# ---------- 调试参数 ----------

func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--guide-scroll:"):
			_debug_scroll = int(a.split(":")[1])
		elif a.begins_with("--guide-wait:"):
			_debug_wait = maxf(0.05, float(a.split(":")[1]))
		elif a.begins_with("--guide-shot:"):
			_debug_shot = a.substr("--guide-shot:".length())
		elif a.begins_with("--guide-drag:"):
			_debug_drag = float(a.split(":")[1])
	if _debug_drag != 0.0:
		call_deferred("_debug_do_drag")
	if _debug_scroll >= 0:
		call_deferred("_apply_debug_scroll")
	if _debug_shot != "":
		call_deferred("_debug_save_shot")

func _apply_debug_scroll() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if _scroll != null:
		_scroll.scroll_vertical = maxi(0, _debug_scroll)
	queue_redraw()

func _debug_do_drag() -> void:
	await get_tree().create_timer(0.55).timeout
	var x := _panel_rect.get_center().x
	var y0 := _scroll.position.y + _scroll.size.y * 0.55
	var down := InputEventScreenTouch.new()
	down.index = 0
	down.pressed = true
	down.position = Vector2(x, y0)
	get_viewport().push_input(down, true)
	var steps := 8
	for i in range(1, steps + 1):
		var d := InputEventScreenDrag.new()
		d.index = 0
		d.position = Vector2(x, y0 + _debug_drag * float(i) / float(steps))
		d.relative = Vector2(0.0, _debug_drag / float(steps))
		get_viewport().push_input(d, true)
		await get_tree().process_frame
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.pressed = false
	up.position = Vector2(x, y0 + _debug_drag)
	get_viewport().push_input(up, true)
	await get_tree().process_frame

func _debug_save_shot() -> void:
	await get_tree().create_timer(_debug_wait).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		var p := _debug_shot
		if not p.is_absolute_path():
			p = ProjectSettings.globalize_path("res://" + p)
		DirAccess.make_dir_recursive_absolute(p.get_base_dir())
		img.save_png(p)
		print("[guide] shot saved: ", p)
	get_tree().quit()