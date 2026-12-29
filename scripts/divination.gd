extends Control
## 问卦 · 六爻卜算（全屏叠加场景，由 control_bar.gd 挂到所有场景）
## 点击右上角「卜算」按钮开启；输入所问之事，掷六爻，卦成后写入本机「验卦簿」
## 算法按原卜算模型移植：四象 1:3:3:1 采样、京房八宫、纳甲、六亲、六神、世应、本卦/变卦
## 视觉：玄夜、星穹、旋转卦盘、香火金尘、朱砂动爻、验卦簿；传统民俗文化，仅供参玩

const BOOK_PATH := "user://divination_book.json"
const READINGS_PATH := "user://divination_readings.json"
const BOOK_MAX := 60
const PAGE_ROWS := 3

signal download_requested()

const SERIF_NAMES := ["Noto Serif CJK SC", "Noto Serif SC", "Source Han Serif SC", "Songti SC", "STSong", "SimSun", "serif", "Microsoft YaHei", "Noto Sans CJK SC", "sans-serif"]
const SANS_NAMES := ["Noto Sans CJK SC", "PingFang SC", "Microsoft YaHei", "SimHei", "Arial", "sans-serif"]

const INK := Color(0.024, 0.030, 0.052, 1.0)
const GOLD := Color(0.86, 0.73, 0.48, 1.0)
const GOLD_SOFT := Color(0.68, 0.58, 0.39, 1.0)
const IVORY := Color(0.93, 0.89, 0.80, 1.0)
const MUTED := Color(0.62, 0.59, 0.52, 1.0)
const CINNABAR := Color(0.88, 0.39, 0.28, 1.0)
const DIM_LINE := Color(0.80, 0.68, 0.44, 0.28)

# ---------- 卜算模型数据（与原网页一致） ----------

# 八卦：自下而上三爻，1=阳 0=阴
const TRIGRAM := {
	"111": {"n": "乾", "el": "金", "in": ["甲子", "甲寅", "甲辰"], "out": ["壬午", "壬申", "壬戌"]},
	"110": {"n": "兑", "el": "金", "in": ["丁巳", "丁卯", "丁丑"], "out": ["丁亥", "丁酉", "丁未"]},
	"101": {"n": "离", "el": "火", "in": ["己卯", "己丑", "己亥"], "out": ["己酉", "己未", "己巳"]},
	"100": {"n": "震", "el": "木", "in": ["庚子", "庚寅", "庚辰"], "out": ["庚午", "庚申", "庚戌"]},
	"011": {"n": "巽", "el": "木", "in": ["辛丑", "辛亥", "辛酉"], "out": ["辛未", "辛巳", "辛卯"]},
	"010": {"n": "坎", "el": "水", "in": ["戊寅", "戊辰", "戊午"], "out": ["戊申", "戊戌", "戊子"]},
	"001": {"n": "艮", "el": "土", "in": ["丙辰", "丙午", "丙申"], "out": ["丙戌", "丙子", "丙寅"]},
	"000": {"n": "坤", "el": "土", "in": ["乙未", "乙巳", "乙卯"], "out": ["癸丑", "癸亥", "癸酉"]},
}
const TRI_KEYS_ORDER := ["111", "110", "101", "100", "011", "010", "001", "000"]

# 六十四卦：上卦 → 下卦 → 卦名
const GUA := {
	"乾": {"乾": "乾为天", "兑": "天泽履", "离": "天火同人", "震": "天雷无妄", "巽": "天风姤", "坎": "天水讼", "艮": "天山遁", "坤": "天地否"},
	"兑": {"乾": "泽天夬", "兑": "兑为泽", "离": "泽火革", "震": "泽雷随", "巽": "泽风大过", "坎": "泽水困", "艮": "泽山咸", "坤": "泽地萃"},
	"离": {"乾": "火天大有", "兑": "火泽睽", "离": "离为火", "震": "火雷噬嗑", "巽": "火风鼎", "坎": "火水未济", "艮": "火山旅", "坤": "火地晋"},
	"震": {"乾": "雷天大壮", "兑": "雷泽归妹", "离": "雷火丰", "震": "震为雷", "巽": "雷风恒", "坎": "雷水解", "艮": "雷山小过", "坤": "雷地豫"},
	"巽": {"乾": "风天小畜", "兑": "风泽中孚", "离": "风火家人", "震": "风雷益", "巽": "巽为风", "坎": "风水涣", "艮": "风山渐", "坤": "风地观"},
	"坎": {"乾": "水天需", "兑": "水泽节", "离": "水火既济", "震": "水雷屯", "巽": "水风井", "坎": "坎为水", "艮": "水山蹇", "坤": "水地比"},
	"艮": {"乾": "山天大畜", "兑": "山泽损", "离": "山火贲", "震": "山雷颐", "巽": "山风蛊", "坎": "山水蒙", "艮": "艮为山", "坤": "山地剥"},
	"坤": {"乾": "地天泰", "兑": "地泽临", "离": "地火明夷", "震": "地雷复", "巽": "地风升", "坎": "地水师", "艮": "地山谦", "坤": "坤为地"},
}

# 京房八宫卦序：本宫、一世…五世、游魂、归魂
const GONG := {
	"乾": ["乾为天", "天风姤", "天山遁", "天地否", "风地观", "山地剥", "火地晋", "火天大有"],
	"坎": ["坎为水", "水泽节", "水雷屯", "水火既济", "泽火革", "雷火丰", "地火明夷", "地水师"],
	"艮": ["艮为山", "山火贲", "山天大畜", "山泽损", "火泽睽", "天泽履", "风泽中孚", "风山渐"],
	"震": ["震为雷", "雷地豫", "雷水解", "雷风恒", "地风升", "水风井", "泽风大过", "泽雷随"],
	"巽": ["巽为风", "风天小畜", "风火家人", "风雷益", "天雷无妄", "火雷噬嗑", "山雷颐", "山风蛊"],
	"离": ["离为火", "火山旅", "火风鼎", "火水未济", "山水蒙", "风水涣", "天水讼", "天火同人"],
	"坤": ["坤为地", "地雷复", "地泽临", "地天泰", "雷天大壮", "泽天夬", "水天需", "水地比"],
	"兑": ["兑为泽", "泽水困", "泽地萃", "泽山咸", "水山蹇", "地山谦", "雷山小过", "雷泽归妹"],
}
const GONG_EL := {"乾": "金", "坎": "水", "艮": "土", "震": "木", "巽": "木", "离": "火", "坤": "土", "兑": "金"}
const SHI_BY_IDX := [6, 1, 2, 3, 4, 5, 4, 3]

const ZHI_EL := {"子": "水", "丑": "土", "寅": "木", "卯": "木", "辰": "土", "巳": "火", "午": "火", "未": "土", "申": "金", "酉": "金", "戌": "土", "亥": "水"}
const GAN := ["甲", "乙", "丙", "丁", "戊", "己", "庚", "辛", "壬", "癸"]
const ZHI := ["子", "丑", "寅", "卯", "辰", "巳", "午", "未", "申", "酉", "戌", "亥"]
const LIUSHEN := ["青龙", "朱雀", "勾陈", "螣蛇", "白虎", "玄武"]
const SHENG := {"木": "火", "火": "土", "土": "金", "金": "水", "水": "木"}
const KE := {"木": "土", "土": "水", "水": "火", "火": "金", "金": "木"}

const POS_NAME := ["初", "二", "三", "四", "五", "上"]
const POS_MEAN := ["根基、事之初", "家宅、内务", "门户、交接处", "外事、出行", "主位、上面的人", "末端、收束"]

const QIN_HINT := {
	"妻财": "财爻动，钱与器物上有变化，进出都要留一句余地",
	"官鬼": "官鬼动，涉压力、是非、身体或上头的人，别硬顶",
	"父母": "父母动，文书、房产、长辈之事被撩起，多半迟滞",
	"子孙": "子孙动，主解厄与转圜，是松一口气的地方",
	"兄弟": "兄弟动，同辈、竞争、分钱、口舌，容易有人来分一杯",
}

const MEAN := {
	"乾为天": "刚健自强，循序而进，亢极则悔", "坤为地": "柔顺承载，厚德载物，先迷后得",
	"水雷屯": "初生艰难，宜守正待时", "山水蒙": "蒙昧待启，宜求师问学",
	"水天需": "需待时机，躁进则陷", "天水讼": "争讼不利，中途而止为吉",
	"地水师": "师出须有名，任人须老成", "水地比": "亲比相辅，择善而从",
	"风天小畜": "小有积蓄，力尚不足，密云不雨", "天泽履": "履虎尾而慎行，以柔应刚则安",
	"地天泰": "上下相交，通泰和顺，盛时防转衰", "天地否": "上下不交，闭塞不通，宜守不宜进",
	"天火同人": "同心协力，于野则亨，私党则隘", "火天大有": "大有所获，宜守谦德",
	"地山谦": "谦德受益，卑以自牧", "雷地豫": "顺动和乐，宜备不宜耽",
	"泽雷随": "随时而动，择善而随", "山风蛊": "积弊待治，整饬旧事",
	"地泽临": "居高临下，阳气渐长", "风地观": "观察审势，以德示人",
	"火雷噬嗑": "除梗断狱，明断是非", "山火贲": "文饰之美，重质不重华",
	"山地剥": "剥落衰退，宜静守不动", "地雷复": "一阳来复，转机初现",
	"天雷无妄": "不妄为则吉，妄动招灾", "山天大畜": "大畜其德，蓄势待发",
	"山雷颐": "养正养身，慎言慎食", "泽风大过": "过甚失衡，宜权变救偏",
	"坎为水": "重险叠陷，唯诚可出", "离为火": "附丽文明，柔顺中正",
	"泽山咸": "感应相通，虚受则亨", "雷风恒": "恒久守常，不宜数变",
	"天山遁": "退避隐遁，全身远害", "雷天大壮": "壮盛宜正，不可恃力",
	"火地晋": "光明渐进，如日方升", "地火明夷": "明入地中，韬光养晦",
	"风火家人": "家道正，内治为先", "火泽睽": "乖离相背，异中求同，小事吉",
	"水山蹇": "险阻在前，宜止而求援", "雷水解": "险难消散，宜速解不留",
	"山泽损": "损下益上，损而有孚", "风雷益": "损上益下，利有攸往",
	"泽天夬": "决断去邪，不利即戎", "天风姤": "不期而遇，防阴渐长",
	"泽地萃": "聚集会合，利见大人", "地风升": "积渐上升，柔顺而进",
	"泽水困": "困顿受制，守正待通", "水风井": "井养不穷，修己惠人",
	"泽火革": "变革除旧，顺天应人", "火风鼎": "鼎新致养，稳重图变",
	"震为雷": "震动警惧，处变不惊", "艮为山": "止其所止，静定守分",
	"风山渐": "渐进有序，如鸿渐陆", "雷泽归妹": "婚嫁失序，躁进易悔",
	"雷火丰": "丰盛至极，日中则昃", "火山旅": "旅居在外，柔顺守分",
	"巽为风": "谦逊入微，随风而行", "兑为泽": "和悦待人，朋友讲习",
	"风水涣": "涣散待聚，疏通则通", "水泽节": "节制有度，苦节则凶",
	"风泽中孚": "诚信感物，中虚有实", "雷山小过": "宜小事不宜大事",
	"水火既济": "已成之局，守成防变", "火水未济": "未成待续，慎终如始",
}

# ---------- 状态 ----------

var W := 720.0
var H := 1280.0
var _content_x := 36.0
var _content_w := 648.0
var _detail_rect := Rect2(36, 342, 648, 594)
var _ledger_rect := Rect2(36, 950, 648, 286)

var serif_font: SystemFont
var sans_font: SystemFont
var line_edit: LineEdit
var btn_cast: Button
var btn_close: Button
var _glow_tex: GradientTexture2D

var _entries: Array = []
var _book_path := BOOK_PATH
var _readings: Dictionary = {}
var _readings_path := READINGS_PATH
var _page := 0
var _selected := -1

# 解卦（把问题 + 卦签交给本地小模型，结果单独存于 divination_readings.json；删除卦录时同步移除其解读）
var _reading_open := false
var _reading_entry: Dictionary = {}
var _reading_key := ""
var _reading_text := ""
var _interp_raw := ""
var _interp_state := "idle"   # idle / loading / done / error
var _interp_error := ""
var _reading_scroll := 0.0
var _reading_vel := 0.0
var _reading_dragging := false
var _reading_drag_last := 0.0
var _reading_follow := true
var _reading_max_scroll := 0.0
var _loading_t := 0.0
var _download_prompt_open := false
var _delete_prompt_open := false

var _casting := false
var _cast_t := 0.0
var _cast_total := 2.72
var _pending_entry: Dictionary = {}
var _revealed := 0
var _ring_pulse_t := 9.0

var _anim_t := 0.0
var _open_t := 1.0
var _ring_angle := 0.0
var _warn_t := 0.0
var _warn_text := ""
var _stars: Array = []
var _motes: Array = []
var _bursts: Array = []
var _rng := RandomNumberGenerator.new()

var _nosave := false
var _debug_open := false
var _debug_cast := false
var _debug_question := ""
var _debug_shot := ""
var _debug_wait := 0.6
var _debug_cast_hold := -1.0
var _debug_demo := false
var _debug_click_btn := false
var _debug_taps: Array = []
var _debug_reading_demo := false
var _debug_reading_loading := false
var _debug_dl_prompt := false
var _debug_jie_press := false
var _debug_jie_scroll := -1.0
var _debug_prompt_test := false
var _debug_del_prompt := false
var _debug_del_confirm := false

func _ready() -> void:
	W = size.x if size.x > 1.0 else 720.0
	H = size.y if size.y > 1.0 else 1280.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	set_process(false)
	_build_fonts()
	_build_assets()
	_build_children()
	_build_ambient()
	_parse_debug_args()
	_load_book()
	_load_readings()
	if _debug_demo and _nosave:
		_seed_demo_entries()
	_layout()
	LlmService.task_chunk.connect(_on_llm_chunk)
	LlmService.task_finished.connect(_on_llm_finished)
	LlmService.task_failed.connect(_on_llm_failed)
	LlmService.component_changed.connect(_on_component_changed)
	call_deferred("_debug_maybe_start")

func _build_fonts() -> void:
	serif_font = SystemFont.new()
	serif_font.font_names = PackedStringArray(SERIF_NAMES)
	serif_font.font_weight = 500
	sans_font = SystemFont.new()
	sans_font.font_names = PackedStringArray(SANS_NAMES)

func _build_assets() -> void:
	var gg := Gradient.new()
	gg.offsets = PackedFloat32Array([0.0, 0.22, 0.55, 0.82, 1.0])
	gg.colors = PackedColorArray([
		Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.42), Color(1, 1, 1, 0.13),
		Color(1, 1, 1, 0.03), Color(1, 1, 1, 0.0),
	])
	_glow_tex = GradientTexture2D.new()
	_glow_tex.gradient = gg
	_glow_tex.width = 256
	_glow_tex.height = 256
	_glow_tex.fill = GradientTexture2D.FILL_RADIAL
	_glow_tex.fill_from = Vector2(0.5, 0.5)
	_glow_tex.fill_to = Vector2(1.0, 0.5)

