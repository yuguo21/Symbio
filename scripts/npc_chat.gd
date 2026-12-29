extends Control
## 宠物对话模块（原 AI 弹幕模块，与宠物模块整合为一个功能）
## 玩家在底部输入框发消息，本地组件模型（Qwen3.5-0.8B，LlmService）生成回复，
## 由场景里的宠物用头顶对话框回复玩家（淡入淡出，见 pet.gd / pet_bubble.gd），不再是弹幕飘过
## 挂在公共 control_bar.gd 上，125 个场景自动生效；输入框区域让给键盘/按钮，其余不挡触摸
## 模型能力：prompt_format = "qwen3"，能读中文，中文直连模型不翻译，
## 回复语言跟随玩家（说中文回中文、说英文回英文）；不等时、不设超时、没有本地保底话术，一直等到模型回答完

const PetData := preload("res://scripts/pet_service.gd")
const BTN_H := 34.0
const MARGIN_X := 24.0
const MARGIN_BOTTOM := 16.0
## AI 回复：不限制最大 token 数（一直生成到模型自然结束或上下文写满），也不限制等待/回复时间
## 回复字符数也不做截断，模型说多长就原样显示、保存
const AI_UNLIMITED_TOKENS := -1
const PLACEHOLDER := "和宠物说点什么…"
## 聊天记录持久化：存在手机应用私有目录，重启不丢；最多保留最近 LOG_MAX_ROUNDS 轮
const LOG_PATH := "user://chat_history.json"
const LOG_MAX_ROUNDS := 300
const LOG_SCROLL_H := 220.0
## 聊天记录设置（字号 / 朗读开关 / 朗读音色）存在本地
const LOG_FS_PATH := "user://chat_prefs.json"
const LOG_FS_DEFAULT := 13
const LOG_FS_MIN := 9
const LOG_FS_MAX := 36
const LOG_FS_LEGACY := {"small": 13, "medium": 16, "large": 20}
const LOG_TTS_ROW_H := 34.0
const LOG_PANEL_CHROME_H := 62.0 + LOG_TTS_ROW_H + 8.0
## 玩家自定义人设：四种宠物各一份，存在本地 JSON；聊天时作为 system 消息发给模型，留空则退回裸聊天
const PERSONA_PATH := "user://persona.json"
const PERSONA_MAX_CHARS := 300
const PERSONA_PLACEHOLDER := "例如：你是豆豆，一只陪玩家夜里散步的小狗。说话短、口语，句尾常带「汪！」，不讲大道理，玩家累了先安慰。"
const PERSONA_HINT_DEFAULT := "写给这只宠物的人设，聊天时会作为系统设定发给模型；留空则按原始方式聊天。"

var font: SystemFont
var _edit: LineEdit
var _btn: Button
var _input_row: HBoxContainer

# 聊天记录面板
var _log: Array = []          # [{"t": unix, "pet": "dog", "u": 玩家原话, "a": 宠物回复}]
var _log_btn: Button
var _log_panel: PanelContainer
var _log_scroll: ScrollContainer
var _log_list: VBoxContainer
var _log_open := false
var _log_clear_btn: Button
var _log_clear_armed := 0.0
var _log_wrap_w := 0.0
var _log_fs := LOG_FS_DEFAULT
var _log_fs_val: Label
var _log_fs_dec_btn: Button
var _log_fs_inc_btn: Button
# 聊天记录朗读（系统 TTS）：默认关闭；机器没有可用系统语音时不能开启
var _tts_feature_ok := false
var _tts_available := false
var _tts_want_enabled := false
var _tts_enabled := false
var _tts_voices: Array = []
var _tts_voice_id := ""
var _tts_btn: Button
var _tts_voice_opt: OptionButton
var _tts_replay_btn: Button
var _tts_stop_btn: Button
var _tts_utt_id := 0
var _tts_retry_sec := 0.0
# 长回复按句子分段朗读（系统 TTS 单次输入有长度上限，分段后可完整读完）
const TTS_CHUNK_CHARS := 900
var _tts_chunks: PackedStringArray = PackedStringArray()
var _tts_playing := false
var _tts_silent_sec := 0.0
# 长期记忆自动抽取：每轮宠物回复完成后，用同一个 0.8B 模型在后台整理本轮记忆
const MEM_EXTRACT_MAX_TOKENS := 96
const MEM_SCROLL_H := 150.0
var _mem_extracting := false
var _mem_extract_buf := ""
var _mem_extract_round: Dictionary = {}
var _mem_queue: Array = []
var _pending_idx := -1       # 当前正在生成的那一轮在 _log 里的下标（-1 表示没有）
var _last_stream_save_ms := 0
var _last_stream_scroll_ms := 0

# 人设面板
var _personas: Dictionary = {}   # {"dog": "...", "cat": "...", "pig": "...", "deer": "..."}
var _persona_btn: Button
var _persona_panel: PanelContainer
var _persona_title: Label
var _persona_edit: TextEdit
var _persona_hint: Label
var _persona_open := false

# 长期记忆面板（每只宠物各一份；玩家可新增/修改/删除）
var _mem_btn: Button
var _mem_panel: PanelContainer
var _mem_title: Label
var _mem_scroll: ScrollContainer
var _mem_list: VBoxContainer
var _mem_add_role: OptionButton
var _mem_add_edit: LineEdit
var _mem_open := false
var _mem_focus_edit: LineEdit = null

var _enabled := false
var _greeted := false
var _user_text := ""
var _model_text := ""  # 实际喂给模型的文本（qwen3 下就是玩家原文）
var _ai_active := false
var _ai_buf := ""
var _ai_token := 0
var _status_hold := 0.0

var _cry_emitted := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "SimHei", "Arial"])

	_load_log()
	_load_log_prefs()
	_load_personas()
	_build_input_row()
	_refresh_tts_voices()
	_sync_log_font_controls()
	_sync_tts_controls()
	LlmService.chunk.connect(_on_chunk)
	LlmService.finished.connect(_on_finished)
	LlmService.failed.connect(_on_failed)
	PetService.changed.connect(_on_pet_changed)

	# 宠物模块模式：没下载模型组件（或宠物被关闭）时整个输入行隐藏，不影响正常游戏
	_enabled = _want_enabled()
	visible = _enabled
	# 调试：--chat:你好 自动发一条消息并走完整回复流程
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--chat:") and _enabled:
			_debug_auto_send(a.substr("--chat:".length()))
	# 进场景后宠物先打个招呼
	call_deferred("_greet")

func _want_enabled() -> bool:
	if str(PetService.pet_id) == "":
		return false
	return LlmService.is_component_ready() or bool(PetService.force_show)

func is_enabled() -> bool:
	return _enabled

func set_enabled(on: bool) -> void:
	if _enabled == on:
		return
	_enabled = on
	visible = on
	if not on:
		_close_log_panel()
		_close_persona_panel()
		_close_memory_panel()
		_tts_stop()
		if _edit != null and _edit.has_focus():
			_edit.release_focus()
		LlmService.typing = false
		DisplayServer.virtual_keyboard_hide()
		_ai_token += 1
		_abort_pending_round()
		if _ai_active:
			_ai_active = false
			LlmService.cancel()
		var pet := _pet()
		if pet != null and pet.has_method("cancel_speech"):
			pet.cancel_speech()
		_set_status("")
	else:
		if not _greeted:
			_greet()

func _on_pet_changed() -> void:
	_close_log_panel()
	_close_persona_panel()
	_close_memory_panel()
	_tts_stop()
	var on := _want_enabled()
	set_enabled(on)
	if on:
		_announce()

func _exit_tree() -> void:
	_tts_stop()
	LlmService.typing = false
	_abort_pending_round()
	_mem_queue.clear()
	var was_extracting := _mem_extracting
	_mem_extracting = false
	_mem_extract_round = {}
	_mem_extract_buf = ""
	if _ai_active or was_extracting:
		_ai_active = false
		LlmService.cancel()

func _build_input_row() -> void:
	_input_row = HBoxContainer.new()
	_input_row.add_theme_constant_override("separation", 8)
	_input_row.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_input_row)

	_edit = LineEdit.new()
	_edit.placeholder_text = PLACEHOLDER
	_edit.max_length = 60
	_edit.custom_minimum_size = Vector2(0.0, BTN_H)
	_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit.focus_mode = Control.FOCUS_ALL
	_edit.mouse_default_cursor_shape = Control.CURSOR_IBEAM
	_edit.add_theme_font_override("font", font)
	_edit.add_theme_font_size_override("font_size", 14)
	_edit.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0))
	_edit.add_theme_color_override("font_placeholder_color", Color(0.55, 0.63, 0.74, 0.95))
	_edit.add_theme_color_override("caret_color", Color(0.62, 0.84, 1.0))
	_edit.add_theme_stylebox_override("normal", _sb(Color(0.06, 0.075, 0.10, 0.84), Color(0.24, 0.30, 0.38, 0.90), 10.0, 4.0))
	_edit.add_theme_stylebox_override("focus", _sb(Color(0.07, 0.09, 0.125, 0.92), Color(0.42, 0.72, 0.96, 0.95), 10.0, 4.0))
	_edit.text_submitted.connect(_on_text_submitted)
	_edit.focus_entered.connect(_on_edit_focus)
	_edit.focus_exited.connect(_on_edit_blur)
	_input_row.add_child(_edit)

	_persona_btn = Button.new()
	_persona_btn.text = "人设"
	_persona_btn.tooltip_text = "给这只宠物写一份属于你的人设"
	_persona_btn.focus_mode = Control.FOCUS_NONE
	_persona_btn.custom_minimum_size = Vector2(46.0, BTN_H)
	_persona_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_persona_btn.add_theme_font_override("font", font)
	_persona_btn.add_theme_font_size_override("font_size", 14)
	_persona_btn.add_theme_stylebox_override("normal", _sb(Color(0.08, 0.12, 0.17, 0.84), Color(0.28, 0.38, 0.50, 0.90), 8.0, 4.0))
	_persona_btn.add_theme_stylebox_override("hover", _sb(Color(0.12, 0.20, 0.28, 0.94), Color(0.45, 0.68, 0.92, 0.95), 8.0, 4.0))
	_persona_btn.add_theme_stylebox_override("pressed", _sb(Color(0.16, 0.30, 0.44, 0.96), Color(0.62, 0.86, 1.0), 8.0, 4.0))
	_persona_btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_persona_btn.add_theme_color_override("font_color", Color(0.90, 0.96, 1.0))
	_persona_btn.pressed.connect(_on_persona_pressed)
	_input_row.add_child(_persona_btn)

	_mem_btn = _make_small_btn("记忆", "查看或修改这只宠物的长期记忆", 46.0)
	_mem_btn.add_theme_font_size_override("font_size", 14)
	_mem_btn.add_theme_stylebox_override("normal", _sb(Color(0.08, 0.12, 0.17, 0.84), Color(0.28, 0.38, 0.50, 0.90), 8.0, 4.0))
	_mem_btn.add_theme_stylebox_override("hover", _sb(Color(0.12, 0.20, 0.28, 0.94), Color(0.45, 0.68, 0.92, 0.95), 8.0, 4.0))
	_mem_btn.add_theme_stylebox_override("pressed", _sb(Color(0.16, 0.30, 0.44, 0.96), Color(0.62, 0.86, 1.0), 8.0, 4.0))
	_mem_btn.pressed.connect(_on_memory_pressed)
	_input_row.add_child(_mem_btn)

	_log_btn = Button.new()
	_log_btn.text = "记录"
	_log_btn.tooltip_text = "看看你和宠物都说了什么"
	_log_btn.focus_mode = Control.FOCUS_NONE
	_log_btn.custom_minimum_size = Vector2(46.0, BTN_H)
	_log_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_log_btn.add_theme_font_override("font", font)
	_log_btn.add_theme_font_size_override("font_size", 14)
	_log_btn.add_theme_stylebox_override("normal", _sb(Color(0.08, 0.12, 0.17, 0.84), Color(0.28, 0.38, 0.50, 0.90), 8.0, 4.0))
	_log_btn.add_theme_stylebox_override("hover", _sb(Color(0.12, 0.20, 0.28, 0.94), Color(0.45, 0.68, 0.92, 0.95), 8.0, 4.0))
	_log_btn.add_theme_stylebox_override("pressed", _sb(Color(0.16, 0.30, 0.44, 0.96), Color(0.62, 0.86, 1.0), 8.0, 4.0))
	_log_btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_log_btn.add_theme_color_override("font_color", Color(0.90, 0.96, 1.0))
	_log_btn.pressed.connect(_on_log_pressed)
	_input_row.add_child(_log_btn)

	_btn = Button.new()
	_btn.text = "发送"
	_btn.focus_mode = Control.FOCUS_NONE
	_btn.custom_minimum_size = Vector2(60.0, BTN_H)
	_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_btn.add_theme_font_override("font", font)
	_btn.add_theme_font_size_override("font_size", 14)
	_btn.add_theme_stylebox_override("normal", _sb(Color(0.10, 0.20, 0.30, 0.86), Color(0.35, 0.62, 0.90, 0.92), 12.0, 4.0))
	_btn.add_theme_stylebox_override("hover", _sb(Color(0.13, 0.26, 0.38, 0.94), Color(0.52, 0.78, 1.0, 0.95), 12.0, 4.0))
	_btn.add_theme_stylebox_override("pressed", _sb(Color(0.16, 0.32, 0.46, 0.96), Color(0.62, 0.86, 1.0), 12.0, 4.0))
	_btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_btn.add_theme_color_override("font_color", Color(0.90, 0.96, 1.0))
	_btn.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	_btn.pressed.connect(_on_send_pressed)
	_input_row.add_child(_btn)

	_build_log_panel()
	_build_persona_panel()
	_build_memory_panel()

func _build_persona_panel() -> void:
	_persona_panel = PanelContainer.new()
	_persona_panel.visible = false
	_persona_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.10, 0.95)
	sb.border_color = Color(0.30, 0.44, 0.60, 0.90)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	_persona_panel.add_theme_stylebox_override("panel", sb)
	add_child(_persona_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_persona_panel.add_child(vb)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	vb.add_child(head)
	_persona_title = Label.new()
	_persona_title.text = "宠物人设"
	_persona_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_persona_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_persona_title.add_theme_font_override("font", font)
	_persona_title.add_theme_font_size_override("font_size", 15)
	_persona_title.add_theme_color_override("font_color", Color(0.62, 0.84, 1.0))
	head.add_child(_persona_title)
	var close_btn := _make_small_btn("关闭", "", 56.0)
	close_btn.pressed.connect(_on_persona_close_pressed)
	head.add_child(close_btn)

	_persona_hint = Label.new()
	_persona_hint.text = PERSONA_HINT_DEFAULT
	_persona_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_persona_hint.add_theme_font_override("font", font)
	_persona_hint.add_theme_font_size_override("font_size", 12)
	_persona_hint.add_theme_color_override("font_color", Color(0.62, 0.70, 0.80))
	vb.add_child(_persona_hint)

	_persona_edit = TextEdit.new()
	_persona_edit.placeholder_text = PERSONA_PLACEHOLDER
	_persona_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_persona_edit.custom_minimum_size = Vector2(240.0, 120.0)
	_persona_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_persona_edit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_persona_edit.focus_mode = Control.FOCUS_ALL
	_persona_edit.mouse_default_cursor_shape = Control.CURSOR_IBEAM
	_persona_edit.add_theme_font_override("font", font)
	_persona_edit.add_theme_font_size_override("font_size", 14)
	_persona_edit.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0))
	_persona_edit.add_theme_color_override("font_placeholder_color", Color(0.55, 0.63, 0.74, 0.95))
	_persona_edit.add_theme_color_override("caret_color", Color(0.62, 0.84, 1.0))
	_persona_edit.add_theme_stylebox_override("normal", _sb(Color(0.06, 0.075, 0.10, 0.90), Color(0.24, 0.30, 0.38, 0.90), 10.0, 6.0))
	_persona_edit.add_theme_stylebox_override("focus", _sb(Color(0.07, 0.09, 0.125, 0.95), Color(0.42, 0.72, 0.96, 0.95), 10.0, 6.0))
	_persona_edit.focus_entered.connect(_on_persona_focus)
	_persona_edit.focus_exited.connect(_on_persona_blur)
	_persona_edit.text_changed.connect(_on_persona_text_changed)
	vb.add_child(_persona_edit)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vb.add_child(row)
	var clear_btn := _make_small_btn("清空", "清掉输入框里的内容，再点保存才会生效", 56.0)
	clear_btn.pressed.connect(_on_persona_clear_pressed)
	row.add_child(clear_btn)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)
	var save_btn := _make_small_btn("保存", "保存这只宠物的人设", 68.0)
	save_btn.pressed.connect(_on_persona_save_pressed)
	row.add_child(save_btn)

# ---------- 长期记忆面板：查看约定 + 新增 / 修改 / 删除记忆 ----------

func _build_memory_panel() -> void:
	_mem_panel = PanelContainer.new()
	_mem_panel.visible = false
	_mem_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.10, 0.95)
	sb.border_color = Color(0.30, 0.44, 0.60, 0.90)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	_mem_panel.add_theme_stylebox_override("panel", sb)
	add_child(_mem_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	_mem_panel.add_child(vb)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	vb.add_child(head)
	_mem_title = Label.new()
	_mem_title.text = "长期记忆"
	_mem_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mem_title.clip_text = true
	_mem_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_mem_title.add_theme_font_override("font", font)
	_mem_title.add_theme_font_size_override("font_size", 15)
	_mem_title.add_theme_color_override("font_color", Color(0.62, 0.84, 1.0))
	head.add_child(_mem_title)
	var close_btn := _make_small_btn("关闭", "", 48.0)
	close_btn.pressed.connect(_on_memory_close_pressed)
	head.add_child(close_btn)

	# 约定写给玩家看：我代表用户，你代表助手；每条记忆带角色标签
	var agreement := Label.new()
	agreement.text = MemoryService.PLAYER_AGREEMENT
	agreement.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	agreement.add_theme_font_override("font", font)
	agreement.add_theme_font_size_override("font_size", 11)
	agreement.add_theme_color_override("font_color", Color(0.72, 0.82, 0.92))
	vb.add_child(agreement)

	var add_row := HBoxContainer.new()
	add_row.add_theme_constant_override("separation", 6)
	vb.add_child(add_row)
	_mem_add_role = _make_role_option(MemoryService.ROLE_USER)
	add_row.add_child(_mem_add_role)
	_mem_add_edit = LineEdit.new()
	_mem_add_edit.placeholder_text = "手动新增一条，例如：我喜欢下雨天"
	_mem_add_edit.max_length = MemoryService.MAX_TEXT_CHARS
	_mem_add_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mem_add_edit.custom_minimum_size = Vector2(90.0, BTN_H)
	_style_line_edit(_mem_add_edit, 13)
	_mem_add_edit.focus_entered.connect(_on_memory_field_focus.bind(_mem_add_edit))
	_mem_add_edit.focus_exited.connect(_on_memory_field_blur.bind(_mem_add_edit))
	_mem_add_edit.text_submitted.connect(func(_t): _on_memory_add_pressed())
	add_row.add_child(_mem_add_edit)
	var add_btn := _make_small_btn("新增", "把这条记忆加入当前宠物", 50.0)
	add_btn.pressed.connect(_on_memory_add_pressed)
	add_row.add_child(add_btn)

	_mem_scroll = ScrollContainer.new()
	_mem_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mem_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_mem_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_mem_scroll.custom_minimum_size = Vector2(240.0, MEM_SCROLL_H)
	vb.add_child(_mem_scroll)

	_mem_list = VBoxContainer.new()
	_mem_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mem_list.add_theme_constant_override("separation", 4)
	_mem_scroll.add_child(_mem_list)

func _make_role_option(role: String) -> OptionButton:
	var opt := OptionButton.new()
	opt.focus_mode = Control.FOCUS_NONE
	opt.custom_minimum_size = Vector2(68.0, BTN_H)
	opt.clip_text = true
	opt.fit_to_longest_item = false
	opt.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	opt.add_theme_font_override("font", font)
	opt.add_theme_font_size_override("font_size", 12)
	opt.add_theme_stylebox_override("normal", _sb(Color(0.08, 0.12, 0.17, 0.84), Color(0.28, 0.38, 0.50, 0.90), 6.0, 6.0))
	opt.add_theme_stylebox_override("hover", _sb(Color(0.12, 0.20, 0.28, 0.94), Color(0.45, 0.68, 0.92, 0.95), 6.0, 6.0))
	opt.add_theme_stylebox_override("pressed", _sb(Color(0.16, 0.30, 0.44, 0.96), Color(0.62, 0.86, 1.0), 8.0, 6.0))
	opt.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	opt.add_theme_color_override("font_color", Color(0.90, 0.96, 1.0))
	opt.add_item(MemoryService.ROLE_USER)
	opt.add_item(MemoryService.ROLE_ASSISTANT)
	opt.select(1 if role == MemoryService.ROLE_ASSISTANT else 0)
	return opt

func _style_line_edit(le: LineEdit, fs: int) -> void:
	le.focus_mode = Control.FOCUS_ALL
	le.mouse_default_cursor_shape = Control.CURSOR_IBEAM
	le.add_theme_font_override("font", font)
	le.add_theme_font_size_override("font_size", fs)
	le.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0))
	le.add_theme_color_override("font_placeholder_color", Color(0.55, 0.63, 0.74, 0.95))
	le.add_theme_color_override("caret_color", Color(0.62, 0.84, 1.0))
	le.add_theme_stylebox_override("normal", _sb(Color(0.06, 0.075, 0.10, 0.90), Color(0.24, 0.30, 0.38, 0.90), 8.0, 4.0))
	le.add_theme_stylebox_override("focus", _sb(Color(0.07, 0.09, 0.125, 0.95), Color(0.42, 0.72, 0.96, 0.95), 8.0, 4.0))