func _make_input_sb(focused: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.045, 0.058, 0.095, 0.92)
	sb.border_color = Color(0.84, 0.70, 0.44, 0.92) if focused else Color(0.56, 0.47, 0.31, 0.62)
	sb.set_border_width_all(2 if focused else 1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	sb.shadow_color = Color(0.84, 0.66, 0.35, 0.12 if focused else 0.0)
	sb.shadow_size = 10 if focused else 0
	return sb

func _make_cast_sb(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	sb.shadow_color = Color(0.55, 0.16, 0.12, 0.35)
	sb.shadow_size = 10
	return sb

func _make_ghost_sb(hover: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.12, 0.17, 0.55) if hover else Color(0.05, 0.06, 0.10, 0.25)
	sb.border_color = Color(0.80, 0.67, 0.42, 0.72) if hover else Color(0.55, 0.46, 0.30, 0.45)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	return sb

func _build_children() -> void:
	btn_close = Button.new()
	btn_close.text = "‹  返回"
	btn_close.focus_mode = Control.FOCUS_NONE
	btn_close.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_close.add_theme_font_override("font", sans_font)
	btn_close.add_theme_font_size_override("font_size", 13)
	btn_close.add_theme_stylebox_override("normal", _make_ghost_sb(false))
	btn_close.add_theme_stylebox_override("hover", _make_ghost_sb(true))
	btn_close.add_theme_stylebox_override("pressed", _make_ghost_sb(true))
	btn_close.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn_close.add_theme_color_override("font_color", Color(0.82, 0.76, 0.62))
	btn_close.add_theme_color_override("font_hover_color", Color(0.96, 0.90, 0.76))
	btn_close.add_theme_color_override("font_pressed_color", Color(0.96, 0.90, 0.76))
	btn_close.pressed.connect(close)
	add_child(btn_close)

	line_edit = LineEdit.new()
	line_edit.max_length = 60
	line_edit.placeholder_text = "静心落笔，写下此刻最想问的一件事…"
	line_edit.add_theme_font_override("font", sans_font)
	line_edit.add_theme_font_size_override("font_size", 15)
	line_edit.add_theme_color_override("font_color", Color(0.94, 0.90, 0.80))
	line_edit.add_theme_color_override("font_selected_color", Color(1.0, 0.98, 0.92))
	line_edit.add_theme_color_override("selection_color", Color(0.50, 0.25, 0.20, 0.75))
	line_edit.add_theme_color_override("font_placeholder_color", Color(0.49, 0.47, 0.43, 0.85))
	line_edit.add_theme_stylebox_override("normal", _make_input_sb(false))
	line_edit.add_theme_stylebox_override("focus", _make_input_sb(true))
	line_edit.add_theme_stylebox_override("read_only", _make_input_sb(false))
	line_edit.text_submitted.connect(func(_t: String) -> void: _start_cast())
	add_child(line_edit)

	btn_cast = Button.new()
	btn_cast.text = "掷  卦"
	btn_cast.focus_mode = Control.FOCUS_NONE
	btn_cast.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_cast.add_theme_font_override("font", serif_font)
	btn_cast.add_theme_font_size_override("font_size", 19)
	btn_cast.add_theme_stylebox_override("normal", _make_cast_sb(Color(0.36, 0.105, 0.085, 0.96), Color(0.84, 0.68, 0.40, 0.78)))
	btn_cast.add_theme_stylebox_override("hover", _make_cast_sb(Color(0.46, 0.14, 0.11, 0.98), Color(0.94, 0.80, 0.52, 0.96)))
	btn_cast.add_theme_stylebox_override("pressed", _make_cast_sb(Color(0.28, 0.08, 0.065, 0.98), Color(0.78, 0.62, 0.36, 0.95)))
	btn_cast.add_theme_stylebox_override("disabled", _make_cast_sb(Color(0.14, 0.10, 0.09, 0.85), Color(0.42, 0.36, 0.27, 0.55)))
	btn_cast.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn_cast.add_theme_color_override("font_color", Color(0.95, 0.85, 0.64))
	btn_cast.add_theme_color_override("font_hover_color", Color(1.0, 0.94, 0.78))
	btn_cast.add_theme_color_override("font_pressed_color", Color(0.94, 0.82, 0.58))
	btn_cast.add_theme_color_override("font_disabled_color", Color(0.56, 0.51, 0.42, 0.85))
	btn_cast.pressed.connect(_on_cast_pressed)
	add_child(btn_cast)

func _build_ambient() -> void:
	var srng := RandomNumberGenerator.new()
	srng.seed = 20261229
	for i in 86:
		_stars.append({
			"x": srng.randf(),
			"y": srng.randf_range(0.0, 0.92),
			"r": srng.randf_range(0.55, 1.75),
			"ph": srng.randf_range(0.0, TAU),
			"sp": srng.randf_range(0.35, 0.95),
			"a": srng.randf_range(0.18, 0.62),
		})
	for i in 26:
		_motes.append({
			"x": srng.randf_range(0.06, 0.94),
			"y": srng.randf(),
			"sp": srng.randf_range(0.018, 0.055),
			"ph": srng.randf_range(0.0, TAU),
			"r": srng.randf_range(0.8, 2.1),
		})
	_rng.randomize()

func _layout() -> void:
	if get_viewport_rect().size.x > 1.0:
		W = size.x
		H = size.y
	if W <= 1.0:
		W = 720.0
	if H <= 1.0:
		H = 1280.0
	_content_w = minf(W - 72.0, 760.0)
	_content_x = (W - _content_w) * 0.5
	_detail_rect = Rect2(_content_x, 342.0, _content_w, maxf(280.0, H - 330.0 - 14.0 - 342.0))
	_ledger_rect = Rect2(_content_x, H - 330.0, _content_w, 286.0)
	if line_edit != null:
		var iw := _content_w - 12.0 - 136.0
		line_edit.position = Vector2(_content_x, 216.0)
		line_edit.size = Vector2(iw, 52.0)
	if btn_cast != null:
		btn_cast.position = Vector2(_content_x + _content_w - 136.0, 216.0)
		btn_cast.size = Vector2(136.0, 52.0)
	if btn_close != null:
		btn_close.position = Vector2(22.0, 14.0)
		btn_close.size = Vector2(94.0, 36.0)

# ---------- 开关与输入 ----------

## 解卦阅读层 / 下载提示层打开时，隐藏属于主界面的三个子控件（否则它们会盖在自绘面板上）
func _set_page_controls_visible(on: bool) -> void:
	if line_edit != null:
		line_edit.visible = on
	if btn_cast != null:
		btn_cast.visible = on
	if btn_close != null:
		btn_close.visible = on

func open() -> void:
	if visible:
		return
	visible = true
	set_process(true)
	_open_t = 0.0
	modulate.a = 0.0
	_reading_open = false
	_download_prompt_open = false
	_delete_prompt_open = false
	_set_page_controls_visible(true)
	if not _casting and not (_debug_demo and _nosave):
		_load_book()
		_load_readings()
	if not _casting:
		_selected = 0 if _entries.size() > 0 else -1
		_page = 0
		line_edit.editable = true
		btn_cast.disabled = false
	else:
		_cancel_cast()
	if get_viewport() != null:
		get_viewport().gui_release_focus()
	_layout()
	queue_redraw()

func close() -> void:
	if _casting:
		_cancel_cast()
	if _reading_open or _interp_state == "loading":
		_close_reading()
	_reading_open = false
	_download_prompt_open = false
	_delete_prompt_open = false
	_set_page_controls_visible(true)
	visible = false
	set_process(false)
	if line_edit != null:
		line_edit.release_focus()
	if get_viewport() != null:
		get_viewport().gui_release_focus()

func set_suppressed(on: bool) -> void:
	if on:
		close()

func is_open() -> bool:
	return visible

func _cancel_cast() -> void:
	_casting = false
	_pending_entry = {}
	_revealed = 0
	_cast_t = 0.0
	_bursts.clear()
	if line_edit != null:
		line_edit.editable = true
	if btn_cast != null:
		btn_cast.disabled = false
	if _selected < 0 and _entries.size() > 0:
		_selected = 0

func _on_cast_pressed() -> void:
	_start_cast()

func _start_cast() -> void:
	if _casting or not visible:
		return
	var q := line_edit.text.strip_edges()
	if q == "":
		_warn_text = "先写下所问之事，再掷卦。"
		_warn_t = 2.2
		line_edit.grab_focus()
		queue_redraw()
		return
	line_edit.text = q
	line_edit.release_focus()
	if get_viewport() != null:
		get_viewport().gui_release_focus()
	line_edit.editable = false
	btn_cast.disabled = true
	_casting = true
	_cast_t = 0.0
	_revealed = 0
	_selected = -1
	_ring_pulse_t = 0.0
	_bursts.clear()
	_warn_t = 0.0
	_pending_entry = _build_entry(q, Time.get_datetime_dict_from_system(), _rng)
	queue_redraw()

func _process(dt: float) -> void:
	if not visible:
		return
	if size.x > 1.0 and (absf(size.x - W) > 0.5 or absf(size.y - H) > 0.5):
		_layout()
	_anim_t += dt
	_open_t = minf(1.0, _open_t + dt / 0.32)
	var e := _open_t
	modulate.a = e * e * (3.0 - 2.0 * e)
	_warn_t = maxf(0.0, _warn_t - dt)
	_ring_pulse_t += dt
	_loading_t += dt
	_ring_angle += dt * (0.10 + (0.72 if _casting else 0.0))
	if _reading_open:
		if not _reading_dragging:
			if absf(_reading_vel) > 1.0:
				_reading_scroll += _reading_vel * dt
				_reading_vel = lerpf(_reading_vel, 0.0, clampf(dt * 7.0, 0.0, 1.0))
				if _reading_scroll <= 0.0 or _reading_scroll >= _reading_max_scroll:
					_reading_vel = 0.0
			_reading_scroll = clampf(_reading_scroll, 0.0, _reading_max_scroll)
			if _interp_state == "loading" and _reading_follow:
				_reading_scroll = _reading_max_scroll
	# 金尘上升
	for m in _motes:
		m["y"] = float(m["y"]) - float(m["sp"]) * dt * 0.12
		if float(m["y"]) < -0.03:
			m["y"] = 1.03
			m["x"] = _rng.randf_range(0.06, 0.94)
	# 粒子更新
	var keep: Array = []
	for p in _bursts:
		p["age"] = float(p["age"]) + dt
		p["pos"] = p["pos"] + p["vel"] * dt
		p["vel"] = p["vel"] * 0.985 + Vector2(0.0, 30.0) * dt
		if float(p["age"]) < float(p["life"]):
			keep.append(p)
	_bursts = keep
	if _casting:
		_cast_t += dt
		var rev := 0
		for i in 6:
			if _cast_t >= 0.55 + float(i) * 0.30:
				rev += 1
		if rev > _revealed:
			for i in range(_revealed, rev):
				_on_line_revealed(i)
			_revealed = rev
		if _cast_t >= _cast_total:
			_finish_cast()
	queue_redraw()

func _finish_cast() -> void:
	_casting = false
	_selected = 0
	_page = 0
	_revealed = 6
	if not _pending_entry.is_empty():
		_entries.push_front(_pending_entry.duplicate(true))
		if _entries.size() > BOOK_MAX:
			_entries.resize(BOOK_MAX)
		_save_book()
	_pending_entry = {}
	if line_edit != null:
		line_edit.editable = true
	if btn_cast != null:
		btn_cast.disabled = false
	_ring_pulse_t = 0.0
	_spawn_finish_burst()
	queue_redraw()

func _on_line_revealed(i: int) -> void:
	_ring_pulse_t = 0.0
	var rc := _ritual_center()
	var pos := rc + Vector2(0.0, (2.5 - float(i)) * 24.0)
	for k in 20:
		var ang := _rng.randf_range(-PI, PI)
		var spd := _rng.randf_range(45.0, 165.0)
		var col := Color(0.95, 0.81, 0.48, 1.0) if k % 3 != 0 else Color(0.92, 0.40, 0.29, 1.0)
		_bursts.append({
			"pos": pos + Vector2(_rng.randf_range(-46.0, 46.0), _rng.randf_range(-8.0, 8.0)),
			"vel": Vector2(cos(ang), sin(ang)) * spd,
			"life": _rng.randf_range(0.45, 0.85),
			"age": 0.0,
			"size": _rng.randf_range(1.3, 3.0),
			"col": col,
		})

func _spawn_finish_burst() -> void:
	var rc := _ritual_center()
	for k in 44:
		var ang := TAU * float(k) / 44.0 + _rng.randf_range(-0.08, 0.08)
		var spd := _rng.randf_range(80.0, 230.0)
		var col := Color(0.95, 0.80, 0.46, 1.0) if k % 4 != 0 else Color(0.92, 0.40, 0.29, 1.0)
		_bursts.append({
			"pos": rc,
			"vel": Vector2(cos(ang), sin(ang)) * spd,
			"life": _rng.randf_range(0.6, 1.15),
			"age": 0.0,
			"size": _rng.randf_range(1.4, 3.4),
			"col": col,
		})

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _delete_prompt_open:
		if _handle_delete_prompt_input(event):
			get_viewport().set_input_as_handled()
		return
	if _download_prompt_open:
		if _handle_dl_prompt_input(event):
			get_viewport().set_input_as_handled()
		return
	if _reading_open:
		if _handle_reading_input(event):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			close()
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
	if tap:
		if line_edit != null and not line_edit.get_global_rect().grow(6.0).has_point(pos):
			if line_edit.has_focus():
				line_edit.release_focus()
				if get_viewport() != null:
					get_viewport().gui_release_focus()
		if _handle_ledger_tap(pos):
			get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and visible:
		if _delete_prompt_open:
			_close_delete_prompt()
		elif _download_prompt_open:
			_close_download_prompt()
		elif _reading_open:
			_close_reading()
		else:
			close()

func _jie_btn_rect() -> Rect2:
	var r := _ledger_rect
	return Rect2(r.end.x - 16.0 - 62.0, r.position.y + 11.0, 62.0, 28.0)

func _del_btn_rect() -> Rect2:
	var jb := _jie_btn_rect()
	return Rect2(jb.position.x - 8.0 - 62.0, jb.position.y, 62.0, jb.size.y)

func _handle_ledger_tap(pos: Vector2) -> bool:
	if _casting:
		return _ledger_rect.has_point(pos)
	if not _ledger_rect.has_point(pos):
		return false
	if _del_btn_rect().has_point(pos):
		_on_del_pressed()
		return true
	if _jie_btn_rect().has_point(pos):
		_on_jie_pressed()
		return true
	var r := _ledger_rect
	var top := r.position.y + 46.0
	var row_h := 70.0
	if pos.y >= top and pos.y < top + row_h * float(PAGE_ROWS):
		var row := int((pos.y - top) / row_h)
		var idx := _page * PAGE_ROWS + row
		if idx >= 0 and idx < _entries.size():
			_selected = idx
			queue_redraw()
		return true
	var pc := _page_count()
	if pc > 1 and pos.y >= top + row_h * float(PAGE_ROWS):
		if pos.x < r.position.x + r.size.x * 0.5:
			_page = maxi(0, _page - 1)
		else:
			_page = mini(pc - 1, _page + 1)
		queue_redraw()
		return true
	return true

# ---------- 解卦阅读面板 / 下载提示：几何与输入 ----------

func _reading_panel_rect() -> Rect2:
	return Rect2(_content_x, 42.0, _content_w, H - 96.0)

func _reading_view_rect() -> Rect2:
	var pr := _reading_panel_rect()
	return Rect2(pr.position.x + 28.0, pr.position.y + 152.0, pr.size.x - 56.0, pr.size.y - 244.0)

func _reading_close_rect() -> Rect2:
	var pr := _reading_panel_rect()
	return Rect2(pr.end.x - 58.0, pr.position.y + 14.0, 40.0, 36.0)

func _reading_regen_rect() -> Rect2:
	var pr := _reading_panel_rect()
	return Rect2(pr.end.x - 28.0 - 146.0, pr.end.y - 58.0, 146.0, 40.0)

func _dl_prompt_geom() -> Dictionary:
	var pw := minf(560.0, W - 64.0)
	var ph := 380.0
	var pr := Rect2((W - pw) * 0.5, maxf(90.0, (H - ph) * 0.5 - 20.0), pw, ph)
	var bw := minf(176.0, (pw - 72.0) * 0.5)
	var by := pr.end.y - 68.0
	return {
		"panel": pr,
		"go": Rect2(pr.position.x + 24.0, by, bw, 46.0),
		"cancel": Rect2(pr.end.x - 24.0 - bw, by, bw, 46.0),
	}

func _delete_prompt_geom() -> Dictionary:
	var pw := minf(540.0, W - 64.0)
	var ph := 356.0
	var pr := Rect2((W - pw) * 0.5, maxf(90.0, (H - ph) * 0.5 - 10.0), pw, ph)
	var bw := minf(176.0, (pw - 72.0) * 0.5)
	var by := pr.end.y - 68.0
	return {
		"panel": pr,
		"delete": Rect2(pr.position.x + 24.0, by, bw, 46.0),
		"cancel": Rect2(pr.end.x - 24.0 - bw, by, bw, 46.0),
	}

func _handle_reading_input(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_close_reading()
			return true
		if event.keycode == KEY_DOWN or event.keycode == KEY_PAGEDOWN:
			_reading_scroll = clampf(_reading_scroll + (64.0 if event.keycode == KEY_DOWN else 420.0), 0.0, _reading_max_scroll)
			_reading_vel = 0.0
			_reading_follow = _reading_scroll >= _reading_max_scroll - 10.0
			queue_redraw()
			return true
		if event.keycode == KEY_UP or event.keycode == KEY_PAGEUP:
			_reading_scroll = clampf(_reading_scroll - (64.0 if event.keycode == KEY_UP else 420.0), 0.0, _reading_max_scroll)
			_reading_vel = 0.0
			_reading_follow = _reading_scroll >= _reading_max_scroll - 10.0
			queue_redraw()
			return true
		return false
	if event is InputEventScreenTouch:
		if event.pressed:
			_reading_press(event.position)
		else:
			_reading_release()
		return true
	if event is InputEventScreenDrag:
		_reading_drag(event.position)
		return true
	if event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_reading_scroll = clampf(_reading_scroll + 76.0, 0.0, _reading_max_scroll)
			_reading_vel = 0.0
			_reading_follow = _reading_scroll >= _reading_max_scroll - 10.0
			queue_redraw()
			return true
		if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_reading_scroll = clampf(_reading_scroll - 76.0, 0.0, _reading_max_scroll)
			_reading_vel = 0.0
			_reading_follow = _reading_scroll >= _reading_max_scroll - 10.0
			queue_redraw()
			return true
		if DisplayServer.is_touchscreen_available():
			return true
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_reading_press(event.position)
			else:
				_reading_release()
		return true
	if event is InputEventMouseMotion:
		if _reading_dragging:
			_reading_drag(event.position)
		return true
	return false

func _reading_press(pos: Vector2) -> void:
	if _reading_close_rect().has_point(pos):
		_close_reading()
		return
	if _reading_regen_rect().has_point(pos):
		if _interp_state != "loading":
			_on_regen_pressed()
		return
	if _reading_panel_rect().has_point(pos):
		_reading_dragging = true
		_reading_drag_last = pos.y
		_reading_vel = 0.0

func _reading_drag(pos: Vector2) -> void:
	if not _reading_dragging:
		return
	var dy := pos.y - _reading_drag_last
	_reading_drag_last = pos.y
	if absf(dy) > 0.01:
		_reading_scroll = clampf(_reading_scroll - dy, 0.0, _reading_max_scroll)
		_reading_vel = clampf(-dy * 48.0, -1800.0, 1800.0)
		_reading_follow = _reading_scroll >= _reading_max_scroll - 12.0
		queue_redraw()

func _reading_release() -> void:
	_reading_dragging = false
	if absf(_reading_vel) < 60.0:
		_reading_vel = 0.0

func _handle_dl_prompt_input(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_close_download_prompt()
			return true
		return false
	var pos := Vector2.ZERO
	var tap := false
	if event is InputEventScreenTouch and event.pressed:
		pos = event.position
		tap = true
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if DisplayServer.is_touchscreen_available():
			return true
		pos = event.position
		tap = true
	if not tap:
		return true
	var g := _dl_prompt_geom()
	if (g["go"] as Rect2).has_point(pos):
		_download_prompt_open = false
		_set_page_controls_visible(not _reading_open)
		queue_redraw()
		download_requested.emit()
	elif (g["cancel"] as Rect2).has_point(pos) or not (g["panel"] as Rect2).has_point(pos):
		_close_download_prompt()
	return true

func _handle_delete_prompt_input(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_close_delete_prompt()
			return true
		return false
	var pos := Vector2.ZERO
	var tap := false
	if event is InputEventScreenTouch and event.pressed:
		pos = event.position
		tap = true
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if DisplayServer.is_touchscreen_available():
			return true
		pos = event.position
		tap = true
	if not tap:
		return true
	var g := _delete_prompt_geom()
	if (g["delete"] as Rect2).has_point(pos):
		_confirm_delete_entry()
	elif (g["cancel"] as Rect2).has_point(pos) or not (g["panel"] as Rect2).has_point(pos):
		_close_delete_prompt()
	return true

# ---------- 验卦簿存取 ----------

func _load_book() -> void:
	_entries.clear()
	if not FileAccess.file_exists(_book_path):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(_book_path))
	if typeof(data) != TYPE_DICTIONARY:
		return
	var arr = data.get("entries", [])
	if typeof(arr) != TYPE_ARRAY:
		return
	for item in arr:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		if not item.has("ben") or not item.has("lines") or not item.has("q"):
			continue
		if typeof(item.get("lines")) != TYPE_ARRAY or (item.get("lines") as Array).size() < 6:
			continue
		_entries.append(item)
		if _entries.size() >= BOOK_MAX:
			break

func _save_book() -> void:
	if _nosave:
		return
	var f := FileAccess.open(_book_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"version": 1, "entries": _entries}, "\t"))

func _page_count() -> int:
	return maxi(1, int(ceil(float(_entries.size()) / float(PAGE_ROWS))))

# ---------- 解卦：本地模型调用 / 结果缓存 / 阅读面板 / 下载提示 ----------

func _entry_key(e: Dictionary) -> String:
	return "%s|%s|%s" % [str(int(e.get("t", 0))), str(e.get("full_time", "")), str(e.get("q", ""))]

func _load_readings() -> void:
	_readings.clear()
	if _nosave:
		return
	if not FileAccess.file_exists(_readings_path):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(_readings_path))
	if typeof(data) != TYPE_DICTIONARY:
		return
	var d = data.get("readings", {})
	if typeof(d) != TYPE_DICTIONARY:
		return
	for k in d:
		var item = d[k]
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var tx := str(item.get("text", "")).strip_edges()
		if tx != "":
			_readings[str(k)] = {"text": tx, "saved": int(item.get("saved", 0))}

func _save_reading(key: String, text: String) -> void:
	if _nosave or key == "" or text.strip_edges() == "":
		return
	_readings[key] = {"text": text.strip_edges(), "saved": int(Time.get_unix_time_from_system())}
	_save_readings()

func _save_readings() -> void:
	if _nosave:
		return
	# 只保留仍在验卦簿里的卦录对应解读，避免文件无限增长
	var keep := {}
	for e in _entries:
		var k := _entry_key(e)
		if _readings.has(k):
			keep[k] = _readings[k]
	_readings = keep
	var f := FileAccess.open(_readings_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"version": 1, "readings": _readings}, "\t"))