func _scroll_mem_to_bottom() -> void:
	if _mem_scroll == null or not is_inside_tree():
		return
	await get_tree().process_frame
	if _mem_scroll != null and is_instance_valid(_mem_scroll):
		var bar := _mem_scroll.get_v_scroll_bar()
		if bar != null:
			_mem_scroll.scroll_vertical = int(bar.max_value)

func _refresh_memory_panel(scroll_bottom: bool = false) -> void:
	if _mem_list == null or _mem_panel == null:
		return
	var pid := str(PetService.pet_id)
	if _mem_title != null:
		_mem_title.text = ("长期记忆 · " + _persona_pet_name(pid)) if pid != "" else "长期记忆"
	if _mem_focus_edit != null and is_instance_valid(_mem_focus_edit):
		_mem_focus_edit.release_focus()
	if _mem_add_edit != null and _mem_add_edit.has_focus():
		_mem_add_edit.release_focus()
	_mem_focus_edit = null
	for c in _mem_list.get_children():
		_mem_list.remove_child(c)
		c.queue_free()
	var arr: Array = MemoryService.get_memories(pid)
	if arr.is_empty():
		var empty := Label.new()
		empty.text = "还没有记忆。和宠物聊天后，它会自动整理值得记住的事；你也可以在上面手动新增。"
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.add_theme_font_override("font", font)
		empty.add_theme_font_size_override("font_size", 12)
		empty.add_theme_color_override("font_color", Color(0.60, 0.68, 0.78))
		_mem_list.add_child(empty)
	else:
		for it in arr:
			_mem_list.add_child(_make_memory_row(it))
	if scroll_bottom:
		_scroll_mem_to_bottom()

func _make_memory_row(item: Dictionary) -> HBoxContainer:
	var id := int(item.get("id", 0))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var role_opt := _make_role_option(str(item.get("role", MemoryService.ROLE_USER)))
	row.add_child(role_opt)
	var le := LineEdit.new()
	le.text = str(item.get("text", ""))
	le.max_length = MemoryService.MAX_TEXT_CHARS
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.custom_minimum_size = Vector2(110.0, BTN_H)
	_style_line_edit(le, 13)
	le.focus_entered.connect(_on_memory_field_focus.bind(le))
	le.focus_exited.connect(_on_memory_field_blur.bind(le))
	row.add_child(le)
	var save_btn := _make_small_btn("保存", "保存这条记忆的修改", 46.0)
	save_btn.pressed.connect(_on_memory_save_pressed.bind(id, role_opt, le))
	row.add_child(save_btn)
	var del_btn := _make_small_btn("删除", "删除这条记忆", 46.0)
	del_btn.pressed.connect(_on_memory_delete_pressed.bind(id))
	row.add_child(del_btn)
	return row

func _on_memory_pressed() -> void:
	if _mem_open:
		_close_memory_panel()
		return
	_close_log_panel()
	_close_persona_panel()
	if _edit != null:
		_edit.release_focus()
	LlmService.typing = false
	DisplayServer.virtual_keyboard_hide()
	_mem_open = true
	if _mem_panel != null:
		_mem_panel.visible = true
	_refresh_memory_panel(true)

func _close_memory_panel() -> void:
	_mem_open = false
	if _mem_focus_edit != null and is_instance_valid(_mem_focus_edit):
		_mem_focus_edit.release_focus()
	_mem_focus_edit = null
	if _mem_panel != null:
		_mem_panel.visible = false

func _on_memory_close_pressed() -> void:
	_close_memory_panel()

func _on_memory_field_focus(le: LineEdit) -> void:
	_mem_focus_edit = le
	if _enabled:
		LlmService.typing = true

func _on_memory_field_blur(le: LineEdit) -> void:
	if _mem_focus_edit == le:
		_mem_focus_edit = null
	if (_edit == null or not _edit.has_focus()) and (_persona_edit == null or not _persona_edit.has_focus()) and _mem_focus_edit == null:
		LlmService.typing = false

func _on_memory_add_pressed() -> void:
	var pid := str(PetService.pet_id)
	if pid == "" or _mem_add_edit == null or _mem_add_role == null:
		return
	var text := _mem_add_edit.text.strip_edges()
	if text == "":
		return
	var role := _mem_add_role.get_item_text(_mem_add_role.selected)
	var item := MemoryService.add_memory(pid, role, text, "player")
	if not item.is_empty():
		_mem_add_edit.clear()
		_mem_add_edit.placeholder_text = "手动新增一条，例如：我喜欢下雨天"
		_refresh_memory_panel(true)
	else:
		_mem_add_edit.placeholder_text = "这条记忆已经记过了"

func _on_memory_save_pressed(id: int, role_opt: OptionButton, le: LineEdit) -> void:
	var pid := str(PetService.pet_id)
	if pid == "" or role_opt == null or le == null:
		return
	var text := le.text.strip_edges()
	if text == "":
		return
	var role := role_opt.get_item_text(role_opt.selected)
	if _mem_focus_edit == le:
		_mem_focus_edit = null
	le.release_focus()
	if MemoryService.update_memory(pid, id, role, text):
		_refresh_memory_panel(false)

func _on_memory_delete_pressed(id: int) -> void:
	var pid := str(PetService.pet_id)
	if pid == "":
		return
	if _mem_focus_edit != null and is_instance_valid(_mem_focus_edit):
		_mem_focus_edit.release_focus()
	_mem_focus_edit = null
	if MemoryService.delete_memory(pid, id):
		_refresh_memory_panel(false)

func _build_log_panel() -> void:
	_log_panel = PanelContainer.new()
	_log_panel.visible = false
	_log_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.10, 0.95)
	sb.border_color = Color(0.30, 0.44, 0.60, 0.90)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	_log_panel.add_theme_stylebox_override("panel", sb)
	add_child(_log_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_log_panel.add_child(vb)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	vb.add_child(head)
	var title := Label.new()
	title.text = "聊天记录"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", font)
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(0.62, 0.84, 1.0))
	head.add_child(title)
	# 字号：玩家自己加减（9~36），选择结果存在本地
	_log_fs_dec_btn = _make_small_btn("A-", "减小聊天记录字号", 34.0)
	_log_fs_dec_btn.pressed.connect(_on_log_font_step.bind(-1))
	head.add_child(_log_fs_dec_btn)
	_log_fs_val = Label.new()
	_log_fs_val.text = str(_log_fs)
	_log_fs_val.tooltip_text = "聊天记录字号（%d~%d）" % [LOG_FS_MIN, LOG_FS_MAX]
	_log_fs_val.custom_minimum_size = Vector2(26.0, BTN_H)
	_log_fs_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_log_fs_val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_log_fs_val.add_theme_font_override("font", font)
	_log_fs_val.add_theme_font_size_override("font_size", 13)
	_log_fs_val.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0))
	head.add_child(_log_fs_val)
	_log_fs_inc_btn = _make_small_btn("A+", "增大聊天记录字号", 34.0)
	_log_fs_inc_btn.pressed.connect(_on_log_font_step.bind(1))
	head.add_child(_log_fs_inc_btn)
	_log_clear_btn = _make_small_btn("清空", "点两次清空全部聊天记录", 56.0)
	_log_clear_btn.pressed.connect(_on_log_clear_pressed)
	head.add_child(_log_clear_btn)
	var close_btn := _make_small_btn("关闭", "", 48.0)
	close_btn.pressed.connect(_on_log_close_pressed)
	head.add_child(close_btn)

	# 朗读行：系统 TTS 开关 + 音色选择 + 停止；默认关闭，没有系统语音时全部不可用
	var tts_row := HBoxContainer.new()
	tts_row.add_theme_constant_override("separation", 6)
	vb.add_child(tts_row)
	_tts_btn = _make_small_btn("朗读：关", "开启后自动朗读宠物的回复（使用机器自带 TTS）", 92.0)
	_tts_btn.pressed.connect(_on_tts_toggle_pressed)
	tts_row.add_child(_tts_btn)
	_tts_voice_opt = OptionButton.new()
	_tts_voice_opt.focus_mode = Control.FOCUS_NONE
	_tts_voice_opt.custom_minimum_size = Vector2(120.0, BTN_H)
	_tts_voice_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tts_voice_opt.clip_text = true
	_tts_voice_opt.fit_to_longest_item = false
	_tts_voice_opt.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_tts_voice_opt.add_theme_font_override("font", font)
	_tts_voice_opt.add_theme_font_size_override("font_size", 12)
	_tts_voice_opt.add_theme_stylebox_override("normal", _sb(Color(0.08, 0.12, 0.17, 0.84), Color(0.28, 0.38, 0.50, 0.90), 6.0, 6.0))
	_tts_voice_opt.add_theme_stylebox_override("hover", _sb(Color(0.12, 0.20, 0.28, 0.94), Color(0.45, 0.68, 0.92, 0.95), 6.0, 6.0))
	_tts_voice_opt.add_theme_stylebox_override("pressed", _sb(Color(0.16, 0.30, 0.44, 0.96), Color(0.62, 0.86, 1.0), 8.0, 6.0))
	_tts_voice_opt.add_theme_stylebox_override("disabled", _sb(Color(0.07, 0.09, 0.12, 0.55), Color(0.20, 0.24, 0.30, 0.55), 6.0, 6.0))
	_tts_voice_opt.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_tts_voice_opt.add_theme_color_override("font_color", Color(0.90, 0.96, 1.0))
	_tts_voice_opt.add_theme_color_override("font_disabled_color", Color(0.50, 0.56, 0.64))
	_tts_voice_opt.item_selected.connect(_on_tts_voice_selected)
	tts_row.add_child(_tts_voice_opt)
	_tts_replay_btn = _make_small_btn("重读", "重读最近一条宠物回复", 48.0)
	_tts_replay_btn.pressed.connect(_on_tts_replay_pressed)
	tts_row.add_child(_tts_replay_btn)
	_tts_stop_btn = _make_small_btn("停止", "停止朗读", 48.0)
	_tts_stop_btn.pressed.connect(_tts_stop)
	tts_row.add_child(_tts_stop_btn)

	_log_scroll = ScrollContainer.new()
	_log_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_log_scroll.custom_minimum_size = Vector2(240.0, LOG_SCROLL_H)
	vb.add_child(_log_scroll)

	_log_list = VBoxContainer.new()
	_log_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_list.add_theme_constant_override("separation", 3)
	_log_scroll.add_child(_log_list)

func _make_small_btn(label: String, tip: String, min_w: float) -> Button:
	var b := Button.new()
	b.text = label
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(min_w, BTN_H)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_stylebox_override("normal", _sb(Color(0.08, 0.12, 0.17, 0.84), Color(0.28, 0.38, 0.50, 0.90), 6.0, 6.0))
	b.add_theme_stylebox_override("hover", _sb(Color(0.12, 0.20, 0.28, 0.94), Color(0.45, 0.68, 0.92, 0.95), 6.0, 6.0))
	b.add_theme_stylebox_override("pressed", _sb(Color(0.16, 0.30, 0.44, 0.96), Color(0.62, 0.86, 1.0), 8.0, 6.0))
	b.add_theme_stylebox_override("disabled", _sb(Color(0.07, 0.09, 0.12, 0.55), Color(0.20, 0.24, 0.30, 0.55), 6.0, 6.0))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", Color(0.90, 0.96, 1.0))
	b.add_theme_color_override("font_disabled_color", Color(0.45, 0.50, 0.58))
	return b

func _sb(bg: Color, border: Color, mlr: float, radius: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	s.content_margin_left = mlr
	s.content_margin_right = mlr
	s.content_margin_top = 4.0
	s.content_margin_bottom = 4.0
	return s

func _process(dt: float) -> void:
	if not _enabled:
		return
	_layout_row()
	_tick_tts_queue(dt)
	# Android 的系统 TTS 引擎初始化是异步的：打开聊天记录时若语音列表还是空的，定时重试探测
	if _log_open and not _tts_available:
		_tts_retry_sec += dt
		if _tts_retry_sec >= 0.6:
			_tts_retry_sec = 0.0
			_refresh_tts_voices()
	# 记忆抽取排队：模型空闲时再出发（例如上一轮环境低语/短句刚结束）
	if not _mem_extracting and not _ai_active and not _mem_queue.is_empty() and not LlmService.is_busy():
		_maybe_start_memory_extraction()
	# 生成过程中每 0.4 秒把正在流出来的半句落一次盘，应用被系统杀掉也不丢
	if _pending_idx >= 0 and _pending_idx < _log.size():
		var item: Dictionary = _log[_pending_idx]
		var now_ms := Time.get_ticks_msec()
		if bool(item.get("pending", false)) and str(item.get("a", "")) != "" and now_ms - _last_stream_save_ms >= 400:
			_last_stream_save_ms = now_ms
			_save_log()
	if _status_hold > 0.0:
		_status_hold -= dt
		if _status_hold <= 0.0 and not _ai_active:
			_set_status("")
	if _log_clear_armed > 0.0:
		_log_clear_armed -= dt
		if _log_clear_armed <= 0.0 and _log_clear_btn != null:
			_log_clear_btn.text = "清空"

func _layout_row() -> void:
	# 竖屏 720x1280：输入行横跨大部分屏宽，放在底部按钮条（功能按钮那一排）上面一行，避免和它重叠
	var w := clampf(size.x - MARGIN_X * 2.0, 320.0, 660.0)
	# 手机端软键盘弹出后把输入框顶到键盘上方，避免输入时看不见自己打的字
	var kb := 0.0
	if LlmService.typing:
		kb = float(DisplayServer.virtual_keyboard_get_height())
		# 键盘高度是屏幕物理像素，换算成 Control 所在画布坐标
		var screen_h := float(DisplayServer.window_get_size().y)
		if screen_h > 0.0 and size.y > 0.0 and absf(screen_h - size.y) > 1.0:
			kb *= size.y / screen_h
	var base_y := size.y - MARGIN_BOTTOM - BTN_H - 8.0 - BTN_H
	var y := maxf(8.0, base_y - kb)
	var x := MARGIN_X if kb > 0.0 else (size.x - w) * 0.5
	_input_row.size = Vector2(w, BTN_H)
	_input_row.position = Vector2(x, y)
	# 聊天记录面板贴着输入行上方，和输入行同宽，最大高度不超过屏幕的 60%
	if _log_panel != null and _log_open:
		var pw := w
		var avail := maxf(120.0, y - 16.0)
		var ph := minf(avail, maxf(LOG_SCROLL_H + LOG_PANEL_CHROME_H, size.y * 0.6))
		_log_scroll.custom_minimum_size = Vector2(maxf(200.0, pw - 24.0), maxf(80.0, ph - LOG_PANEL_CHROME_H))
		_log_panel.custom_minimum_size = Vector2(pw, 0.0)
		_log_panel.size = Vector2(pw, ph)
		_log_panel.position = Vector2(x, maxf(8.0, y - ph - 8.0))
		var wrap_w := maxf(180.0, pw - 44.0)
		if absf(wrap_w - _log_wrap_w) > 1.0:
			_log_wrap_w = wrap_w
			_apply_log_wrap()
	# 人设面板和聊天记录面板占同一个位置：贴着输入行上方、同宽
	if _persona_panel != null and _persona_open:
		var pw := w
		var avail := maxf(150.0, y - 16.0)
		# 先按输入框最小高度量出面板自身（标题/提示/按钮）占多高，再把剩余高度都给输入框，
		# 这样面板底边始终贴在输入行上方，不会盖住输入行
		var ew := maxf(200.0, pw - 24.0)
		_persona_edit.custom_minimum_size = Vector2(ew, 64.0)
		var min_h := _persona_panel.get_combined_minimum_size().y
		var ph := clampf(320.0, min_h, maxf(min_h, avail))
		_persona_edit.custom_minimum_size = Vector2(ew, 64.0 + maxf(0.0, ph - min_h))
		_persona_panel.custom_minimum_size = Vector2(pw, 0.0)
		_persona_panel.size = Vector2(pw, ph)
		_persona_panel.position = Vector2(x, maxf(8.0, y - ph - 8.0))
	# 长期记忆面板：同样贴着输入行上方、同宽；约定/新增行保留最小高度，列表占剩余空间
	if _mem_panel != null and _mem_open:
		var pw := w
		var avail := maxf(170.0, y - 16.0)
		var ew := maxf(200.0, pw - 24.0)
		_mem_scroll.custom_minimum_size = Vector2(ew, 80.0)
		var min_h := _mem_panel.get_combined_minimum_size().y
		var chrome := maxf(0.0, min_h - 80.0)
		# 记忆少时面板收紧（一行约 42px），多了才长到 62% 屏高并在列表内滚动
		var rows := _mem_list.get_child_count() if _mem_list != null else 0
		var want_scroll := clampf(float(rows) * 42.0 + 12.0, 96.0, 420.0)
		var max_ph := minf(avail, maxf(min_h + 340.0, size.y * 0.62))
		var ph := clampf(chrome + want_scroll, min_h, max_ph)
		_mem_scroll.custom_minimum_size = Vector2(ew, maxf(80.0, ph - chrome))
		_mem_panel.custom_minimum_size = Vector2(pw, 0.0)
		_mem_panel.size = Vector2(pw, ph)
		_mem_panel.position = Vector2(x, maxf(8.0, y - ph - 8.0))

## 给 touch_pad / control_bar 判断触点是否落在输入框/发送按钮/聊天记录面板上
func blocks(pos: Vector2) -> bool:
	if not _enabled or _input_row == null:
		return false
	if _log_panel != null and _log_open and _log_panel.get_global_rect().has_point(pos):
		return true
	if _persona_panel != null and _persona_open and _persona_panel.get_global_rect().has_point(pos):
		return true
	if _mem_panel != null and _mem_open and _mem_panel.get_global_rect().has_point(pos):
		return true
	return _input_row.get_global_rect().grow(4.0).has_point(pos)

func _on_edit_focus() -> void:
	if _enabled:
		LlmService.typing = true

func _on_edit_blur() -> void:
	LlmService.typing = false

func _input(event: InputEvent) -> void:
	if _enabled and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if _log_open:
			_close_log_panel()
			get_viewport().set_input_as_handled()
			return
		if _persona_open:
			_close_persona_panel()
			get_viewport().set_input_as_handled()
			return
		if _mem_open:
			_close_memory_panel()
			get_viewport().set_input_as_handled()
			return
	# 手机端：点输入框以外的地方收起键盘并释放焦点（这一次触摸继续交给摇杆/按钮）
	if not _enabled or not LlmService.typing:
		return
	if event is InputEventScreenTouch and event.pressed:
		var in_ui := _input_row != null and _input_row.get_global_rect().grow(6.0).has_point(event.position)
		if not in_ui and _persona_panel != null and _persona_open and _persona_panel.get_global_rect().has_point(event.position):
			in_ui = true
		if not in_ui and _mem_panel != null and _mem_open and _mem_panel.get_global_rect().has_point(event.position):
			in_ui = true
		if not in_ui:
			if _edit != null:
				_edit.release_focus()
			if _persona_edit != null:
				_persona_edit.release_focus()
			if _mem_focus_edit != null and is_instance_valid(_mem_focus_edit):
				_mem_focus_edit.release_focus()
			if _mem_add_edit != null and _mem_add_edit.has_focus():
				_mem_add_edit.release_focus()
			LlmService.typing = false
			DisplayServer.virtual_keyboard_hide()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if _edit != null:
			_edit.release_focus()
		if _persona_edit != null:
			_persona_edit.release_focus()
		if _mem_focus_edit != null and is_instance_valid(_mem_focus_edit):
			_mem_focus_edit.release_focus()
		if _mem_add_edit != null and _mem_add_edit.has_focus():
			_mem_add_edit.release_focus()
		LlmService.typing = false
		DisplayServer.virtual_keyboard_hide()
		get_viewport().set_input_as_handled()

func _on_send_pressed() -> void:
	_submit()

func _on_text_submitted(_t: String) -> void:
	_submit()

func _submit() -> void:
	if _edit == null:
		return
	var text := _edit.text.strip_edges()
	if text == "":
		return
	_edit.clear()
	_edit.release_focus()
	LlmService.typing = false
	DisplayServer.virtual_keyboard_hide()
	_send_text(text)

func _send_text(text: String) -> void:
	# 上一轮还在生成：先把玩家原话和已生成的半句存进聊天记录，再按最新一条消息回复
	_abort_pending_round()
	_user_text = text
	_model_text = ""
	_cry_emitted = false
	# 上一轮还在生成就先停掉，按最新一条消息回复
	# （若模型正被解卦等外部请求占用，不在这里静默取消，交给 start() 通知对方被抢占）
	if LlmService.is_busy() and LlmService.busy_owner() == "":
		LlmService.cancel()
	_ai_token += 1
	_ai_active = false
	_ai_buf = ""
	# 中文消息原样直连模型，不做翻译
	var raw := _clean_input(text)
	if raw == "":
		_set_status("")
		return
	_start_generation(raw, text)

func _start_generation(model_input: String, original_text: String) -> void:
	_user_text = original_text
	_model_text = model_input
	_ai_active = true
	_ai_buf = ""
	# 玩家发新消息时优先回玩家：把正在后台跑的“记忆整理”这一轮放回队列，稍后再抽
	_preempt_memory_extraction()
	_tts_stop()
	# 先把玩家这一句立刻记进聊天记录并落盘，再开始生成；回复完成后原地补上
	_begin_log_round()
	# 不设倒计时：状态一直显示到模型回答完，或者启动/推理失败为止
	_set_status("宠物正在想…")
	var pet := _pet()
	if pet != null and pet.has_method("chat_reset"):
		pet.chat_reset()
	var prompt := _build_prompt(model_input)
	if "--debug-llm" in OS.get_cmdline_user_args():
		print("[chat] 发送给模型：%s" % model_input)
	# start 失败时 LlmService 会同步发出 failed 信号，由 _on_failed 结束等待；不做本地兜底回复
	# max_tokens = -1：不限制输出长度，一直生成到模型自然结束（EOG）或上下文写满；不设时间上限
	LlmService.start(prompt, AI_UNLIMITED_TOKENS)

## 千问3.5 沿用官方 ChatML：玩家给这只宠物写了人设就作为 system 消息带上（每轮都带，模型本身无跨轮状态），
## 没写人设则是裸聊天（只发玩家原话）；assistant 后空 think 块保持关闭思考模式，直接出正文。
## 同一只宠物的上一轮 AI 回答会作为 assistant 消息放回上下文（来自全局 AssistantService），让模型接着自己刚说过的话聊
func _build_prompt(user_text: String) -> String:
	var pet_id := str(PetService.pet_id)
	var persona := _persona_for(pet_id)
	# 长期记忆块（约定 + 该宠物的记忆）；没记忆时为空串，不额外加 system
	var mem_block := MemoryService.build_prompt_block(pet_id, user_text)
	var sys_text := ""
	if persona != "":
		sys_text = persona
	if mem_block != "":
		if sys_text != "":
			sys_text += "\n\n"
		sys_text += mem_block
	var sys := ""
	if sys_text != "":
		sys = "<|im_start|>system\n" + sys_text + "<|im_end|>\n"
	if mem_block != "" and "--debug-llm" in OS.get_cmdline_user_args():
		print("[memory] 注入长期记忆（%s）：%d 字" % [pet_id, mem_block.length()])
	var prev_assistant := ""
	var prev_pet := ""
	if AssistantService.has_reply():
		var latest: Dictionary = AssistantService.get_latest()
		prev_pet = str(latest.get("pet", ""))
		if prev_pet == pet_id:
			prev_assistant = str(latest.get("text", "")).strip_edges()
	var ctx := ""
	if prev_assistant != "":
		# 与关闭思考模式的 assistant 轮格式保持一致：空 think 块 + 上轮回答
		ctx = "<|im_start|>assistant\n<think>\n\n</think>\n\n" + prev_assistant + "<|im_end|>\n"
		if "--debug-llm" in OS.get_cmdline_user_args():
			print("[chat] 上下文加入上轮 assistant 消息（%s，%d 字）：%s" % [pet_id, prev_assistant.length(), prev_assistant.substr(0, 50)])
	return sys + ctx + "<|im_start|>user\n" + user_text + "<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n"

func _on_chunk(text: String) -> void:
	# 正在后台整理记忆时，模型的输出归记忆抽取，不能进聊天气泡
	if _mem_extracting:
		_mem_extract_buf += text
		return
	if not _enabled or not _ai_active or text == "":
		return
	_ai_buf += text
	var shown := _visible_text(_ai_buf)
	_check_ai_cry(shown)
	# 不限语种，只挡对话模板标记；换行/制表等控制符在气泡里显示成空格（长回复可跨段）
	var clean := _stream_clean(shown)
	if clean == "":
		return
	# 边生成边补到聊天记录里，打开记录面板或中途退出也不会丢
	_update_pending_stream(clean)
	var pet := _pet()
	if pet != null and pet.has_method("chat_stream"):
		pet.chat_stream(clean)

func _on_finished(text: String) -> void:
	# 后台记忆抽取结束（优先于聊天状态判断：抽取可能发生在宠物切走/模块关闭后）
	if _mem_extracting:
		_finish_memory_extraction(text if text.strip_edges() != "" else _mem_extract_buf)
		return
	if not _enabled or not _ai_active:
		call_deferred("_maybe_start_memory_extraction")
		return
	if text.strip_edges() == "":
		_ai_active = false
		_end_no_reply("模型返回空回复")
		return
	_check_ai_cry(_visible_text(text))
	var final_text := _normalize_reply(text.strip_edges())
	_ai_active = false
	_set_status("")
	if _is_valid_reply(final_text, _model_text):
		LlmService._log("模型回复通过校验：%s" % final_text)
		if "--debug-llm" in OS.get_cmdline_user_args():
			print("[chat] 模型回复：%s" % final_text)
		# 先把 AI 最新回答写进全局 Assistant，再把完整回复写进聊天记录并落盘，避免界面异常影响记录
		var pet_id := str(PetService.pet_id)
		AssistantService.set_latest_reply(final_text, pet_id)
		if "--debug-llm" in OS.get_cmdline_user_args():
			print("[chat] Assistant 已更新最新回答（%s）：%s" % [pet_id, final_text.substr(0, 40)])
		_record_round(final_text)
		var pet := _pet()
		if pet != null and pet.has_method("chat_finish"):
			pet.chat_finish(final_text)
		# 朗读开关打开时自动朗读宠物的完整回复（只读 AI 的回复，不读玩家的话）
		_tts_speak(final_text)
		# 每条 AI 回复完成后，用同一个 0.8B 模型在后台自动抽取本轮值得长期记住的内容
		_queue_memory_extraction(_model_text, final_text, pet_id)
	else:
		_end_no_reply("回复未通过校验：%s" % final_text)

func _on_failed(reason: String) -> void:
	if _mem_extracting:
		_fail_memory_extraction(reason)
		return
	if not _enabled or not _ai_active:
		call_deferred("_maybe_start_memory_extraction")
		return
	_ai_active = false
	_end_no_reply("模型调用失败：%s" % reason)

# ---------- 长期记忆自动抽取：每轮宠物回复后，用同一个 0.8B 模型在后台整理 ----------
# 抽取和聊天共用单请求的本地模型：聊天优先。玩家发新消息会打断抽取（这一轮放回队列，之后重做）。

func _queue_memory_extraction(user_text: String, assistant_text: String, pet_id: String) -> void:
	var u := user_text.strip_edges()
	var a := assistant_text.strip_edges()
	if pet_id.strip_edges() == "" or u == "" or a == "":
		return
	_mem_queue.append({"u": u, "a": a, "pet": pet_id})
	while _mem_queue.size() > 8:
		_mem_queue.pop_front()
	call_deferred("_maybe_start_memory_extraction")

func _maybe_start_memory_extraction() -> void:
	if _mem_extracting or _ai_active or not _enabled:
		return
	if _mem_queue.is_empty():
		return
	if LlmService.is_busy():
		return
	var round_item: Dictionary = _mem_queue.pop_front()
	var prompt := MemoryService.build_extraction_prompt(str(round_item.get("u", "")), str(round_item.get("a", "")))
	if prompt == "":
		call_deferred("_maybe_start_memory_extraction")
		return
	_mem_extracting = true
	_mem_extract_buf = ""
	_mem_extract_round = round_item
	_set_status("宠物在整理记忆…")
	# 低温度、限制长度：只要短记忆行；start 失败会同步发 failed，由 _fail_memory_extraction 复位
	var ok: bool = LlmService.start(prompt, MEM_EXTRACT_MAX_TOKENS, 0.15, 0.9, 20, 1.05)
	if not ok and _mem_extracting:
		_mem_extracting = false
		_mem_extract_round = {}
		_mem_extract_buf = ""
		_set_status("")

## 玩家发新消息或需要立刻用模型：腾出模型；被中途打断的这一轮重新排到队首，之后再抽
func _preempt_memory_extraction() -> void:
	if not _mem_extracting:
		return
	if not _mem_extract_round.is_empty():
		_mem_queue.push_front(_mem_extract_round)
		while _mem_queue.size() > 8:
			_mem_queue.pop_back()
	_mem_extracting = false
	_mem_extract_buf = ""
	_mem_extract_round = {}
	_set_status("")

func _finish_memory_extraction(text: String) -> void:
	var round_item: Dictionary = _mem_extract_round
	_mem_extracting = false
	_mem_extract_buf = ""
	_mem_extract_round = {}
	if not _ai_active and _status_hold <= 0.0:
		_set_status("")
	var pet_id := str(round_item.get("pet", ""))
	var entries: Array = MemoryService.parse_extraction_output(text, str(round_item.get("u", "")), str(round_item.get("a", "")))
	var added := 0
	for e in entries:
		var item: Dictionary = MemoryService.add_memory(pet_id, str(e.get("role", "")), str(e.get("text", "")), "auto")
		if not item.is_empty():
			added += 1
	if "--debug-llm" in OS.get_cmdline_user_args():
		print("[memory] 抽取完成（%s）：候选 %d 条，新增 %d 条 | 原文：%s" % [pet_id, entries.size(), added, text.strip_edges().substr(0, 200)])
	else:
		LlmService._log("记忆抽取完成（%s）：候选 %d 条，新增 %d 条，原文：%s" % [pet_id, entries.size(), added, text.strip_edges().substr(0, 200)])
	if _mem_open and _mem_focus_edit == null and str(PetService.pet_id) == pet_id:
		_refresh_memory_panel(false)
	call_deferred("_maybe_start_memory_extraction")

func _fail_memory_extraction(reason: String) -> void:
	var round_item: Dictionary = _mem_extract_round
	var pet_id := str(round_item.get("pet", ""))
	_mem_extracting = false
	_mem_extract_buf = ""
	_mem_extract_round = {}
	if not _ai_active and _status_hold <= 0.0:
		_set_status("")
	LlmService._log("记忆抽取失败（%s）：%s" % [pet_id, reason])
	if "--debug-llm" in OS.get_cmdline_user_args():
		print("[memory] 抽取失败（%s）：%s" % [pet_id, reason])
	call_deferred("_maybe_start_memory_extraction")

## 模型没给出可用回复时（启动失败 / 推理失败 / 回复未通过校验）：结束等待，不输出本地保底话术；
## 这一轮已经记录的玩家原话和已生成的半句保留在聊天记录里，不会整轮消失
func _end_no_reply(reason: String) -> void:
	_ai_active = false
	_abort_pending_round()
	LlmService._log("本轮无回复：" + reason)
	if "--debug-llm" in OS.get_cmdline_user_args():
		print("[chat] 本轮无回复：%s" % reason)
	var pet := _pet()
	if pet != null and pet.has_method("cancel_speech"):
		pet.cancel_speech()
	_set_status("")
	call_deferred("_maybe_start_memory_extraction")

## 回复质量校验：不限语种，只挡复读、模板标记、照抄提示词、连字乱码、残缺标点
func _is_valid_reply(s: String, user_text: String) -> bool:
	return _is_valid_reply_any(s, user_text)

func _clean_input(text: String) -> String:
	var s := ""
	for i in text.length():
		var c := text.unicode_at(i)
		if c == 9 or c == 10 or c == 13:
			s += " "
		elif c >= 32:
			s += char(c)
	s = _collapse_same_punct(s)
	if s.length() > 120:
		s = s.substr(0, 120)
	return s.strip_edges()

## 连续同一个标点（「，，，，」「。。。」「????」）只留一个，避免异常符号把模型带偏
func _collapse_same_punct(s: String) -> String:
	var out := ""
	var prev := -1
	var run := 0
	for i in s.length():
		var c := s.unicode_at(i)
		var is_p := _is_punct_char(c)
		if is_p and c == prev:
			run += 1
			if run > 1:
				continue
		else:
			run = 1 if is_p else 0
		out += char(c)
		prev = c
	return out

## 中英文标点判定
func _is_punct_char(c: int) -> bool:
	if c >= 33 and c <= 126:
		return not ((c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122))
	return c in [0x3002, 0xff0c, 0x3001, 0xff1b, 0xff1a, 0xff01, 0xff1f, 0x2026, 0x2014, 0xff5e, 0x00b7,
		0x300c, 0x300d, 0x300e, 0x300f, 0x201c, 0x201d, 0x2018, 0x2019]

## 多语言回复校验：不限语种，只挡复读、模板标记、照抄提示词、连字乱码、残缺标点
func _is_valid_reply_any(s: String, user_text: String) -> bool:
	if s.length() < 2:
		return false
	var lower := s.to_lower().strip_edges()
	var u_lower := user_text.to_lower().strip_edges()
	if u_lower != "" and lower == u_lower:
		return false
	if lower.contains("<|") or lower.contains("<think") or lower.contains("im_start") or lower.contains("im_end"):
		return false
	for label in ["user:", "user：", "player:", "player：", "guide:", "guide：", "assistant:", "assistant：",
			"用户：", "用户:", "玩家：", "玩家:", "向导：", "向导:", "助手：", "助手:", "场景：", "场景:",
			"小狗：", "小狗:", "小猫：", "小猫:", "小猪：", "小猪:", "小鹿：", "小鹿:"]:
		if lower.begins_with(str(label).to_lower()):
			return false
	if s.ends_with("：") or s.ends_with(":") or s.ends_with("，") or s.ends_with(","):
		return false
	var han := 0
	var letters := 0
	var run := 1
	var prev := -1
	for i in s.length():
		var c := s.unicode_at(i)
		if c >= 0x4e00 and c <= 0x9fff:
			han += 1
		elif (c >= 65 and c <= 90) or (c >= 97 and c <= 122):
			letters += 1
		if c == prev:
			run += 1
			if run >= 4:
				return false  # 同一个字/符号连刷 4 次以上，基本是退化输出
		else:
			run = 1
		prev = c
	# 至少要有 2 个汉字或 2 个英文字母，纯标点/纯符号判废
	if han < 2 and letters < 2:
		return false
	return true

## 多语言回复规范化：保留中文，去掉控制符与模板标记，合并重复标点
func _normalize_reply_any(s: String) -> String:
	var out := ""
	for i in s.length():
		var c := s.unicode_at(i)
		if c < 32:
			if c == 9 or c == 10 or c == 13:
				out += " "
			continue
		out += char(c)
	out = out.replace("<|im_start|>", "").replace("<|im_end|>", "")
	out = out.replace("<think>", "").replace("</think>", "")
	out = _collapse_same_punct(out).strip_edges()
	# 模型偶尔会模仿长期记忆里的角色标签，回复开头只保留正文
	for tag in ["[助手]", "[用户]", "【助手】", "【用户】", "助手：", "助手:", "用户：", "用户:"]:
		while out.begins_with(tag):
			out = out.substr(tag.length()).strip_edges()
	return out

func _normalize_reply(s: String) -> String:
	return _normalize_reply_any(s)

## 当前场景里的宠物节点（由 control_bar.gd 创建，加入 "pet" 组）
func _pet() -> Node:
	if not is_inside_tree():
		return null
	var n := get_tree().get_first_node_in_group("pet")
	if n != null and is_instance_valid(n):
		return n
	return null

func _scene_path() -> String:
	var sc := get_tree().current_scene
	if sc != null:
		return sc.scene_file_path
	return ""

## 进场景后宠物打个招呼（头顶气泡，淡入淡出）
func _greet() -> void:
	if not _enabled or _greeted:
		return
	_greeted = true
	await get_tree().create_timer(1.0).timeout
	if not is_inside_tree() or not _enabled:
		return
	_announce()

func _announce() -> void:
	var pet := _pet()
	if pet == null or not pet.has_method("say") or not _enabled:
		return
	if pet.has_method("is_speaking") and bool(pet.is_speaking()):
		return
	var info: Dictionary = PetData.PETS.get(str(PetService.pet_id), {})
	var msg := str(info.get("greet", "你好呀，有什么想说的吗？"))
	if "--debug-llm" in OS.get_cmdline_user_args():
		print("[chat] 场景标题：%s，宠物：%s" % [PetService.scene_title_for(_scene_path()), str(PetService.pet_id)])
	pet.say(msg)

func _debug_auto_send(text: String) -> void:
	await get_tree().create_timer(1.0).timeout
	if not is_inside_tree() or not _enabled:
		return
	if _edit != null:
		_edit.text = text
	_submit()

func _set_status(text: String, hold: float = 0.0) -> void:
	_status_hold = hold
	if _edit != null:
		_edit.placeholder_text = text if text != "" else PLACEHOLDER
	if _btn != null:
		_btn.text = "…" if text != "" else "发送"

# ---------- 玩家自定义人设：按宠物分别保存 + 编辑面板 ----------

func _load_personas() -> void:
	_personas.clear()
	if not FileAccess.file_exists(PERSONA_PATH):
		return
	var f := FileAccess.open(PERSONA_PATH, FileAccess.READ)
	if f == null:
		return
	var txt := f.get_as_text()
	f.close()
	var j := JSON.new()
	if j.parse(txt) != OK or typeof(j.data) != TYPE_DICTIONARY:
		return
	var src = j.data.get("personas", {})
	if typeof(src) != TYPE_DICTIONARY:
		return
	for pid in src.keys():
		var v := str(src[pid]).strip_edges()
		if v != "":
			_personas[str(pid)] = v.substr(0, PERSONA_MAX_CHARS)

func _save_personas() -> void:
	var f := FileAccess.open(PERSONA_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"version": 1, "personas": _personas}))
	f.close()