func _on_del_pressed() -> void:
	if _casting:
		return
	if _selected < 0 or _selected >= _entries.size():
		return
	_delete_prompt_open = true
	if line_edit != null:
		line_edit.release_focus()
	if get_viewport() != null:
		get_viewport().gui_release_focus()
	if OS.has_feature("mobile"):
		DisplayServer.virtual_keyboard_hide()
	_set_page_controls_visible(false)
	queue_redraw()

func _close_delete_prompt() -> void:
	if not _delete_prompt_open:
		return
	_delete_prompt_open = false
	_set_page_controls_visible(not _reading_open and not _download_prompt_open)
	queue_redraw()

## 确认删去选中的这一卦：同时移除它的解卦缓存，并修正选中项与页码
func _confirm_delete_entry() -> void:
	if _casting or _selected < 0 or _selected >= _entries.size():
		_delete_prompt_open = false
		_set_page_controls_visible(not _reading_open and not _download_prompt_open)
		queue_redraw()
		return
	var e: Dictionary = _entries[_selected]
	var k := _entry_key(e)
	if _reading_key == k and LlmService.busy_owner() == "divination":
		LlmService.cancel_if_owner("divination")
	_entries.remove_at(_selected)
	_readings.erase(k)
	_save_book()
	_save_readings()
	_delete_prompt_open = false
	if _entries.is_empty():
		_selected = -1
		_page = 0
	else:
		_selected = mini(_selected, _entries.size() - 1)
		_page = clampi(int(floor(float(_selected) / float(PAGE_ROWS))), 0, _page_count() - 1)
	_set_page_controls_visible(not _reading_open and not _download_prompt_open)
	queue_redraw()

func _on_jie_pressed() -> void:
	if _casting:
		return
	if _selected < 0 or _selected >= _entries.size():
		return
	var e: Dictionary = _entries[_selected]
	var k := _entry_key(e)
	if _readings.has(k):
		var cached := str((_readings[k] as Dictionary).get("text", "")).strip_edges()
		if cached != "":
			_open_cached_reading(e, k, cached)
			return
	if not LlmService.is_component_ready():
		_open_download_prompt()
		return
	_start_interpret(e)

func _open_cached_reading(e: Dictionary, key: String, text: String) -> void:
	if LlmService.busy_owner() == "divination":
		LlmService.cancel_if_owner("divination")
	_reading_entry = e
	_reading_key = key
	_reading_text = text
	_interp_raw = ""
	_interp_state = "done"
	_interp_error = ""
	_reading_open = true
	_reading_scroll = 0.0
	_reading_vel = 0.0
	_reading_dragging = false
	_reading_follow = false
	_set_page_controls_visible(false)
	if line_edit != null:
		line_edit.release_focus()
	if get_viewport() != null:
		get_viewport().gui_release_focus()
	LlmService.typing = false
	DisplayServer.virtual_keyboard_hide()
	queue_redraw()

func _start_interpret(e: Dictionary) -> void:
	if e.is_empty():
		return
	if not LlmService.is_component_ready():
		_open_download_prompt()
		return
	if LlmService.busy_owner() == "divination":
		LlmService.cancel_if_owner("divination")
	_reading_entry = e
	_reading_key = _entry_key(e)
	_reading_open = true
	_reading_scroll = 0.0
	_reading_vel = 0.0
	_reading_follow = true
	_reading_dragging = false
	_reading_text = ""
	_interp_raw = ""
	_interp_state = "loading"
	_interp_error = ""
	_loading_t = 0.0
	_set_page_controls_visible(false)
	if line_edit != null:
		line_edit.release_focus()
	if get_viewport() != null:
		get_viewport().gui_release_focus()
	LlmService.typing = false
	DisplayServer.virtual_keyboard_hide()
	var prompt := _build_interpret_prompt(e)
	if "--debug-llm" in OS.get_cmdline_user_args():
		print("[divine] 发送解卦提示词：\n" + prompt)
	var ok: bool = LlmService.start(prompt, LlmService.UNLIMITED_TOKENS, 0.72, 0.9, 40, 1.12, "divination")
	if not ok and _interp_state == "loading":
		_interp_state = "error"
		_interp_error = LlmService.last_error()
	queue_redraw()

func _close_reading() -> void:
	if not _reading_open:
		return
	if LlmService.busy_owner() == "divination":
		LlmService.cancel_if_owner("divination")
	_reading_open = false
	_interp_state = "idle"
	_interp_raw = ""
	_interp_error = ""
	_reading_dragging = false
	_reading_vel = 0.0
	_set_page_controls_visible(not _download_prompt_open)
	queue_redraw()

func _open_download_prompt() -> void:
	_download_prompt_open = true
	_set_page_controls_visible(false)
	queue_redraw()

func _close_download_prompt() -> void:
	_download_prompt_open = false
	_set_page_controls_visible(not _reading_open)
	queue_redraw()

## 问卦里点「去下载」后，control_bar 下载完宠物模块会回调这里：自动接着解当前这一卦
func on_component_ready() -> void:
	if not visible:
		return
	_download_prompt_open = false
	_set_page_controls_visible(not _reading_open)
	if _reading_open and _interp_state == "error" and not _reading_entry.is_empty():
		_start_interpret(_reading_entry)
	elif not _reading_open and _selected >= 0 and _selected < _entries.size():
		_start_interpret(_entries[_selected])
	queue_redraw()

func _on_component_changed() -> void:
	if _download_prompt_open and LlmService.is_component_ready():
		_download_prompt_open = false
		_set_page_controls_visible(not _reading_open)
		queue_redraw()

func _on_regen_pressed() -> void:
	if _interp_state == "loading":
		return
	var target: Dictionary = _reading_entry
	if target.is_empty() and _selected >= 0 and _selected < _entries.size():
		target = _entries[_selected]
	if target.is_empty():
		return
	if not LlmService.is_component_ready():
		_open_download_prompt()
		return
	_start_interpret(target)

func _on_llm_chunk(owner: String, text: String) -> void:
	if owner != "divination" or not _reading_open or _interp_state != "loading":
		return
	_interp_raw += text
	_reading_text = _clean_reading(_interp_raw)
	if _reading_follow:
		_reading_scroll = _reading_max_scroll
	queue_redraw()

func _on_llm_finished(owner: String, text: String) -> void:
	if owner != "divination" or not _reading_open or _interp_state != "loading":
		return
	var raw := text if text.strip_edges() != "" else _interp_raw
	var final_text := _clean_reading(raw)
	if final_text == "":
		_interp_state = "error"
		_interp_error = "模型没有给出解卦内容，点「重新解卦」再试一次。"
		queue_redraw()
		return
	_reading_text = final_text
	_interp_state = "done"
	_interp_error = ""
	_reading_scroll = 0.0
	_reading_vel = 0.0
	_reading_follow = false
	_save_reading(_reading_key, final_text)
	if "--debug-llm" in OS.get_cmdline_user_args():
		print("[divine] 解卦完成：%s" % final_text.substr(0, 80))
	queue_redraw()

func _on_llm_failed(owner: String, reason: String) -> void:
	if owner != "divination" or not _reading_open or _interp_state != "loading":
		return
	_interp_state = "error"
	if reason.contains("打断"):
		_interp_error = "解卦被新的请求打断了，点「重新解卦」再试一次。"
	else:
		_interp_error = "解卦失败：" + reason + "\n点「重新解卦」再试一次。"
	queue_redraw()

## 去掉模型输出里的思考块，只保留正文（与宠物聊天同一套 Qwen3.5 关闭思考模式）
func _visible_text(text: String) -> String:
	var close_tag := "<" + "/think>"
	var pos := text.rfind(close_tag)
	if pos >= 0:
		return text.substr(pos + close_tag.length())
	if text.contains("<" + "think"):
		return ""
	return text

func _clean_reading(text: String) -> String:
	var s := _visible_text(text)
	var out := ""
	for i in s.length():
		var c := s.unicode_at(i)
		if c == 9:
			out += " "
		elif c == 13:
			continue
		elif c == 10:
			out += "\n"
		elif c >= 32:
			out += char(c)
	out = out.replace("<|im_start|>", "").replace("<|im_end|>", "")
	out = out.replace("<" + "think>", "").replace("<" + "/think>", "")
	while out.contains("\n\n\n"):
		out = out.replace("\n\n\n", "\n\n")
	return out.strip_edges()

## 把「所问 + 卦签」拼成给 Qwen3.5 的 ChatML 提示词；空 think 块保持关闭思考，直接出正文
func _build_interpret_prompt(e: Dictionary) -> String:
	var sys := (
		"你是通晓《周易》六爻的解卦者。请依据所问和卦签，用平实、克制的中文解读这一卦，不装神弄鬼，不编造卦辞，不作绝对吉凶保证。"
		+ "要求：分三段写，段落之间换行。第一段讲本卦的核心象意；"
		+ "第二段结合所问，说明动爻、变卦与世应带来的变化和提醒；"
		+ "第三段给两三条能实际去做的建议。总字数约 250 到 400 字。"
		+ "不要复述卦签原文，不用标题和编号，结尾写“仅供参考，事在人为。”"
	)
	var lines: Array = e.get("lines", [])
	var line_txt := ""
	for row in 6:
		var li := 5 - row
		if li < 0 or li >= lines.size():
			continue
		var ln: Dictionary = lines[li]
		var yy := "阴" if not bool(ln.get("yang", true)) else "阳"
		var dd := "动" if bool(ln.get("dong", false)) else "静"
		var tag := ""
		if bool(ln.get("shi", false)):
			tag = " 世"
		elif bool(ln.get("ying", false)):
			tag = " 应"
		line_txt += "%s爻 %s %s %s(%s) %s %s%s\n" % [
			str(ln.get("pos", "")), yy, dd, str(ln.get("ganzhi", "")), str(ln.get("zhi_el", "")),
			str(ln.get("qin", "")), str(ln.get("shen", "")), tag,
		]
	var hints: Array = e.get("hints", [])
	var hs: Array = []
	for h in hints:
		var htxt := str(h).strip_edges()
		while htxt.ends_with("。"):
			htxt = htxt.substr(0, htxt.length() - 1)
		hs.append(htxt)
	var hint_txt := "；".join(PackedStringArray(hs)) + "。" if hs.size() > 0 else ""
	var dong := str(e.get("dong", ""))
	if dong == "":
		dong = "六爻皆静"
	var bian := str(e.get("bian", "无变卦"))
	var bian_line := bian
	if bian != "" and bian != "无变卦":
		var bm := str(e.get("bian_mean", ""))
		if bm != "":
			bian_line += "（" + bm + "）"
	var user := (
		"【所问】" + str(e.get("q", "")) + "\n"
		+ "【起卦时间】" + str(e.get("full_time", "")) + "（" + str(e.get("day", "")) + "）\n"
		+ "【本卦】" + str(e.get("ben", "")) + "（" + str(e.get("upper", "")) + "上 " + str(e.get("lower", ""))
			+ "下，" + str(e.get("gong", "")) + "宫，世在" + str(POS_NAME[clampi(int(e.get("shi", 1)) - 1, 0, 5)])
			+ "爻，应在" + str(POS_NAME[clampi(int(e.get("ying", 1)) - 1, 0, 5)]) + "爻）：" + str(e.get("mean", "")) + "\n"
		+ "【动爻】" + dong + "\n"
		+ "【变卦】" + bian_line + "\n"
		+ "【六爻（自上而下）】\n" + line_txt
		+ "【卦变】" + str(e.get("var_text", "")) + "\n"
		+ "【观象】" + hint_txt + "\n"
		+ "请解这一卦。"
	)
	return (
		"<|im_start|>system\n" + sys + "<|im_end|>\n"
		+ "<|im_start|>user\n" + user + "<|im_end|>\n"
		+ "<|im_start|>assistant\n<think>\n\n</think>\n\n"
	)

# ---------- 卜算模型：采样与装卦 ----------

func _calc_probs(temperature: float, top_p: float) -> Array:
	var base := [0.0, log(3.0), log(3.0), 0.0]
	var z := [0.0, 0.0, 0.0, 0.0]
	var s := 0.0
	for i in 4:
		var v: float = exp(float(base[i]) / maxf(0.01, temperature))
		z[i] = v
		s += v
	var p := [z[0] / s, z[1] / s, z[2] / s, z[3] / s]
	if top_p < 0.999:
		var idx := [0, 1, 2, 3]
		idx.sort_custom(func(a, b): return float(p[a]) > float(p[b]))
		var acc := 0.0
		var keep: Array = []
		for k in idx:
			keep.append(k)
			acc += float(p[k])
			if acc >= top_p:
				break
		var q := [0.0, 0.0, 0.0, 0.0]
		var qs := 0.0
		for k in keep:
			q[k] = float(p[k])
			qs += float(p[k])
		for j in 4:
			q[j] = float(q[j]) / qs
		p = q
	return p

func _sample_from(p: Array, rng: RandomNumberGenerator) -> int:
	var r := rng.randf()
	var acc := 0.0
	for i in p.size():
		acc += float(p[i])
		if r <= acc:
			return i
	return p.size() - 1

func _jdn(y: int, m: int, d: int) -> int:
	var a := int((14 - m) / 12)
	var y2 := y + 4800 - a
	var m2 := m + 12 * a - 3
	return d + int((153 * m2 + 2) / 5) + 365 * y2 + int(y2 / 4) - int(y2 / 100) + int(y2 / 400) - 32045

func _day_gan_zhi(dt: Dictionary) -> Dictionary:
	var j := _jdn(int(dt.get("year", 2026)), int(dt.get("month", 1)), int(dt.get("day", 1)))
	var n := ((j + 49) % 60 + 60) % 60
	return {"gan": GAN[n % 10], "zhi": ZHI[n % 12], "idx": n}

func _gua_of(yao: Array) -> Dictionary:
	var lk := "%d%d%d" % [int(yao[0]), int(yao[1]), int(yao[2])]
	var uk := "%d%d%d" % [int(yao[3]), int(yao[4]), int(yao[5])]
	var lower: Dictionary = TRIGRAM[lk]
	var upper: Dictionary = TRIGRAM[uk]
	var uname := str(upper["n"])
	var lname := str(lower["n"])
	return {"lower": lower, "upper": upper, "name": str(GUA[uname][lname])}

func _gong_of(name: String) -> Dictionary:
	for g in GONG:
		var arr: Array = GONG[g]
		var i := arr.find(name)
		if i >= 0:
			return {"gong": str(g), "idx": i, "shi": int(SHI_BY_IDX[i])}
	return {}

func _liuqin(me_el: String, yao_el: String) -> String:
	if me_el == yao_el:
		return "兄弟"
	if str(SHENG.get(me_el, "")) == yao_el:
		return "子孙"
	if str(SHENG.get(yao_el, "")) == me_el:
		return "父母"
	if str(KE.get(me_el, "")) == yao_el:
		return "妻财"
	if str(KE.get(yao_el, "")) == me_el:
		return "官鬼"
	return "—"

func _zhi_of(gz: String) -> String:
	return gz.substr(1, 1) if gz.length() >= 2 else gz

func _liu_shen_start(gan: String) -> int:
	if gan == "甲" or gan == "乙":
		return 0
	if gan == "丙" or gan == "丁":
		return 1
	if gan == "戊":
		return 2
	if gan == "己":
		return 3
	if gan == "庚" or gan == "辛":
		return 4
	return 5

func _el_rel(a: String, b: String) -> String:
	if a == b:
		return "比和"
	if str(SHENG.get(a, "")) == b:
		return "世生应"
	if str(SHENG.get(b, "")) == a:
		return "应生世"
	if str(KE.get(a, "")) == b:
		return "世克应"
	if str(KE.get(b, "")) == a:
		return "应克世"
	return "—"