## 当前这只宠物的人设文本；没设置返回空串
func _persona_for(pet_id: String) -> String:
	if pet_id == "":
		return ""
	return str(_personas.get(pet_id, "")).strip_edges()

func _persona_pet_name(pet_id: String) -> String:
	var info: Dictionary = PetData.PETS.get(pet_id, {})
	return str(info.get("name", "宠物"))

func _on_persona_pressed() -> void:
	if _persona_open:
		_close_persona_panel()
		return
	_close_log_panel()
	_close_memory_panel()
	if _edit != null:
		_edit.release_focus()
	LlmService.typing = false
	DisplayServer.virtual_keyboard_hide()
	var pid := str(PetService.pet_id)
	_persona_open = true
	if _persona_title != null:
		_persona_title.text = _persona_pet_name(pid) + "的人设"
	if _persona_edit != null:
		_persona_edit.text = str(_personas.get(pid, ""))
		_persona_edit.release_focus()
	if _persona_hint != null:
		_persona_hint.text = PERSONA_HINT_DEFAULT
	if _persona_panel != null:
		_persona_panel.visible = true

func _close_persona_panel() -> void:
	_persona_open = false
	if _persona_edit != null and _persona_edit.has_focus():
		_persona_edit.release_focus()
	if _persona_panel != null:
		_persona_panel.visible = false