func _build_entry(question: String, dt: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var dgz := _day_gan_zhi(dt)
	var yao: Array = []
	var lao: Array = []
	var dong: Array = []
	var p := _calc_probs(1.0, 1.0)
	for i in 6:
		var s := _sample_from(p, rng)
		var is_yang := 1 if (s == 2 or s == 3) else 0
		yao.append(is_yang)
		var is_lao := (s == 0 or s == 3)
		lao.append(is_lao)
		if is_lao:
			dong.append(i)
	var g := _gua_of(yao)
	var gi := _gong_of(str(g["name"]))
	if gi.is_empty():
		gi = {"gong": "乾", "idx": 0, "shi": 6}
	var ay: Array = []
	var lower_in: Array = g["lower"]["in"]
	var upper_out: Array = g["upper"]["out"]
	for i in 3:
		ay.append(str(lower_in[i]))
	for j in 3:
		ay.append(str(upper_out[j]))
	var gong_name := str(gi["gong"])
	var me_el := str(GONG_EL.get(gong_name, "金"))
	var st := _liu_shen_start(str(dgz["gan"]))
	var qin: Array = []
	var shen: Array = []
	for k in 6:
		var zhi := _zhi_of(str(ay[k]))
		qin.append(_liuqin(me_el, str(ZHI_EL.get(zhi, "土"))))
		shen.append(str(LIUSHEN[(st + k) % 6]))
	var shi := int(gi["shi"])
	var ying := shi + 3 if shi <= 3 else shi - 3
	var biangua: Dictionary = {}
	if dong.size() > 0:
		var ny: Array = yao.duplicate()
		for d in dong:
			ny[int(d)] = 1 - int(ny[int(d)])
		biangua = _gua_of(ny)
	var ben_name := str(g["name"])
	var mean := str(MEAN.get(ben_name, ""))
	var bian_name := "无变卦"
	var bian_mean := ""
	if not biangua.is_empty():
		bian_name = str(biangua["name"])
		bian_mean = str(MEAN.get(bian_name, ""))
	var dong_positions: Array = []
	var dong_short := ""
	for k in dong:
		dong_positions.append(str(POS_NAME[int(k)]) + "爻")
		if dong_short != "":
			dong_short += "、"
		dong_short += str(POS_NAME[int(k)])
	var var_text := ""
	if dong.is_empty():
		var_text = "六爻皆静，没有变卦。局面暂时不动，短期难改，宜守成。"
	else:
		var_text = "动爻在 %s；变卦为 %s。%s" % ["、".join(dong_positions), bian_name, ("走向：" + bian_mean) if bian_mean != "" else ""]
	var hints: Array = []
	var shi_qin := str(qin[shi - 1])
	var ying_qin := str(qin[ying - 1])
	var shi_el := str(ZHI_EL.get(_zhi_of(str(ay[shi - 1])), "土"))
	var ying_el := str(ZHI_EL.get(_zhi_of(str(ay[ying - 1])), "土"))
	hints.append("世临%s，应临%s，世应五行是%s。" % [shi_qin, ying_qin, _el_rel(shi_el, ying_el)])
	if dong.size() > 0:
		for k in dong:
			var qi := str(qin[int(k)])
			if QIN_HINT.has(qi):
				hints.append("动在%s爻（%s）：%s。" % [str(POS_NAME[int(k)]), str(POS_MEAN[int(k)]), str(QIN_HINT[qi])])
	else:
		hints.append("没有动爻，说明眼下没有哪一处被推动，先别动。")
	var lines: Array = []
	for k in 6:
		var zhi2 := _zhi_of(str(ay[k]))
		lines.append({
			"pos": str(POS_NAME[k]),
			"yang": int(yao[k]) == 1,
			"dong": bool(lao[k]),
			"ganzhi": str(ay[k]),
			"qin": str(qin[k]),
			"zhi": zhi2,
			"zhi_el": str(ZHI_EL.get(zhi2, "土")),
			"shen": str(shen[k]),
			"shi": (k + 1) == shi,
			"ying": (k + 1) == ying,
		})
	var month := int(dt.get("month", 1))
	var day := int(dt.get("day", 1))
	var hour := int(dt.get("hour", 0))
	var minute := int(dt.get("minute", 0))
	var year := int(dt.get("year", 2026))
	var time_text := "%d/%d %02d:%02d" % [month, day, hour, minute]
	var full_time := "%d-%02d-%02d %02d:%02d" % [year, month, day, hour, minute]
	return {
		"t": int(Time.get_unix_time_from_system() * 1000.0),
		"time_text": time_text,
		"full_time": full_time,
		"q": question,
		"day": str(dgz["gan"]) + str(dgz["zhi"]) + "日",
		"day_gan": str(dgz["gan"]),
		"day_zhi": str(dgz["zhi"]),
		"ben": ben_name,
		"bian": bian_name,
		"bian_mean": bian_mean,
		"mean": mean,
		"dong": dong_short,
		"dong_idx": dong.duplicate(),
		"upper": str(g["upper"]["n"]),
		"lower": str(g["lower"]["n"]),
		"gong": gong_name,
		"shi": shi,
		"ying": ying,
		"lines": lines,
		"var_text": var_text,
		"hints": hints,
	}

func _seed_demo_entries() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261227
	var dt1 := {"year": 2026, "month": 12, "day": 27, "hour": 21, "minute": 14, "second": 0}
	var e1 := _build_entry("这桩活计能不能接下来", dt1, rng)
	var dt2 := {"year": 2026, "month": 12, "day": 28, "hour": 9, "minute": 2, "second": 0}
	var e2 := _build_entry("下个月的变动，该进还是该守", dt2, rng)
	_entries = [e2, e1]

# ---------- 调试参数 ----------

func _parse_debug_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--divine-open":
			_debug_open = true
		elif a == "--divine-cast":
			_debug_cast = true
		elif a == "--divine-nosave":
			_nosave = true
		elif a == "--divine-demo":
			_debug_demo = true
		elif a.begins_with("--divine-question:"):
			_debug_question = a.substr("--divine-question:".length())
		elif a.begins_with("--divine-shot:"):
			_debug_shot = a.substr("--divine-shot:".length())
		elif a.begins_with("--divine-wait:"):
			_debug_wait = maxf(0.05, float(a.substr("--divine-wait:".length())))
		elif a.begins_with("--divine-cast-hold:"):
			_debug_cast_hold = maxf(0.05, float(a.substr("--divine-cast-hold:".length())))
		elif a.begins_with("--divine-book:"):
			_book_path = "user://" + a.substr("--divine-book:".length())
		elif a.begins_with("--divine-readings:"):
			_readings_path = "user://" + a.substr("--divine-readings:".length())
		elif a == "--divine-click-btn":
			_debug_click_btn = true
		elif a == "--divine-jie-demo":
			_debug_reading_demo = true
		elif a == "--divine-jie-loading":
			_debug_reading_loading = true
		elif a == "--divine-dl-prompt":
			_debug_dl_prompt = true
		elif a == "--divine-jie-press":
			_debug_jie_press = true
		elif a == "--divine-prompt-test":
			_debug_prompt_test = true
		elif a == "--divine-del-prompt":
			_debug_del_prompt = true
		elif a == "--divine-del-confirm":
			_debug_del_confirm = true
		elif a.begins_with("--divine-jie-scroll:"):
			_debug_jie_scroll = maxf(0.0, float(a.substr("--divine-jie-scroll:".length())))
		elif a.begins_with("--divine-tap:"):
			var parts := a.substr("--divine-tap:".length()).split(",")
			if parts.size() >= 2:
				_debug_taps.append(Vector2(float(parts[0]), float(parts[1])))

func _debug_push_tap(pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = pos
	ev.global_position = pos
	get_viewport().push_input(ev, true)
	var ev2 := InputEventMouseButton.new()
	ev2.button_index = MOUSE_BUTTON_LEFT
	ev2.pressed = false
	ev2.position = pos
	ev2.global_position = pos
	get_viewport().push_input(ev2, true)

func _debug_maybe_start() -> void:
	var has_jie_dbg := _debug_reading_demo or _debug_reading_loading or _debug_dl_prompt or _debug_jie_press or _debug_jie_scroll >= 0.0 or _debug_prompt_test or _debug_del_prompt or _debug_del_confirm
	if not (_debug_open or _debug_cast or _debug_shot != "" or _debug_question != "" or _debug_click_btn or _debug_taps.size() > 0 or has_jie_dbg):
		return
	var only_shot := _debug_shot != "" and not _debug_open and not _debug_cast and _debug_question == "" and not _debug_click_btn and _debug_taps.is_empty() and not has_jie_dbg
	if not only_shot:
		if _debug_click_btn:
			await get_tree().create_timer(0.25 * _debug_wait / maxf(0.05, _debug_wait) + 0.35).timeout
			var p := get_parent()
			if p != null:
				var b = p.get("btn_divine")
				if b != null and b is Button:
					_debug_push_tap((b as Button).get_global_rect().get_center())
			await get_tree().create_timer(0.45).timeout
		else:
			open()
		if _debug_question != "":
			line_edit.text = _debug_question
		if not _debug_click_btn:
			await get_tree().create_timer(0.20).timeout
		if _debug_cast:
			_start_cast()
			var hold := _debug_cast_hold if _debug_cast_hold > 0.0 else (_cast_total + _debug_wait + 0.25)
			await get_tree().create_timer(hold).timeout
		else:
			await get_tree().create_timer(_debug_wait).timeout
		if has_jie_dbg:
			if _entries.is_empty():
				_seed_demo_entries()
			if _selected < 0 and _entries.size() > 0:
				_selected = 0
			if _debug_reading_demo:
				var e: Dictionary = _entries[0]
				_reading_entry = e
				_reading_key = _entry_key(e)
				_reading_open = true
				_set_page_controls_visible(false)
				_interp_state = "done"
				_reading_text = (
					"这一卦本卦为天风姤，上乾下巽，乾为天，巽为风，风行天下，万物相遇。卦象讲的是不期而遇、忽然起了变化，原本平稳的局面被一阵外来的风搅动。世爻落在上九，说明主动权在你手里，但也提醒你位置偏高，容易把话说满。\n\n"
					+ "动爻在初爻与三爻，初爻为根基，三爻为门户，两处同时发动，意味着事情的起点和中间的交接环节都在变。变卦为天水讼，讼有争执、分歧之意，说明接下来容易在责任、钱物或说法上出现不同意见，不宜硬碰硬。应爻临兄弟，对方未必是存心为难，只是各有立场，先把边界和条件讲清楚，比急着争一个对错更有用。\n\n"
					+ "就像你原本只想安安静静做完手里的事，忽然有人来问、来比较、来分一杯羹，心里难免起波澜。这时候最忌一时上头，把话说绝、把路走窄。风来得快，也会过去，关键是站稳自己的脚跟，不被一时的热闹带走。\n\n"
					+ "眼下更适合先观察，不必急着答应，也不必急着否定。把该留的证据留好，把要谈的条件摆明；能缓一步就缓一步，等对方的态度更清楚再落子。若一定要动，先从最小的一步试起，给自己留退路。\n\n"
					+ "仅供参考，事在人为。"
				)
				_reading_scroll = 0.0
				_reading_follow = false
			elif _debug_reading_loading:
				var e2: Dictionary = _entries[0]
				_reading_entry = e2
				_reading_key = _entry_key(e2)
				_reading_open = true
				_set_page_controls_visible(false)
				_interp_state = "loading"
				_reading_text = ""
				_interp_raw = ""
				_reading_scroll = 0.0
				_reading_follow = true
			elif _debug_dl_prompt:
				_download_prompt_open = true
				_set_page_controls_visible(false)
			elif _debug_jie_press:
				_on_jie_pressed()
			elif _debug_del_prompt or _debug_del_confirm:
				_delete_prompt_open = true
				_set_page_controls_visible(false)
				if _debug_del_confirm:
					await get_tree().create_timer(0.20).timeout
					_confirm_delete_entry()
					print("[divine] 删除后卦录数：", _entries.size(), " 选中：", _selected, " 页：", _page)
			if _debug_prompt_test and _entries.size() > 0:
				var prompt_txt := _build_interpret_prompt(_entries[0])
				print("PROMPT_BEGIN\n" + prompt_txt + "\nPROMPT_END")
				if _debug_shot != "":
					var pf := FileAccess.open(_debug_shot.get_base_dir().path_join("prompt.txt"), FileAccess.WRITE)
					if pf != null:
						pf.store_string(prompt_txt)
						pf.close()
			if _debug_jie_scroll >= 0.0 and _reading_open:
				_reading_text = _reading_text + "\n\n" + _reading_text
				await get_tree().create_timer(0.20).timeout
				_reading_scroll = _debug_jie_scroll
				_reading_follow = false
			await get_tree().create_timer(0.25).timeout
	else:
		await get_tree().create_timer(_debug_wait).timeout
	for tp in _debug_taps:
		_debug_push_tap(tp)
		await get_tree().create_timer(0.18).timeout
	if _debug_shot != "":
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if img != null:
			var p := _debug_shot
			if not p.is_absolute_path():
				p = ProjectSettings.globalize_path("res://" + p)
			DirAccess.make_dir_recursive_absolute(p.get_base_dir())
			img.save_png(p)
			print("[divine] shot saved: ", p)
	get_tree().quit()

# ---------- 绘制辅助 ----------

func _draw_glow(center: Vector2, radius: float, col: Color) -> void:
	if _glow_tex != null and radius > 0.0:
		draw_texture_rect(_glow_tex, Rect2(center.x - radius, center.y - radius, radius * 2.0, radius * 2.0), false, col)

func _draw_round(rect: Rect2, bg: Color, border: Color, radius: int, bw: int = 1) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = true
	draw_style_box(sb, rect)

func _wrap_lines(f: Font, text: String, fs: int, max_w: float) -> Array:
	var out: Array = []
	for para in text.split("\n"):
		var cur := ""
		for i in para.length():
			var ch := para.substr(i, 1)
			var test := cur + ch
			if cur != "" and f.get_string_size(test, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > max_w:
				out.append(cur)
				cur = ch
			else:
				cur = test
		out.append(cur)
	return out

func _wrap_reading_lines(f: Font, text: String, fs: int, max_w: float) -> Array:
	var out: Array = []
	var no_start := "，。、；：？！）》」』】”’…,.;:?!)]}"
	for para in text.split("\n"):
		var cur := ""
		for i in para.length():
			var ch := para.substr(i, 1)
			var test := cur + ch
			if cur != "" and f.get_string_size(test, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > max_w:
				if no_start.contains(ch):
					cur = test
				else:
					out.append(cur)
					cur = ch
			else:
				cur = test
		out.append(cur)
	return out

func _draw_wrapped(f: Font, text: String, x: float, baseline_y: float, max_w: float, fs: int, col: Color, line_h: float) -> float:
	var lines := _wrap_lines(f, text, fs, max_w)
	var cy := baseline_y
	for ln in lines:
		draw_string(f, Vector2(x, cy), str(ln), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		cy += line_h
	return cy

func _text_center(f: Font, text: String, cx: float, baseline_y: float, fs: int, col: Color) -> float:
	var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(f, Vector2(cx - tw * 0.5, baseline_y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	return tw

func _ellipsize(f: Font, text: String, fs: int, max_w: float) -> String:
	if f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= max_w:
		return text
	var s := text
	while s.length() > 1:
		s = s.substr(0, s.length() - 1)
		if f.get_string_size(s + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= max_w:
			return s + "…"
	return "…"

func _dashed_line(x1: float, x2: float, y: float, col: Color, dash: float = 5.0, gap: float = 5.0) -> void:
	var x := x1
	while x < x2:
		var nx := minf(x2, x + dash)
		draw_line(Vector2(x, y), Vector2(nx, y), col, 1.0, true)
		x += dash + gap

func _corner_brackets(rect: Rect2, col: Color, length: float = 18.0) -> void:
	var l := rect.position.x
	var t := rect.position.y
	var r := rect.end.x
	var b := rect.end.y
	draw_line(Vector2(l, t + length), Vector2(l, t), col, 1.2, true)
	draw_line(Vector2(l, t), Vector2(l + length, t), col, 1.2, true)
	draw_line(Vector2(r - length, t), Vector2(r, t), col, 1.2, true)
	draw_line(Vector2(r, t), Vector2(r, t + length), col, 1.2, true)
	draw_line(Vector2(l, b - length), Vector2(l, b), col, 1.2, true)
	draw_line(Vector2(l, b), Vector2(l + length, b), col, 1.2, true)
	draw_line(Vector2(r - length, b), Vector2(r, b), col, 1.2, true)
	draw_line(Vector2(r, b - length), Vector2(r, b), col, 1.2, true)

# ---------- 主绘制 ----------

func _draw() -> void:
	if not visible:
		return
	_draw_backdrop()
	_draw_frame()
	_draw_header()
	_draw_input_hints()
	_draw_detail()
	_draw_ledger()
	_draw_footer()
	if _reading_open:
		_draw_reading()
	if _download_prompt_open:
		_draw_dl_prompt()
	if _delete_prompt_open:
		_draw_delete_prompt()

func _draw_backdrop() -> void:
	draw_rect(Rect2(0, 0, W, H), INK, true)
	# 深空光晕
	_draw_glow(Vector2(W * 0.5, H * 0.16), W * 0.72, Color(0.22, 0.27, 0.46, 0.26))
	_draw_glow(Vector2(W * 0.16, H * 0.06), W * 0.45, Color(0.55, 0.42, 0.24, 0.12))
	_draw_glow(Vector2(W * 0.86, H * 0.30), W * 0.5, Color(0.35, 0.16, 0.13, 0.14))
	_draw_glow(Vector2(W * 0.5, H * 0.88), W * 0.9, Color(0.05, 0.08, 0.12, 0.55))
	# 星穹
	for s in _stars:
		var sx := float(s["x"]) * W
		var sy := float(s["y"]) * H
		var tw := 0.55 + 0.45 * sin(_anim_t * float(s["sp"]) + float(s["ph"]))
		var a := float(s["a"]) * tw
		draw_circle(Vector2(sx, sy), float(s["r"]), Color(0.86, 0.88, 0.95, a))
	# 几缕很淡的星轨
	var star_links := [[0, 11], [11, 24], [24, 37], [37, 0], [48, 62], [62, 75]]
	for pair in star_links:
		var a0: Dictionary = _stars[int(pair[0])]
		var a1: Dictionary = _stars[int(pair[1])]
		draw_line(Vector2(float(a0["x"]) * W, float(a0["y"]) * H), Vector2(float(a1["x"]) * W, float(a1["y"]) * H), Color(0.72, 0.78, 0.92, 0.06), 1.0, true)
	# 香炉青烟（顶部很淡的三缕）
	var smoke_base := Vector2(W * 0.5, 250.0)
	for k in 3:
		var pts := PackedVector2Array()
		for i in 16:
			var u := float(i) / 15.0
			var yy := smoke_base.y - 170.0 * u + float(k - 1) * 2.0
			var xx := smoke_base.x + float(k - 1) * 26.0 + sin(u * 4.2 + _anim_t * 0.55 + float(k) * 1.7) * (10.0 + 18.0 * u)
			pts.append(Vector2(xx, yy))
		draw_polyline(pts, Color(0.76, 0.72, 0.62, 0.055), 2.2, true)
	# 上升金尘
	for m in _motes:
		var mx := float(m["x"]) * W + sin(_anim_t * 0.5 + float(m["ph"])) * 10.0
		var my := float(m["y"]) * H
		var ma := 0.18 + 0.22 * (0.5 + 0.5 * sin(_anim_t * 1.1 + float(m["ph"])))
		draw_circle(Vector2(mx, my), float(m["r"]), Color(0.95, 0.82, 0.50, ma))

func _draw_frame() -> void:
	_draw_round(Rect2(12, 12, W - 24, H - 24), Color(0, 0, 0, 0), Color(0.78, 0.63, 0.38, 0.24), 2, 1)
	var inner := Rect2(20, 20, W - 40, H - 40)
	_corner_brackets(inner, Color(0.86, 0.72, 0.46, 0.52), 22.0)
	# 顶部中心菱形
	var c := Vector2(W * 0.5, 29.0)
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -5), c + Vector2(7, 0), c + Vector2(0, 5), c + Vector2(-7, 0)]), Color(0.86, 0.72, 0.46, 0.72))
	draw_circle(c, 2.0, Color(0.55, 0.20, 0.15, 0.9))

func _draw_header() -> void:
	# 顶部右侧小字
	var tr_text := "本机 · 验卦簿"
	if _entries.size() > 0:
		tr_text = "本机 · 卦录 %d" % _entries.size()
	var tw := sans_font.get_string_size(tr_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	draw_string(sans_font, Vector2(W - 34.0 - tw, 40.0), tr_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.60, 0.56, 0.47, 0.9))
	# 标题
	var cx := W * 0.5
	var kicker := "玄 机 · 六 爻 卜 算"
	var kw := _text_center(serif_font, kicker, cx, 82.0, 12, Color(0.73, 0.62, 0.42, 0.92))
	draw_line(Vector2(cx - kw * 0.5 - 46.0, 78.0), Vector2(cx - kw * 0.5 - 12.0, 78.0), Color(0.76, 0.62, 0.38, 0.40), 1.0, true)
	draw_line(Vector2(cx + kw * 0.5 + 12.0, 78.0), Vector2(cx + kw * 0.5 + 46.0, 78.0), Color(0.76, 0.62, 0.38, 0.40), 1.0, true)
	_draw_glow(Vector2(cx, 126.0), 170.0, Color(0.78, 0.60, 0.32, 0.16))
	var title := "问  卦"
	var tsize := 46
	var t_pos := Vector2(cx - 22.0, 144.0)
	draw_string(serif_font, t_pos + Vector2(2.0, 3.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, tsize, Color(0.0, 0.0, 0.0, 0.55))
	draw_string(serif_font, t_pos, title, HORIZONTAL_ALIGNMENT_LEFT, -1, tsize, Color(0.95, 0.87, 0.68, 1.0))
	# 朱砂小印
	var seal := Rect2(cx + 62.0, 104.0, 30.0, 30.0)
	_draw_round(seal, Color(0.48, 0.13, 0.10, 0.92), Color(0.88, 0.64, 0.42, 0.55), 3, 1)
	_text_center(serif_font, "玄", seal.position.x + 15.0, seal.position.y + 22.0, 17, Color(0.94, 0.84, 0.68, 0.96))
	_text_center(serif_font, "一 事 一 占 · 心 诚 则 灵", cx, 170.0, 12, Color(0.70, 0.64, 0.52, 0.92))
	# 分隔线
	var y := 184.0
	var mid := cx
	var half_gap := 20.0
	draw_line(Vector2(_content_x, y), Vector2(mid - half_gap, y), Color(0.72, 0.59, 0.37, 0.34), 1.0, true)
	draw_line(Vector2(mid + half_gap, y), Vector2(_content_x + _content_w, y), Color(0.72, 0.59, 0.37, 0.34), 1.0, true)
	var d := Vector2(mid, y)
	draw_colored_polygon(PackedVector2Array([d + Vector2(0, -5), d + Vector2(6, 0), d + Vector2(0, 5), d + Vector2(-6, 0)]), Color(0.84, 0.70, 0.44, 0.85))

func _draw_input_hints() -> void:
	draw_string(sans_font, Vector2(_content_x + 2.0, 206.0), "所 问 何 事", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.78, 0.68, 0.49, 0.96))
	var right_text := "只入簿 · 不扰卦象"
	var tw := sans_font.get_string_size(right_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	draw_string(sans_font, Vector2(_content_x + _content_w - tw, 206.0), right_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.54, 0.51, 0.45, 0.85))
	var hint := "心念落于笔端 · 所问只作记录，不参与起卦"
	var col := Color(0.56, 0.54, 0.49, 0.88)
	var pulse := 1.0
	if _warn_t > 0.0:
		hint = _warn_text
		col = Color(0.94, 0.46, 0.34, 0.72 + 0.28 * sin(_anim_t * 8.0))
		pulse = 1.0
	hint = "  " + hint + "  "
	_text_center(sans_font, hint, W * 0.5, 290.0, 11, col * Color(1, 1, 1, pulse))

# ---------- 卦盘 / 太极 ----------

func _ritual_center() -> Vector2:
	return Vector2(_detail_rect.position.x + _detail_rect.size.x * 0.5, _detail_rect.position.y + _detail_rect.size.y * 0.44)

func _ritual_radius() -> float:
	return minf(148.0, _detail_rect.size.y * 0.27)

func _draw_bagua_compass(center: Vector2, radius: float, alpha: float, with_taiji: bool) -> void:
	if radius <= 4.0 or alpha <= 0.005:
		return
	var ring_col := Color(0.82, 0.69, 0.43, alpha)
	var thin_col := Color(0.72, 0.61, 0.40, alpha * 0.7)
	draw_arc(center, radius, 0.0, TAU, 96, ring_col, 1.3, true)
	draw_arc(center, radius * 0.94, 0.0, TAU, 96, Color(0.72, 0.60, 0.38, alpha * 0.45), 1.0, true)
	draw_arc(center, radius * 0.91, 0.0, TAU, 96, Color(0.72, 0.60, 0.38, alpha * 0.35), 1.0, true)
	draw_arc(center, radius * 0.44, 0.0, TAU, 64, Color(0.78, 0.65, 0.40, alpha * 0.55), 1.1, true)
	# 刻度
	for k in 32:
		var a := float(k) * TAU / 32.0 + _ring_angle * 0.3
		var d := Vector2(cos(a), sin(a))
		var long_tick := k % 4 == 0
		draw_line(center + d * radius * (0.91 if long_tick else 0.94), center + d * radius, Color(0.82, 0.69, 0.43, alpha * (0.85 if long_tick else 0.40)), 1.0, true)
	# 八卦
	for k in 8:
		var ang := _ring_angle + float(k) * TAU / 8.0 - PI * 0.5
		var d2 := Vector2(cos(ang), sin(ang))
		var tan := Vector2(-sin(ang), cos(ang))
		var key: String = TRI_KEYS_ORDER[k]
		var half := radius * 0.072
		var th := maxf(1.5, radius * 0.0115)
		var col := Color(0.86, 0.74, 0.49, alpha)
		for li in 3:
			var rr := radius * (0.66 + 0.075 * float(li))
			var p := center + d2 * rr
			if key.substr(li, 1) == "1":
				draw_line(p - tan * half, p + tan * half, col, th, true)
			else:
				var gap := half * 0.34
				draw_line(p - tan * half, p - tan * gap, col, th, true)
				draw_line(p + tan * gap, p + tan * half, col, th, true)
	# 八卦分隔小点
	for k in 8:
		var ang2 := _ring_angle + (float(k) + 0.5) * TAU / 8.0 - PI * 0.5
		var p2 := center + Vector2(cos(ang2), sin(ang2)) * radius * 0.80
		draw_circle(p2, maxf(1.5, radius * 0.012), Color(0.88, 0.75, 0.48, alpha * 0.72))
	if with_taiji:
		_draw_taiji(center, radius * 0.25, alpha)

func _draw_taiji(c: Vector2, r: float, alpha: float) -> void:
	if r <= 2.0:
		return
	var light := Color(0.90, 0.83, 0.67, alpha)
	var dark := Color(0.05, 0.06, 0.09, alpha)
	draw_circle(c, r, light)
	var pts := PackedVector2Array()
	for i in 25:
		var a := PI * 0.5 + PI * float(i) / 24.0
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	draw_colored_polygon(pts, dark)
	draw_circle(c + Vector2(0.0, -r * 0.5), r * 0.5, dark)
	draw_circle(c + Vector2(0.0, r * 0.5), r * 0.5, light)
	draw_circle(c + Vector2(0.0, -r * 0.5), r * 0.16, light)
	draw_circle(c + Vector2(0.0, r * 0.5), r * 0.16, dark)
	draw_arc(c, r, 0.0, TAU, 48, Color(0.82, 0.68, 0.42, alpha * 0.8), 1.2, true)

# ---------- 中央区域：空白 / 起卦 / 卦象 ----------

func _draw_detail() -> void:
	var r := _detail_rect
	_draw_round(r, Color(0.032, 0.042, 0.070, 0.76), Color(0.72, 0.58, 0.34, 0.34), 4, 1)
	_corner_brackets(r.grow(-6.0), Color(0.80, 0.66, 0.42, 0.30), 14.0)
	if _casting:
		_draw_casting(r)
		return
	if _selected >= 0 and _selected < _entries.size():
		var rc := Vector2(r.position.x + r.size.x * 0.5, r.position.y + r.size.y * 0.5)
		_draw_bagua_compass(rc, minf(r.size.x, r.size.y) * 0.39, 0.075, false)
		_draw_entry(r, _entries[_selected])
	else:
		_draw_idle(r)

func _draw_idle(r: Rect2) -> void:
	var rc := Vector2(r.position.x + r.size.x * 0.5, r.position.y + r.size.y * 0.43)
	var radius := minf(142.0, r.size.y * 0.27)
	_draw_glow(rc, radius * 2.2, Color(0.72, 0.57, 0.32, 0.10))
	_draw_bagua_compass(rc, radius, 0.55, true)
	# 六个空爻位
	var slot_w := 104.0
	var gap := 23.0
	var bh := 7.0
	for i in 6:
		var y := rc.y + (2.5 - float(i)) * gap - bh * 0.5
		var rect := Rect2(rc.x - slot_w * 0.5, y, slot_w, bh)
		_draw_round(rect, Color(0.0, 0.0, 0.0, 0.0), Color(0.78, 0.66, 0.43, 0.28), 2, 1)
		draw_string(serif_font, Vector2(rc.x - slot_w * 0.5 - 26.0, y + bh + 1.0), str(POS_NAME[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.62, 0.55, 0.42, 0.45))
	_text_center(serif_font, "静 心 · 落 笔 · 起 卦", rc.x, rc.y + radius + 52.0, 16, Color(0.88, 0.79, 0.61, 0.94))
	_text_center(sans_font, "写下所问之事，掷卦六爻，卦成即录于此簿", rc.x, rc.y + radius + 78.0, 11, Color(0.58, 0.55, 0.49, 0.86))

func _draw_casting(r: Rect2) -> void:
	var rc := _ritual_center()
	var radius := _ritual_radius()
	_draw_glow(rc, radius * 2.3, Color(0.78, 0.60, 0.33, 0.20))
	# 脉冲法环
	var pulse := clampf(_ring_pulse_t / 0.6, 0.0, 1.0)
	if pulse < 1.0:
		draw_arc(rc, radius * (0.62 + 0.48 * pulse), 0.0, TAU, 96, Color(0.94, 0.79, 0.48, 0.45 * (1.0 - pulse)), 2.0, true)
	_draw_bagua_compass(rc, radius, 0.86, true)
	# 六个爻位自下而上
	var gap := 24.0
	var slot_w := 112.0
	var bh := 8.0
	for i in 6:
		var y := rc.y + (2.5 - float(i)) * gap - bh * 0.5
		draw_string(serif_font, Vector2(rc.x - slot_w * 0.5 - 28.0, y + bh + 1.0), str(POS_NAME[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.78, 0.68, 0.50, 0.8))
		if i < _revealed and not _pending_entry.is_empty():
			var lines: Array = _pending_entry.get("lines", [])
			if i < lines.size():
				_draw_yao_bar(rc.x, y, slot_w, bh, bool(lines[i]["yang"]), bool(lines[i]["dong"]), 1.0)
				continue
		# 未落爻位
		_draw_round(Rect2(rc.x - slot_w * 0.5, y, slot_w, bh), Color(0.0, 0.0, 0.0, 0.0), Color(0.78, 0.66, 0.43, 0.26), 2, 1)
	# 金屑/火星
	for p in _bursts:
		var age := float(p["age"])
		var life := float(p["life"])
		var a := clampf(1.0 - age / life, 0.0, 1.0)
		var col: Color = p["col"]
		var pp: Vector2 = p["pos"]
		var sz := float(p["size"])
		draw_circle(pp, sz, Color(col.r, col.g, col.b, a))
		if a > 0.35:
			_draw_glow(pp, sz * 5.0, Color(col.r, col.g, col.b, a * 0.28))
	# 状态文字
	var status := "焚 香 静 气 · 心 念 归 一"
	if _revealed >= 6:
		status = "六 爻 已 定 · 观 象 成 卦"
	elif _revealed > 0:
		var cur_name := str(POS_NAME[_revealed])
		status = "已 定 %s 爻 · 凝 神 定 %s 爻" % [str(POS_NAME[_revealed - 1]), cur_name]
	_text_center(serif_font, status, rc.x, rc.y + radius + 54.0, 15, Color(0.90, 0.81, 0.63, 0.95))
	_text_center(sans_font, "六爻自下而上，一爻一象 · 心静则卦明", rc.x, rc.y + radius + 79.0, 11, Color(0.58, 0.55, 0.49, 0.86))

func _draw_yao_bar(cx: float, y: float, width: float, height: float, yang: bool, dong: bool, alpha: float) -> void:
	var col := Color(0.93, 0.88, 0.76, alpha) if not dong else Color(0.94, 0.42, 0.30, alpha)
	if dong:
		_draw_glow(Vector2(cx, y + height * 0.5), 56.0, Color(0.95, 0.38, 0.26, 0.32 * alpha))
	if yang:
		_draw_round(Rect2(cx - width * 0.5, y, width, height), col, Color(0, 0, 0, 0), 2, 0)
	else:
		var gap := 10.0
		var half := (width - gap) * 0.5
		_draw_round(Rect2(cx - width * 0.5, y, half, height), col, Color(0, 0, 0, 0), 2, 0)
		_draw_round(Rect2(cx - width * 0.5 + half + gap, y, half, height), col, Color(0, 0, 0, 0), 2, 0)
	if dong:
		draw_circle(Vector2(cx + width * 0.5 + 12.0, y + height * 0.5), 2.6, Color(0.96, 0.54, 0.38, alpha))

func _draw_entry(r: Rect2, e: Dictionary) -> void:
	var ds := clampf(r.size.y / 590.0, 0.78, 1.12)
	var px := r.position.x + 22.0
	var py := r.position.y + 24.0
	var inner_w := r.size.x - 44.0
	var q := str(e.get("q", ""))
	# 所问标签 + 问题
	_draw_round(Rect2(px, py - 12.0 * ds, 32.0 * ds, 18.0 * ds), Color(0.40, 0.12, 0.10, 0.85), Color(0.82, 0.62, 0.40, 0.42), 2, 1)
	_text_center(serif_font, "所问", px + 16.0 * ds, py + 1.5 * ds, int(10.0 * ds), Color(0.92, 0.82, 0.64, 0.96))
	var qx := px + 42.0 * ds
	var qfs := int(round(16.0 * ds))
	var qh := 24.0 * ds
	var y := _draw_wrapped(serif_font, "「%s」" % q, qx, py, inner_w - 42.0 * ds, qfs, IVORY, qh)
	var meta := "%s · %s · 六爻成卦" % [str(e.get("full_time", "")), str(e.get("day", ""))]
	draw_string(sans_font, Vector2(qx, y - 2.0 * ds), meta, HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(10.5 * ds)), Color(0.58, 0.55, 0.49, 0.90))
	y += 8.0 * ds
	_dashed_line(px, px + inner_w, y, Color(0.72, 0.59, 0.37, 0.25))
	y += 20.0 * ds
	# 左右两栏
	var col_top := y
	var left_w := minf(394.0, inner_w * 0.62)
	var right_x := px + left_w + 14.0
	var right_w := inner_w - left_w - 14.0
	var row_h := 34.0 * ds
	var lines: Array = e.get("lines", [])
	for row in 6:
		var li := 5 - row
		if li < 0 or li >= lines.size():
			continue
		var ln: Dictionary = lines[li]
		var y0 := col_top + float(row) * row_h
		var mid_y := y0 + row_h * 0.5
		# 爻位名
		draw_string(serif_font, Vector2(px, mid_y + 4.5 * ds), str(ln.get("pos", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(13.0 * ds)), Color(0.76, 0.66, 0.48, 0.95))
		# 阴阳爻
		var bx := px + 25.0
		var bw := 86.0
		var bh := 7.5 * ds
		var is_yang := bool(ln.get("yang", true))
		var is_dong := bool(ln.get("dong", false))
		var bar_col := Color(0.92, 0.88, 0.77, 0.96) if not is_dong else Color(0.94, 0.43, 0.31, 0.98)
		if is_dong:
			_draw_glow(Vector2(bx + bw * 0.5, mid_y), 44.0 * ds, Color(0.95, 0.38, 0.26, 0.28))
		if is_yang:
			_draw_round(Rect2(bx, mid_y - bh * 0.5, bw, bh), bar_col, Color(0, 0, 0, 0), 2, 0)
		else:
			var gap := 10.0
			var half := (bw - gap) * 0.5
			_draw_round(Rect2(bx, mid_y - bh * 0.5, half, bh), bar_col, Color(0, 0, 0, 0), 2, 0)
			_draw_round(Rect2(bx + half + gap, mid_y - bh * 0.5, half, bh), bar_col, Color(0, 0, 0, 0), 2, 0)
		# 纳甲六亲六神
		var mfs := int(round(10.8 * ds))
		var meta_txt := "%s · %s · %s%s · %s" % [str(ln.get("ganzhi", "")), str(ln.get("qin", "")), str(ln.get("zhi", "")), str(ln.get("zhi_el", "")), str(ln.get("shen", ""))]
		var mx := px + 120.0
		var meta_col := Color(0.82, 0.79, 0.70, 0.92)
		if is_dong:
			meta_col = Color(0.92, 0.76, 0.64, 0.96)
		draw_string(sans_font, Vector2(mx, mid_y + 4.0 * ds), meta_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, mfs, meta_col)
		# 世应动 标签（靠右排列）
		var tag_x := px + left_w
		var tags: Array = []
		if bool(ln.get("shi", false)):
			tags.append("世")
		if bool(ln.get("ying", false)):
			tags.append("应")
		if is_dong:
			tags.append("动")
		for t_idx in range(tags.size() - 1, -1, -1):
			var tag := str(tags[t_idx])
			var tw := 21.0 * ds
			var th := 17.0 * ds
			tag_x -= tw + 3.0 * ds
			var tr := Rect2(tag_x, mid_y - th * 0.5, tw, th)
			if tag == "动":
				_draw_round(tr, Color(0.52, 0.14, 0.11, 0.92), Color(0.92, 0.60, 0.42, 0.55), 2, 1)
				_text_center(serif_font, tag, tr.position.x + tw * 0.5, tr.position.y + th * 0.72, int(round(10.0 * ds)), Color(0.98, 0.84, 0.68, 0.98))
			else:
				_draw_round(tr, Color(0.10, 0.12, 0.16, 0.55), Color(0.78, 0.65, 0.42, 0.65), 2, 1)
				_text_center(serif_font, tag, tr.position.x + tw * 0.5, tr.position.y + th * 0.72, int(round(10.0 * ds)), Color(0.88, 0.78, 0.58, 0.96))
	# 右栏：本卦 / 之卦
	var ry := col_top + 12.0 * ds
	draw_string(serif_font, Vector2(right_x, ry), "本  卦", HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(10.0 * ds)), Color(0.66, 0.58, 0.43, 0.95))
	ry += 29.0 * ds
	draw_string(serif_font, Vector2(right_x, ry), str(e.get("ben", "")), HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(24.0 * ds)), Color(0.96, 0.87, 0.67, 1.0))
	ry += 8.0 * ds
	var sub := "%s上 %s下 · %s宫 · 世在%s爻" % [str(e.get("upper", "")), str(e.get("lower", "")), str(e.get("gong", "")), str(POS_NAME[clampi(int(e.get("shi", 1)) - 1, 0, 5)])]
	ry += 12.0 * ds
	var sub_fs := int(round(10.0 * ds))
	var sub_lines := _wrap_lines(sans_font, sub, sub_fs, right_w)
	for sline in sub_lines:
		draw_string(sans_font, Vector2(right_x, ry), str(sline), HORIZONTAL_ALIGNMENT_LEFT, -1, sub_fs, Color(0.58, 0.55, 0.49, 0.92))
		ry += 15.0 * ds
	ry += 3.0 * ds
	_dashed_line(right_x, right_x + right_w, ry, Color(0.72, 0.59, 0.37, 0.28), 4.0, 4.0)
	ry += 19.0 * ds
	var mfs2 := int(round(12.0 * ds))
	ry = _draw_wrapped(serif_font, str(e.get("mean", "")), right_x, ry, right_w, mfs2, Color(0.88, 0.84, 0.75, 0.95), 19.0 * ds)
	ry += 11.0 * ds
	var bian := str(e.get("bian", "无变卦"))
	draw_string(serif_font, Vector2(right_x, ry), "之  卦", HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(10.0 * ds)), Color(0.66, 0.58, 0.43, 0.95))
	ry += 20.0 * ds
	if bian == "无变卦" or bian == "":
		draw_string(serif_font, Vector2(right_x, ry), "六爻皆静", HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(14.0 * ds)), Color(0.82, 0.78, 0.68, 0.95))
		ry += 17.0 * ds
	else:
		draw_string(serif_font, Vector2(right_x, ry), "→ " + bian, HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(14.0 * ds)), Color(0.94, 0.56, 0.40, 0.98))
		ry += 17.0 * ds
		if str(e.get("bian_mean", "")) != "":
			ry = _draw_wrapped(sans_font, str(e.get("bian_mean", "")), right_x, ry, right_w, int(round(10.8 * ds)), Color(0.72, 0.67, 0.58, 0.92), 16.0 * ds)
	# 下方：变卦走向 + 观象断语
	var y_after := col_top + row_h * 6.0 + 8.0 * ds
	_dashed_line(px, px + inner_w, y_after, Color(0.72, 0.59, 0.37, 0.25))
	y_after += 21.0 * ds
	draw_string(serif_font, Vector2(px, y_after), "卦  变", HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(10.0 * ds)), Color(0.66, 0.58, 0.43, 0.95))
	y_after += 20.0 * ds
	y_after = _draw_wrapped(sans_font, str(e.get("var_text", "")), px, y_after, inner_w, int(round(12.0 * ds)), Color(0.88, 0.84, 0.75, 0.94), 19.0 * ds)
	y_after += 11.0 * ds
	draw_string(serif_font, Vector2(px, y_after), "观  象", HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(10.0 * ds)), Color(0.66, 0.58, 0.43, 0.95))
	y_after += 20.0 * ds
	var hints: Array = e.get("hints", [])
	for h in hints:
		var line_text := "◇ " + str(h)
		y_after = _draw_wrapped(sans_font, line_text, px, y_after, inner_w, int(round(11.5 * ds)), Color(0.82, 0.78, 0.68, 0.92), 18.0 * ds)
		y_after += 2.0 * ds
	# 右下角「验」印
	var seal_size := 30.0 * ds
	var seal := Rect2(r.end.x - 22.0 - seal_size, r.end.y - 20.0 - seal_size, seal_size, seal_size)
	_draw_round(seal, Color(0.46, 0.12, 0.10, 0.82), Color(0.86, 0.62, 0.40, 0.48), 3, 1)
	_text_center(serif_font, "验", seal.position.x + seal_size * 0.5, seal.position.y + seal_size * 0.70, int(round(17.0 * ds)), Color(0.92, 0.80, 0.62, 0.92))