func _on_persona_close_pressed() -> void:
	_close_persona_panel()

func _on_persona_focus() -> void:
	if _enabled:
		LlmService.typing = true

func _on_persona_blur() -> void:
	# 输入框还拿着焦点时不要误关键盘状态
	if _edit == null or not _edit.has_focus():
		LlmService.typing = false

func _on_persona_text_changed() -> void:
	if _persona_hint != null:
		if _persona_edit != null and _persona_edit.text.length() > PERSONA_MAX_CHARS:
			_persona_hint.text = "最多 %d 字，保存时会截掉多余的。" % PERSONA_MAX_CHARS
		else:
			_persona_hint.text = "改好了记得点「保存」才生效。"

func _on_persona_clear_pressed() -> void:
	if _persona_edit != null:
		_persona_edit.text = ""
	if _persona_hint != null:
		_persona_hint.text = "已清空输入框；点「保存」后这只宠物就不再带人设。"

func _on_persona_save_pressed() -> void:
	var pid := str(PetService.pet_id)
	if pid == "" or _persona_edit == null:
		return
	var text := _persona_edit.text.strip_edges()
	if text.length() > PERSONA_MAX_CHARS:
		text = text.substr(0, PERSONA_MAX_CHARS).strip_edges()
		_persona_edit.text = text
	if text == "":
		_personas.erase(pid)
	else:
		_personas[pid] = text
	_save_personas()
	if _persona_hint != null:
		_persona_hint.text = ("已保存「%s」的人设。" % _persona_pet_name(pid)) if text != "" else "已清空人设，这只宠物将按原始方式聊天。"

# ---------- 聊天记录：持久化 + 查看面板 ----------

## 流式文本清洗：控制符转空格，挡对话模板标记
func _stream_clean(shown: String) -> String:
	var clean := ""
	for i in shown.length():
		var c := shown.unicode_at(i)
		if c == 9 or c == 10 or c == 13:
			clean += " "
		elif c >= 32:
			clean += char(c)
	if clean.contains("<|") or clean.contains("im_start"):
		return ""
	return clean.strip_edges()

func _visible_stream_clean() -> String:
	if _ai_buf == "":
		return ""
	return _stream_clean(_visible_text(_ai_buf))

## 玩家发出消息时先建一条记录（pending=true），保证立刻能落盘、能在面板看到
func _begin_log_round() -> void:
	if _pending_idx >= 0:
		_abort_pending_round()
	var u := _user_text.strip_edges()
	if u == "":
		_pending_idx = -1
		return
	_log.append({
		"t": int(Time.get_unix_time_from_system()),
		"pet": str(PetService.pet_id),
		"u": u.substr(0, 120),
		"a": "",
		"pending": true,
	})
	while _log.size() > LOG_MAX_ROUNDS:
		_log.pop_front()
	_pending_idx = _log.size() - 1
	_last_stream_save_ms = Time.get_ticks_msec()
	_last_stream_scroll_ms = _last_stream_save_ms
	_save_log()
	if _log_open:
		_refresh_log_panel(true)

## 生成过程中把已经流出来的文字写进当前这条记录，面板开着时同步刷新最后一行
func _update_pending_stream(clean: String) -> void:
	if _pending_idx < 0 or _pending_idx >= _log.size():
		return
	var item: Dictionary = _log[_pending_idx]
	if not bool(item.get("pending", false)):
		return
	item["a"] = clean
	if _log_open:
		_update_pending_log_label()
		var now := Time.get_ticks_msec()
		if now - _last_stream_scroll_ms >= 400:
			_last_stream_scroll_ms = now
			_scroll_log_to_bottom()

## 把内存里正在生成的半句同步进当前记录（打开记录面板 / 取消 / 退出场景时用）
func _sync_pending_from_stream() -> void:
	if _pending_idx < 0 or _pending_idx >= _log.size():
		return
	var item: Dictionary = _log[_pending_idx]
	if not bool(item.get("pending", false)):
		return
	var clean := _visible_stream_clean()
	if clean != "":
		item["a"] = clean