# ---------- 验卦簿列表 ----------

func _draw_ledger() -> void:
	var r := _ledger_rect
	_draw_round(r, Color(0.030, 0.039, 0.064, 0.82), Color(0.72, 0.58, 0.34, 0.34), 4, 1)
	_corner_brackets(r.grow(-5.0), Color(0.78, 0.64, 0.40, 0.26), 12.0)
	var hx := r.position.x + 18.0
	var hy := r.position.y + 30.0
	draw_string(serif_font, Vector2(hx, hy), "验 卦 簿", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.90, 0.80, 0.62, 0.98))
	_draw_round(Rect2(hx + 94.0, hy - 17.0, 21.0, 21.0), Color(0.46, 0.12, 0.10, 0.88), Color(0.84, 0.60, 0.38, 0.45), 2, 1)
	_text_center(serif_font, "录", hx + 104.5, hy - 2.0, 12, Color(0.94, 0.82, 0.64, 0.94))
	var note := "本机留存 · 删前须慎"
	var nw := sans_font.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	var jb := _jie_btn_rect()
	var db := _del_btn_rect()
	draw_string(sans_font, Vector2(db.position.x - 10.0 - nw, hy - 2.0), note, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.56, 0.53, 0.46, 0.88))
	var act_on := not _casting and _selected >= 0 and _selected < _entries.size()
	# 删卦按钮：删当前选中的卦录（先弹确认，防止误删）
	_draw_round(
		db,
		Color(0.20, 0.075, 0.065, 0.94) if act_on else Color(0.08, 0.09, 0.12, 0.55),
		Color(0.84, 0.48, 0.37, 0.88) if act_on else Color(0.45, 0.42, 0.36, 0.45),
		3, 1
	)
	_text_center(serif_font, "删 卦", db.position.x + db.size.x * 0.5, db.position.y + 19.5, 13, Color(0.98, 0.84, 0.72, 0.96) if act_on else Color(0.48, 0.45, 0.38, 0.75))
	# 解卦按钮：解当前选中的卦录（把所问与卦签交给本机小模型）
	var jie_on := act_on
	_draw_round(
		jb,
		Color(0.36, 0.105, 0.085, 0.94) if jie_on else Color(0.08, 0.09, 0.12, 0.55),
		Color(0.88, 0.72, 0.44, 0.92) if jie_on else Color(0.45, 0.42, 0.36, 0.45),
		3, 1
	)
	_text_center(serif_font, "解 卦", jb.position.x + jb.size.x * 0.5, jb.position.y + 19.5, 13, Color(0.97, 0.87, 0.66, 0.98) if jie_on else Color(0.48, 0.45, 0.38, 0.75))
	_dashed_line(r.position.x + 16.0, r.end.x - 16.0, r.position.y + 41.0, Color(0.72, 0.59, 0.37, 0.26))
	var top := r.position.y + 46.0
	var row_h := 70.0
	if _entries.is_empty():
		_text_center(serif_font, "簿 中 尚 无 卦 录", r.position.x + r.size.x * 0.5, top + 82.0, 16, Color(0.64, 0.59, 0.49, 0.92))
		_text_center(sans_font, "掷一卦，卦象自会记于此簿", r.position.x + r.size.x * 0.5, top + 108.0, 11, Color(0.50, 0.48, 0.43, 0.86))
		return
	var start := _page * PAGE_ROWS
	for row in PAGE_ROWS:
		var idx := start + row
		if idx >= _entries.size():
			break
		var e: Dictionary = _entries[idx]
		var y := top + float(row) * row_h
		var selected := idx == _selected
		var row_rect := Rect2(r.position.x + 10.0, y + 2.0, r.size.x - 20.0, row_h - 4.0)
		if selected:
			_draw_round(row_rect, Color(0.80, 0.63, 0.36, 0.12), Color(0.80, 0.63, 0.36, 0.34), 3, 1)
			draw_rect(Rect2(row_rect.position.x, row_rect.position.y + 8.0, 3.0, row_rect.size.y - 16.0), Color(0.86, 0.68, 0.38, 0.92), true)
		else:
			draw_circle(Vector2(row_rect.position.x + 12.0, row_rect.position.y + 17.0), 2.2, Color(0.66, 0.56, 0.39, 0.55))
		var tx := row_rect.position.x + 26.0
		var right_e := row_rect.end.x - 12.0
		# 第一行：时间 · 日干支；右侧本卦→变卦
		var meta := "%s  ·  %s" % [str(e.get("time_text", "")), str(e.get("day", ""))]
		draw_string(sans_font, Vector2(tx, y + 19.0), meta, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.64, 0.58, 0.45, 0.92))
		var bian_name := str(e.get("bian", "无变卦"))
		var gua_short := "→ " + bian_name if (bian_name != "" and bian_name != "无变卦") else "六爻皆静"
		var gw := sans_font.get_string_size(gua_short, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		draw_string(sans_font, Vector2(right_e - gw, y + 19.0), gua_short, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.86, 0.50, 0.37, 0.92))
		# 第二行：问题原话
		var q_text := "「%s」" % str(e.get("q", ""))
		q_text = _ellipsize(sans_font, q_text, 13, right_e - tx)
		draw_string(sans_font, Vector2(tx, y + 39.0), q_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.92, 0.87, 0.78, 0.96) if selected else Color(0.82, 0.78, 0.70, 0.92))
		# 第三行：本卦 / 动爻
		var ben_txt := str(e.get("ben", ""))
		var dong := str(e.get("dong", ""))
		var third := "本卦 " + ben_txt
		if dong != "":
			third += "  ·  动 " + dong
		third += "  ·  世在" + str(POS_NAME[clampi(int(e.get("shi", 1)) - 1, 0, 5)]) + "爻"
		draw_string(sans_font, Vector2(tx, y + 57.0), third, HORIZONTAL_ALIGNMENT_LEFT, -1, 10.5, Color(0.72, 0.63, 0.46, 0.90))
		if row < PAGE_ROWS - 1 and idx < _entries.size() - 1:
			_dashed_line(r.position.x + 18.0, r.end.x - 18.0, y + row_h - 2.0, Color(0.72, 0.59, 0.37, 0.18))
	# 翻页
	var pc := _page_count()
	if pc > 1:
		var py := r.end.y - 15.0
		_text_center(sans_font, "第 %d / %d 页" % [_page + 1, pc], r.position.x + r.size.x * 0.5, py, 10.5, Color(0.60, 0.56, 0.48, 0.9))
		var lcol := Color(0.82, 0.72, 0.54, 0.92) if _page > 0 else Color(0.45, 0.42, 0.37, 0.55)
		var rcol := Color(0.82, 0.72, 0.54, 0.92) if _page < pc - 1 else Color(0.45, 0.42, 0.37, 0.55)
		draw_string(sans_font, Vector2(r.position.x + 20.0, py), "‹ 上一页", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, lcol)
		var rw := sans_font.get_string_size("下一页 ›", HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		draw_string(sans_font, Vector2(r.end.x - 20.0 - rw, py), "下一页 ›", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, rcol)

# ---------- 解卦阅读面板 / 下载提示：绘制 ----------

func _draw_reading() -> void:
	var pr := _reading_panel_rect()
	draw_rect(Rect2(0, 0, W, H), Color(0.006, 0.008, 0.014, 0.80), true)
	_draw_glow(Vector2(W * 0.5, pr.position.y + 110.0), W * 0.58, Color(0.52, 0.39, 0.18, 0.12))
	_draw_round(pr, Color(0.030, 0.039, 0.064, 0.988), Color(0.78, 0.63, 0.38, 0.58), 4, 1)
	_corner_brackets(pr.grow(-6.0), Color(0.86, 0.72, 0.46, 0.45), 16.0)

	var x0 := pr.position.x + 28.0
	var e := _reading_entry
	var is_loading := _interp_state == "loading"

	# 顶部
	draw_string(sans_font, Vector2(x0, pr.position.y + 34.0), "玄 机 · 卦 签 解 读", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.70, 0.60, 0.43, 0.94))
	draw_string(serif_font, Vector2(x0, pr.position.y + 76.0), "解  卦", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(0.96, 0.88, 0.69, 1.0))
	draw_string(serif_font, Vector2(x0 + 96.0, pr.position.y + 74.0), "AI", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.66, 0.56, 0.40, 0.88))
	# 状态小字（关闭按钮左侧）
	var st_txt := ""
	var st_col := Color(0.62, 0.58, 0.50, 0.9)
	if is_loading:
		st_txt = "正在解卦"
		st_col = Color(0.93, 0.82, 0.58, 0.62 + 0.34 * sin(_loading_t * 3.2))
	elif _interp_state == "error":
		st_txt = "解卦未成"
		st_col = Color(0.90, 0.50, 0.40, 0.95)
	elif _interp_state == "done":
		st_txt = "已存本机"
	var cr := _reading_close_rect()
	if st_txt != "":
		var sw := sans_font.get_string_size(st_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
		draw_string(sans_font, Vector2(cr.position.x - 12.0 - sw, pr.position.y + 38.0), st_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, st_col)
	_draw_round(cr, Color(0.10, 0.12, 0.17, 0.78), Color(0.62, 0.52, 0.36, 0.58), 3, 1)
	_text_center(sans_font, "×", cr.position.x + cr.size.x * 0.5, cr.position.y + 25.0, 20, Color(0.88, 0.80, 0.64, 0.96))

	# 所问与卦名
	var q_text := _ellipsize(serif_font, "「%s」" % str(e.get("q", "")), 14, pr.size.x - 56.0)
	draw_string(serif_font, Vector2(x0, pr.position.y + 108.0), q_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.92, 0.88, 0.80, 0.96))
	var bian := str(e.get("bian", "无变卦"))
	var gua_meta := "本卦 " + str(e.get("ben", ""))
	if bian != "" and bian != "无变卦":
		gua_meta += "  →  " + bian
	else:
		gua_meta += "  ·  六爻皆静"
	gua_meta += "  ·  " + str(e.get("day", ""))
	draw_string(sans_font, Vector2(x0, pr.position.y + 132.0), _ellipsize(sans_font, gua_meta, 10.5, pr.size.x - 56.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 10.5, Color(0.65, 0.59, 0.47, 0.92))
	_dashed_line(x0, pr.end.x - 28.0, pr.position.y + 145.0, Color(0.72, 0.59, 0.37, 0.30))

	var vr := _reading_view_rect()
	var text := _reading_text
	if _interp_state == "error":
		_reading_max_scroll = 0.0
		var err_txt := _interp_error
		var err_lines := _wrap_lines(sans_font, err_txt, 15, vr.size.x - 30.0)
		var total_h := float(err_lines.size()) * 30.0
		var ey := vr.position.y + maxf(40.0, (vr.size.y - total_h) * 0.5 - 20.0)
		for ln in err_lines:
			_text_center(sans_font, str(ln), vr.position.x + vr.size.x * 0.5, ey + 28.0, 15, Color(0.94, 0.62, 0.50, 0.95))
			ey += 30.0
	elif text == "" and is_loading:
		_reading_max_scroll = 0.0
		var dots := "…".repeat(1 + int(_loading_t * 1.6) % 3)
		_text_center(serif_font, "正 在 解 卦" + dots, vr.position.x + vr.size.x * 0.5, vr.position.y + vr.size.y * 0.46, 22, Color(0.92, 0.82, 0.60, 0.95))
		_text_center(sans_font, "本机小模型正在读卦签，首次加载会稍慢，请稍候", vr.position.x + vr.size.x * 0.5, vr.position.y + vr.size.y * 0.46 + 40.0, 12, Color(0.60, 0.56, 0.48, 0.9))
	else:
		var shown := text
		if is_loading:
			shown += "▌"
		var fs := 17
		var line_h := 30.0
		var lines := _wrap_reading_lines(serif_font, shown, fs, vr.size.x - 18.0)
		var content_h := float(lines.size()) * line_h
		_reading_max_scroll = maxf(0.0, content_h - vr.size.y + 8.0)
		_reading_scroll = clampf(_reading_scroll, 0.0, _reading_max_scroll)
		if is_loading and _reading_follow:
			_reading_scroll = _reading_max_scroll
		var first := maxi(0, int(floor(_reading_scroll / line_h)))
		var last := mini(lines.size(), int(ceil((_reading_scroll + vr.size.y) / line_h)) + 1)
		for i in range(first, last):
			var baseline := vr.position.y + 20.0 + float(i) * line_h - _reading_scroll
			if baseline < vr.position.y + 4.0 or baseline > vr.end.y + 4.0:
				continue
			draw_string(serif_font, Vector2(vr.position.x, baseline), str(lines[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.91, 0.87, 0.78, 0.96))
		if _reading_max_scroll > 1.0:
			var track_x := pr.end.x - 16.0
			var track_y := vr.position.y + 4.0
			var track_h := vr.size.y - 16.0
			var thumb_h := maxf(36.0, track_h * vr.size.y / maxf(vr.size.y + _reading_max_scroll, 1.0))
			var ratio := _reading_scroll / maxf(_reading_max_scroll, 1.0)
			var thumb_y := track_y + (track_h - thumb_h) * ratio
			draw_line(Vector2(track_x, track_y), Vector2(track_x, track_y + track_h), Color(0.62, 0.53, 0.38, 0.20), 2.0, true)
			draw_line(Vector2(track_x, thumb_y), Vector2(track_x, thumb_y + thumb_h), Color(0.86, 0.72, 0.46, 0.72), 3.0, true)

	# 底部
	_dashed_line(x0, pr.end.x - 28.0, pr.end.y - 76.0, Color(0.72, 0.59, 0.37, 0.26))
	var foot_txt := "AI 结合卦签所作解读 · 仅供参玩，事在人为"
	var foot_col := Color(0.56, 0.53, 0.46, 0.88)
	if is_loading:
		foot_txt = "正在解卦…"
		foot_col = Color(0.86, 0.76, 0.55, 0.9)
	elif _interp_state == "error":
		foot_txt = "解卦未成，可再试一次"
		foot_col = Color(0.86, 0.52, 0.42, 0.9)
	draw_string(sans_font, Vector2(x0, pr.end.y - 32.0), foot_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10.5, foot_col)
	var rb := _reading_regen_rect()
	var can_press := not is_loading
	_draw_round(
		rb,
		Color(0.36, 0.105, 0.085, 0.94) if can_press else Color(0.10, 0.10, 0.11, 0.72),
		Color(0.86, 0.70, 0.42, 0.90) if can_press else Color(0.45, 0.40, 0.32, 0.50),
		3, 1
	)
	_text_center(serif_font, "解卦中…" if is_loading else "重新解卦", rb.position.x + rb.size.x * 0.5, rb.position.y + 27.0, 15, Color(0.97, 0.87, 0.66, 0.98) if can_press else Color(0.58, 0.53, 0.44, 0.82))

func _draw_dl_prompt() -> void:
	draw_rect(Rect2(0, 0, W, H), Color(0.004, 0.006, 0.012, 0.82), true)
	var g := _dl_prompt_geom()
	var pr: Rect2 = g["panel"]
	_draw_glow(pr.get_center(), pr.size.x * 0.65, Color(0.62, 0.48, 0.25, 0.12))
	_draw_round(pr, Color(0.030, 0.039, 0.064, 0.992), Color(0.78, 0.63, 0.38, 0.62), 4, 1)
	_corner_brackets(pr.grow(-6.0), Color(0.86, 0.72, 0.46, 0.48), 16.0)
	var cx := pr.position.x + pr.size.x * 0.5
	_text_center(sans_font, "解 卦 · 本 机 小 模 型", cx, pr.position.y + 38.0, 11, Color(0.70, 0.60, 0.43, 0.94))
	_text_center(serif_font, "需 要 下 载 模 型", cx, pr.position.y + 84.0, 24, Color(0.95, 0.86, 0.67, 0.98))
	var size_txt := LlmService.component_size_text()
	if size_txt == "":
		size_txt = "533 MB"
	var model_name := LlmService.component_model_name()
	if model_name == "":
		model_name = "Qwen3.5-0.8B"
	var body := "解卦由本机小模型 " + model_name + " 完成，模型还没有下载。\n\n需要先下载「宠物模块」（约 " + size_txt + "），只需下载一次，之后解卦与宠物对话都能离线使用；不下载不影响其他功能。"
	var bx := pr.position.x + 34.0
	var by := pr.position.y + 118.0
	var body_lines := _wrap_lines(sans_font, body, 14, pr.size.x - 68.0)
	for ln in body_lines:
		draw_string(sans_font, Vector2(bx, by), str(ln), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.86, 0.83, 0.76, 0.95))
		by += 25.0
	var go: Rect2 = g["go"]
	var cancel: Rect2 = g["cancel"]
	_draw_round(go, Color(0.36, 0.105, 0.085, 0.96), Color(0.88, 0.72, 0.44, 0.92), 3, 1)
	_text_center(serif_font, "去 下 载", go.position.x + go.size.x * 0.5, go.position.y + 29.0, 16, Color(0.98, 0.89, 0.69, 0.98))
	_draw_round(cancel, Color(0.08, 0.10, 0.14, 0.70), Color(0.55, 0.48, 0.35, 0.62), 3, 1)
	_text_center(sans_font, "暂 不 解 卦", cancel.position.x + cancel.size.x * 0.5, cancel.position.y + 28.0, 14, Color(0.82, 0.76, 0.64, 0.95))

func _draw_delete_prompt() -> void:
	draw_rect(Rect2(0, 0, W, H), Color(0.004, 0.006, 0.012, 0.82), true)
	var g := _delete_prompt_geom()
	var pr: Rect2 = g["panel"]
	_draw_glow(pr.get_center(), pr.size.x * 0.65, Color(0.62, 0.24, 0.16, 0.12))
	_draw_round(pr, Color(0.030, 0.039, 0.064, 0.992), Color(0.78, 0.63, 0.38, 0.62), 4, 1)
	_corner_brackets(pr.grow(-6.0), Color(0.86, 0.72, 0.46, 0.48), 16.0)
	var cx := pr.position.x + pr.size.x * 0.5
	var bx := pr.position.x + 34.0
	var max_w := pr.size.x - 68.0
	_text_center(sans_font, "验 卦 簿 · 删 除 卦 录", cx, pr.position.y + 38.0, 11, Color(0.70, 0.60, 0.43, 0.94))
	_text_center(serif_font, "删 去 这 一 卦 ？", cx, pr.position.y + 84.0, 24, Color(0.95, 0.86, 0.67, 0.98))
	var e: Dictionary = _entries[_selected] if (_selected >= 0 and _selected < _entries.size()) else {}
	var q_text := "「%s」" % str(e.get("q", ""))
	if q_text == "「」":
		q_text = "（未选中卦录）"
	var q_lines := _wrap_lines(serif_font, q_text, 15, max_w)
	if q_lines.size() > 2:
		q_lines = [q_lines[0], _ellipsize(serif_font, str(q_lines[1]) + "…", 15, max_w)]
	var qy := pr.position.y + 122.0
	for ln in q_lines:
		draw_string(serif_font, Vector2(bx, qy), str(ln), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.93, 0.88, 0.78, 0.96))
		qy += 26.0
	var meta_y := pr.position.y + 122.0 + 26.0 * float(q_lines.size()) + 14.0
	var ben_txt := str(e.get("ben", ""))
	var bian_name := str(e.get("bian", "无变卦"))
	var meta := "%s  ·  本卦 %s" % [str(e.get("time_text", "")), ben_txt]
	if bian_name != "" and bian_name != "无变卦":
		meta += " → " + bian_name
	draw_string(sans_font, Vector2(bx, meta_y), _ellipsize(sans_font, meta, 11, max_w), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.68, 0.61, 0.47, 0.94))
	var warn := "卦录删去后不可恢复，对应的解卦结果也会一并移除。"
	draw_string(sans_font, Vector2(bx, meta_y + 30.0), _ellipsize(sans_font, warn, 13, max_w), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.90, 0.62, 0.50, 0.96))
	var del: Rect2 = g["delete"]
	var cancel: Rect2 = g["cancel"]
	_draw_round(del, Color(0.42, 0.11, 0.085, 0.97), Color(0.92, 0.64, 0.46, 0.92), 3, 1)
	_text_center(serif_font, "删 除", del.position.x + del.size.x * 0.5, del.position.y + 29.0, 16, Color(0.99, 0.90, 0.76, 0.98))
	_draw_round(cancel, Color(0.08, 0.10, 0.14, 0.70), Color(0.55, 0.48, 0.35, 0.62), 3, 1)
	_text_center(sans_font, "保 留", cancel.position.x + cancel.size.x * 0.5, cancel.position.y + 28.0, 14, Color(0.82, 0.76, 0.64, 0.95))

func _draw_footer() -> void:
	var text := "传统民俗文化 · 仅供参玩，不作决断依据"
	_text_center(sans_font, text, W * 0.5, H - 18.0, 10, Color(0.46, 0.44, 0.40, 0.82))