## 只改聊天记录面板里最后一条的宠物回复文字，不重建列表
func _update_pending_log_label() -> void:
	if _log_list == null or _pending_idx < 0 or _pending_idx >= _log.size():
		return
	var item: Dictionary = _log[_pending_idx]
	var children := _log_list.get_children()
	for i in range(children.size() - 1, -1, -1):
		var box = children[i]
		if box is VBoxContainer and box.get_child_count() >= 2:
			var lb = box.get_child(1)
			if lb is Label:
				var info: Dictionary = PetData.PETS.get(str(item.get("pet", "dog")), {})
				var pet_name := str(info.get("name", "宠物"))
				var reply := str(item.get("a", "")).strip_edges()
				if reply == "":
					reply = "…"
				lb.text = pet_name + "：" + reply
				break

## 结束当前这条 pending 记录：有完整回复就覆盖，否则保留已生成的半句
func _finalize_pending_round(reply: String) -> void:
	if _pending_idx < 0 or _pending_idx >= _log.size():
		_pending_idx = -1
		return
	var item: Dictionary = _log[_pending_idx]
	var a := reply.strip_edges()
	if a != "":
		item["a"] = a
	item.erase("pending")
	_pending_idx = -1
	_save_log()
	if _log_open:
		_refresh_log_panel(true)

## 中断当前生成（切宠物、切场景、退省电、后台、发新消息）时先把这一轮保存下来
func _abort_pending_round() -> void:
	if _pending_idx < 0:
		return
	_sync_pending_from_stream()
	_finalize_pending_round("")

## 把本题玩家原话和宠物回复写进内存与 user://chat_history.json
func _record_round(reply: String) -> void:
	var a := reply.strip_edges()
	if _pending_idx >= 0 and _pending_idx < _log.size():
		_finalize_pending_round(a)
		return
	var u := _user_text.strip_edges()
	if u == "" or a == "":
		return
	_log.append({
		"t": int(Time.get_unix_time_from_system()),
		"pet": str(PetService.pet_id),
		"u": u.substr(0, 120),
		"a": a,
	})
	while _log.size() > LOG_MAX_ROUNDS:
		_log.pop_front()
	_save_log()
	if _log_open:
		_refresh_log_panel(true)

func _load_log() -> void:
	_log.clear()
	if not FileAccess.file_exists(LOG_PATH):
		return
	var f := FileAccess.open(LOG_PATH, FileAccess.READ)
	if f == null:
		return
	var txt := f.get_as_text()
	f.close()
	var j := JSON.new()
	if j.parse(txt) != OK or typeof(j.data) != TYPE_DICTIONARY:
		return
	var parsed: Dictionary = j.data
	var arr = parsed.get("rounds", [])
	if typeof(arr) != TYPE_ARRAY:
		return
	for it in arr:
		if typeof(it) != TYPE_DICTIONARY:
			continue
		var u := str(it.get("u", "")).strip_edges()
		var a := str(it.get("a", "")).strip_edges()
		# 玩家原话不为空就保留：中途没回复完的记录也还在，不会整条丢
		if u == "":
			continue
		_log.append({
			"t": int(it.get("t", 0)),
			"pet": str(it.get("pet", "dog")),
			"u": u.substr(0, 120),
			"a": a,
		})
	while _log.size() > LOG_MAX_ROUNDS:
		_log.pop_front()

func _save_log() -> void:
	var f := FileAccess.open(LOG_PATH, FileAccess.WRITE)
	if f == null:
		return
	# assistant 字段镜像全局 Assistant 里保存的 AI 最新一条回答，方便直接查看聊天记录文件
	f.store_string(JSON.stringify({
		"version": 1,
		"assistant": AssistantService.get_latest(),
		"rounds": _log,
	}))
	f.close()

func _on_log_pressed() -> void:
	if _log_open:
		_close_log_panel()
		return
	# 打开面板时收起键盘，避免挡着列表
	_close_persona_panel()
	_close_memory_panel()
	if _edit != null:
		_edit.release_focus()
	LlmService.typing = false
	DisplayServer.virtual_keyboard_hide()
	# 打开面板时把正在生成的半句也同步进来，不等到回答结束才出现
	_sync_pending_from_stream()
	if _pending_idx >= 0:
		_save_log()
	# 系统 TTS 引擎可能延迟就绪：每次打开面板重新探测一次语音列表
	_tts_retry_sec = 0.0
	_refresh_tts_voices()
	_log_open = true
	_sync_log_font_controls()
	_sync_tts_controls()
	_refresh_log_panel(true)
	if _log_panel != null:
		_log_panel.visible = true

func _close_log_panel() -> void:
	_log_open = false
	_log_clear_armed = 0.0
	if _log_clear_btn != null:
		_log_clear_btn.text = "清空"
	if _log_panel != null:
		_log_panel.visible = false

func _on_log_close_pressed() -> void:
	_close_log_panel()

## 重建聊天记录列表；to_bottom=true 时滚到最新一条
func _refresh_log_panel(to_bottom: bool = false) -> void:
	if _log_list == null or _log_panel == null:
		return
	for c in _log_list.get_children():
		c.queue_free()
	_log_clear_armed = 0.0
	if _log_clear_btn != null:
		_log_clear_btn.text = "清空"
	if _log.is_empty():
		var empty := Label.new()
		empty.text = "还没有聊天记录，去和宠物说句话吧。"
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.add_theme_font_override("font", font)
		empty.add_theme_font_size_override("font_size", _log_fs)
		empty.add_theme_color_override("font_color", Color(0.60, 0.68, 0.78))
		_log_list.add_child(empty)
	else:
		for item in _log:
			_log_list.add_child(_make_log_round(item))
	if to_bottom:
		_scroll_log_to_bottom()

func _scroll_log_to_bottom() -> void:
	if _log_scroll == null or not is_inside_tree():
		return
	await get_tree().process_frame
	if _log_scroll != null and is_instance_valid(_log_scroll):
		var bar := _log_scroll.get_v_scroll_bar()
		if bar != null:
			_log_scroll.scroll_vertical = int(bar.max_value)

## 一轮对话：上面“你：…”，下面“{宠物名}：…”（宠物回复可点击朗读）
func _make_log_round(item: Dictionary) -> VBoxContainer:
	var pet_id := str(item.get("pet", "dog"))
	var info: Dictionary = PetData.PETS.get(pet_id, {})
	var pet_name := str(info.get("name", "宠物"))
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 2)
	box.add_child(_make_log_line("你：" + str(item.get("u", "")), Color(0.80, 0.90, 1.0), _log_fit_w()))
	var actual := str(item.get("a", "")).strip_edges()
	var shown := actual
	if shown == "":
		shown = "…" if bool(item.get("pending", false)) else "（未回复）"
	box.add_child(_make_log_line(pet_name + "：" + shown, Color(0.84, 0.88, 0.94), _log_fit_w()))
	return box

func _log_fit_w() -> float:
	if _log_wrap_w > 0.0:
		return _log_wrap_w
	return maxf(180.0, _log_scroll.custom_minimum_size.x - 44.0 if _log_scroll != null else 220.0)

## 面板宽度变化时同步每条记录的换行宽度
func _apply_log_wrap() -> void:
	if _log_list == null or _log_wrap_w <= 0.0:
		return
	for box in _log_list.get_children():
		if box is VBoxContainer:
			for lb in box.get_children():
				if lb is Label:
					lb.custom_minimum_size.x = _log_wrap_w

func _make_log_line(text: String, col: Color, wrap_w: float) -> Label:
	var lb := Label.new()
	lb.text = text
	lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lb.custom_minimum_size = Vector2(wrap_w, 0.0)
	lb.add_theme_font_override("font", font)
	lb.add_theme_font_size_override("font_size", _log_fs)
	lb.add_theme_color_override("font_color", col)
	return lb

func _log_font_size() -> int:
	return _log_fs

func _load_log_prefs() -> void:
	_log_fs = LOG_FS_DEFAULT
	_tts_want_enabled = false
	_tts_voice_id = ""
	if not FileAccess.file_exists(LOG_FS_PATH):
		return
	var f := FileAccess.open(LOG_FS_PATH, FileAccess.READ)
	if f == null:
		return
	var txt := f.get_as_text()
	f.close()
	var j := JSON.new()
	if j.parse(txt) != OK or typeof(j.data) != TYPE_DICTIONARY:
		return
	var d: Dictionary = j.data
	var raw_fs = d.get("log_font_size", LOG_FS_DEFAULT)
	if typeof(raw_fs) == TYPE_INT or typeof(raw_fs) == TYPE_FLOAT:
		_log_fs = clampi(int(raw_fs), LOG_FS_MIN, LOG_FS_MAX)
	elif typeof(raw_fs) == TYPE_STRING:
		var k := str(raw_fs)
		if LOG_FS_LEGACY.has(k):
			_log_fs = int(LOG_FS_LEGACY[k])
		elif k.is_valid_int():
			_log_fs = clampi(int(k), LOG_FS_MIN, LOG_FS_MAX)
	_tts_want_enabled = bool(d.get("tts_enabled", false))
	_tts_voice_id = str(d.get("tts_voice", ""))

func _save_log_prefs() -> void:
	var f := FileAccess.open(LOG_FS_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({
		"version": 2,
		"log_font_size": _log_fs,
		"tts_enabled": _tts_want_enabled,
		"tts_voice": _tts_voice_id,
	}))
	f.close()

func _update_log_font_controls() -> void:
	if _log_fs_val != null:
		_log_fs_val.text = str(_log_fs)
	if _log_fs_dec_btn != null:
		_log_fs_dec_btn.disabled = _log_fs <= LOG_FS_MIN
	if _log_fs_inc_btn != null:
		_log_fs_inc_btn.disabled = _log_fs >= LOG_FS_MAX

## 把当前字号同步到按钮状态和聊天记录里的每条文字（不重建列表）
func _sync_log_font_controls() -> void:
	_update_log_font_controls()
	if _log_list == null:
		return
	for box in _log_list.get_children():
		if box is VBoxContainer:
			for lb in box.get_children():
				if lb is Label:
					lb.add_theme_font_size_override("font_size", _log_fs)
		elif box is Label:
			box.add_theme_font_size_override("font_size", _log_fs)

func _log_scroll_at_bottom() -> bool:
	if _log_scroll == null:
		return true
	var bar := _log_scroll.get_v_scroll_bar()
	if bar == null:
		return true
	return bar.value >= maxf(0.0, bar.max_value - bar.page - 4.0)

func _on_log_font_step(delta: int) -> void:
	var fs := clampi(_log_fs + delta, LOG_FS_MIN, LOG_FS_MAX)
	if fs == _log_fs:
		return
	var at_bottom := _log_scroll_at_bottom()
	_log_fs = fs
	_save_log_prefs()
	_sync_log_font_controls()
	if at_bottom and _log_open:
		_scroll_log_to_bottom()

# ---------- 聊天记录朗读：系统 TTS（默认关闭，没有可用语音时禁止开启） ----------

func _refresh_tts_voices() -> void:
	_tts_feature_ok = false
	_tts_voices.clear()
	_tts_available = false
	if DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		_tts_feature_ok = true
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
		_tts_enabled = _tts_want_enabled
	else:
		_tts_voice_id = ""
		_tts_enabled = false
	_sync_tts_controls()

func _default_tts_voice_id() -> String:
	for v in _tts_voices:
		var lang := str(v.get("language", "")).to_lower()
		if lang.begins_with("zh"):
			return str(v.get("id", ""))
	if _tts_voices.size() > 0:
		return str(_tts_voices[0].get("id", ""))
	return ""

func _sync_tts_controls() -> void:
	if _tts_btn == null:
		return
	if not _tts_available:
		_tts_btn.disabled = true
		_tts_btn.text = "朗读：无语音"
		_tts_btn.tooltip_text = "尚未检测到系统 TTS 语音；打开本面板后会持续重试检测"
		_tts_btn.add_theme_stylebox_override("normal", _sb(Color(0.07, 0.09, 0.12, 0.55), Color(0.20, 0.24, 0.30, 0.55), 6.0, 6.0))
		_tts_btn.add_theme_color_override("font_color", Color(0.45, 0.50, 0.58))
		if _tts_voice_opt != null:
			_tts_voice_opt.clear()
			_tts_voice_opt.add_item("无可用语音")
			_tts_voice_opt.set_item_disabled(0, true)
			_tts_voice_opt.select(0)
			_tts_voice_opt.disabled = true
			_tts_voice_opt.tooltip_text = "未检测到系统 TTS 语音"
		if _tts_replay_btn != null:
			_tts_replay_btn.disabled = true
		if _tts_stop_btn != null:
			_tts_stop_btn.disabled = true
		return
	_tts_btn.disabled = false
	_tts_btn.text = "朗读：开" if _tts_enabled else "朗读：关"
	_tts_btn.tooltip_text = "朗读已开启：宠物回复会自动朗读；可点“重读”再听最近一条" if _tts_enabled else "朗读已关闭：点击开启后自动朗读宠物的回复"
	if _tts_enabled:
		_tts_btn.add_theme_stylebox_override("normal", _sb(Color(0.16, 0.30, 0.44, 0.96), Color(0.62, 0.86, 1.0, 0.95), 6.0, 6.0))
		_tts_btn.add_theme_color_override("font_color", Color(1.0, 0.98, 0.92))
	else:
		_tts_btn.add_theme_stylebox_override("normal", _sb(Color(0.08, 0.12, 0.17, 0.84), Color(0.28, 0.38, 0.50, 0.90), 6.0, 6.0))
		_tts_btn.add_theme_color_override("font_color", Color(0.90, 0.96, 1.0))
	if _tts_voice_opt != null:
		_tts_voice_opt.clear()
		var sel := 0
		for i in _tts_voices.size():
			var v: Dictionary = _tts_voices[i]
			var vid := str(v.get("id", ""))
			var nm := str(v.get("name", vid))
			var lang := str(v.get("language", ""))
			var label := nm if lang == "" else "%s (%s)" % [nm, lang]
			_tts_voice_opt.add_item(label)
			_tts_voice_opt.set_item_metadata(i, vid)
			if vid == _tts_voice_id:
				sel = i
		_tts_voice_opt.select(sel)
		_tts_voice_opt.disabled = false
		_tts_voice_opt.tooltip_text = "选择朗读音色"
	if _tts_replay_btn != null:
		_tts_replay_btn.disabled = not _tts_enabled
		_tts_replay_btn.tooltip_text = "重读最近一条宠物回复" if _tts_enabled else "打开朗读后可重读最近一条宠物回复"
	if _tts_stop_btn != null:
		_tts_stop_btn.disabled = false

func _on_tts_toggle_pressed() -> void:
	if not _tts_available:
		return
	_tts_want_enabled = not _tts_want_enabled
	_tts_enabled = _tts_want_enabled
	_save_log_prefs()
	_sync_tts_controls()
	if not _tts_enabled:
		_tts_stop()

func _on_tts_voice_selected(index: int) -> void:
	if not _tts_available or _tts_voice_opt == null:
		return
	var vid := str(_tts_voice_opt.get_item_metadata(index))
	if vid == "" or vid == _tts_voice_id:
		return
	_tts_voice_id = vid
	_save_log_prefs()
	_tts_stop()

## 朗读一段 AI 回复（force=true 用于玩家点“重读”）
func _tts_speak(text: String, force: bool = false) -> void:
	if not _tts_available or not _tts_feature_ok:
		return
	if not _tts_enabled and not force:
		return
	var t := text.strip_edges()
	if t == "":
		return
	if _tts_voice_id == "":
		_tts_voice_id = _default_tts_voice_id()
	if _tts_voice_id == "":
		return
	_tts_stop()
	_tts_chunks = _tts_split_chunks(t)
	if _tts_chunks.is_empty():
		return
	_tts_playing = true
	_tts_silent_sec = 0.0
	_speak_next_tts_chunk()
	if "--debug-llm" in OS.get_cmdline_user_args():
		print("[chat] TTS 开始朗读（%s），共 %d 字，分 %d 段：%s" % [_tts_voice_id, t.length(), _tts_chunks.size() + 1, t.substr(0, 40)])

## 按句子边界把长文本切成不超过 TTS_CHUNK_CHARS 的分段
func _tts_split_chunks(t: String) -> PackedStringArray:
	var out := PackedStringArray()
	var s := t.strip_edges()
	while s.length() > TTS_CHUNK_CHARS:
		var cut := -1
		var min_cut := int(TTS_CHUNK_CHARS * 0.6)
		for i in range(mini(TTS_CHUNK_CHARS, s.length()), min_cut, -1):
			var ch := s.substr(i - 1, 1)
			if ch in ["。", "！", "？", "；", ".", "!", "?", ";", "\n", "…"]:
				cut = i
				break
		if cut <= 0:
			cut = TTS_CHUNK_CHARS
		out.append(s.substr(0, cut).strip_edges())
		s = s.substr(cut).strip_edges()
	if s != "":
		out.append(s)
	return out

func _speak_next_tts_chunk() -> void:
	if not _tts_playing or _tts_chunks.is_empty():
		_tts_playing = false
		_tts_chunks.clear()
		return
	if not _tts_available or not _tts_feature_ok:
		_tts_playing = false
		_tts_chunks.clear()
		return
	var chunk := str(_tts_chunks[0])
	_tts_chunks.remove_at(0)
	_tts_silent_sec = 0.0
	_tts_utt_id += 1
	# volume=90，pitch=1.0，rate=1.0，interrupt=true：每段读完后才读下一段
	DisplayServer.tts_speak(chunk, _tts_voice_id, 90, 1.0, 1.0, _tts_utt_id, true)
	if "--debug-llm" in OS.get_cmdline_user_args() and not _tts_chunks.is_empty():
		print("[chat] TTS 分段朗读：本段 %d 字，剩余 %d 段" % [chunk.length(), _tts_chunks.size()])

## 每帧检查：当前分段读完且还有下一段时继续读
func _tick_tts_queue(dt: float) -> void:
	if not _tts_playing:
		return
	if not _tts_available or not _tts_feature_ok:
		_tts_playing = false
		_tts_chunks.clear()
		return
	if DisplayServer.tts_is_speaking():
		_tts_silent_sec = 0.0
		return
	# 留一点启动缓冲，避免引擎刚调用还没开口时被误判成读完
	_tts_silent_sec += dt
	if _tts_silent_sec < 0.8:
		return
	_tts_silent_sec = 0.0
	if _tts_chunks.is_empty():
		_tts_playing = false
		return
	_speak_next_tts_chunk()

func _tts_stop() -> void:
	_tts_chunks.clear()
	_tts_playing = false
	_tts_silent_sec = 0.0
	_tts_utt_id += 1
	if _tts_feature_ok:
		DisplayServer.tts_stop()

func _latest_log_reply() -> String:
	for i in range(_log.size() - 1, -1, -1):
		var a := str(_log[i].get("a", "")).strip_edges()
		if a != "":
			return a
	return ""

func _on_tts_replay_pressed() -> void:
	if not _tts_available or not _tts_enabled:
		return
	var reply := _latest_log_reply()
	if reply != "":
		_tts_speak(reply, true)

func _on_log_clear_pressed() -> void:
	if _log_clear_armed <= 0.0:
		# 第一次点先变成确认态，3 秒内再点一次才真的清空
		_log_clear_armed = 3.0
		if _log_clear_btn != null:
			_log_clear_btn.text = "再点一次清空"
		return
	_log_clear_armed = 0.0
	_tts_stop()
	AssistantService.clear()
	_log.clear()
	_save_log()
	_refresh_log_panel()
	_set_status("聊天记录已清空", 2.0)

# ---------- 宠物叫声：AI 决定是否叫 + 真实录音回放 ----------

## 去掉模型输出里的思考块，只保留玩家能看到/用于判定的正文
func _visible_text(text: String) -> String:
	var close_tag := "<" + "/think>"
	var pos := text.rfind(close_tag)
	if pos >= 0:
		return text.substr(pos + close_tag.length())
	if text.contains("<" + "think"):
		return ""
	return text

## 模型回复开头是否带了该宠物的叫声词（如 汪！/喵～/哼唧！/呦呦～）
func _starts_with_cry(text: String, info: Dictionary) -> bool:
	var starts = info.get("cry_starts", [])
	if typeof(starts) != TYPE_ARRAY:
		return false
	var s := _trim_lead_deco(text).to_lower()
	if s == "":
		return false
	for w in starts:
		var ws := str(w).to_lower()
		if ws != "" and s.begins_with(ws):
			return true
	return false

func _trim_lead_deco(text: String) -> String:
	var s := text.strip_edges()
	while s.length() > 0:
		var c := s.unicode_at(0)
		var ch := s.substr(0, 1)
		if c <= 32 or c == 0x3000 or ch in ["“", "”", "\"", "'", "‘", "’", "「", "」", "『", "』", "【", "】", "(", ")", "（", "）", "[", "]", "，", "。", "！", "？", ",", ".", "!", "?", ":", "：", ";", "；", "~", "～", "-", "—", "…"]:
			s = s.substr(1)
		else:
			break
	return s

func _check_ai_cry(visible_text: String) -> void:
	if _cry_emitted or not _enabled:
		return
	var info: Dictionary = PetData.PETS.get(str(PetService.pet_id), {})
	if _starts_with_cry(visible_text, info):
		_cry_emitted = true
		if "--debug-pet" in OS.get_cmdline_user_args():
			print("[chat] AI 决定让%s叫一声" % str(info.get("name", "宠物")))
		_emit_cry()

func _emit_cry() -> void:
	var pet := _pet()
	if pet != null and pet.has_method("play_cry"):
		pet.play_cry()
