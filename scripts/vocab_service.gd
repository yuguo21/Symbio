extends Node
## 星词汇服务（Autoload：VocabService）
## 读取 data/vocab 下的 CEFR 词库，保存每个词库已掌握的单词（user://vocab_progress.json）
## 掌握完全部单词后解锁下一词库；已掌握的单词不会再出现在学习队列里
## 调试参数（只影响内存，不写盘）：--vocab-nosave、--vocab-seed:A1=12,A2=full

signal changed

const SAVE_PATH := "user://vocab_progress.json"
const VOCAB_DIR := "res://data/vocab/"
const GROUP_SIZE := 15

const LEVEL_DEFS := [
	{
		"id": "A1",
		"stage": "入门",
		"title": "A1 入门",
		"desc": "能理解和使用简单日常表达",
		"file": "A1_904.txt",
	},
	{
		"id": "A2",
		"stage": "初级",
		"title": "A2 初级",
		"desc": "能处理简单交流和基础信息",
		"file": "A2_872.txt",
	},
	{
		"id": "B1",
		"stage": "中级",
		"title": "B1 中级",
		"desc": "能应对常见场景，表达简单观点",
		"file": "B1_810.txt",
	},
	{
		"id": "B2",
		"stage": "中高级",
		"title": "B2 中高级",
		"desc": "能理解较复杂文本，进行较自然交流",
		"file": "B2_729.txt",
	},
]

## 词性后缀（Oxford 3000 文本可能带 n./v./adj./... 或拼写变体）
const POS_ATOM := "(?:n\\.|noun\\.|v\\.|adj\\.|adv\\.|prep\\.|pron\\.|conj\\.|det\\.|number|modal v\\.|exclam\\.|indefinite article|definite article|auxiliary (?:verb|v\\.)|linking (?:verb|v\\.)|infinitive marker)"

var levels: Array = []              # [{id, stage, title, desc, file, words, total}]
var mastered: Dictionary = {}       # level_id -> {key: true}
var cursors: Dictionary = {}        # level_id -> 当前/下一个单词下标
var _counts: Dictionary = {}        # level_id -> 已掌握数量缓存
var _can_save := true

var _line_re: RegEx
var _cont_re: RegEx
var _note_re: RegEx
var _homograph_re: RegEx

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a == "--vocab-nosave":
			_can_save = false
	_init_parsers()
	_load_levels()
	_load_progress()
	_apply_debug_seed()
	_recount_all()
	if "--vocab-debug" in args:
		for li in levels.size():
			var lv: Dictionary = levels[li]
			var arr: Array = lv["words"]
			var sample := ""
			if not arr.is_empty():
				var a: Dictionary = arr[0]
				var b: Dictionary = arr[arr.size() - 1]
				sample = "first=[%s|%s] last=[%s|%s|%s]" % [str(a["word"]), str(a["pos"]), str(b["word"]), str(b["pos"]), str(b["note"])]
			print("[vocab] %s total=%d mastered=%d %s" % [str(lv["id"]), int(lv["total"]), mastered_count(li), sample])

func _init_parsers() -> void:
	_line_re = RegEx.new()
	_line_re.compile("^(.*?)\\s+(" + POS_ATOM + "(?:\\s*[,/]\\s*" + POS_ATOM + ")*)\\s*[,/]?\\s*$")
	_cont_re = RegEx.new()
	_cont_re.compile("^(" + POS_ATOM + ")\\s*[,/]?\\s*$")
	_note_re = RegEx.new()
	_note_re.compile("\\s*\\(([^()]*)\\)\\s*$")
	_homograph_re = RegEx.new()
	_homograph_re.compile("^(.*?[A-Za-z])\\d+$")

func _load_levels() -> void:
	levels.clear()
	for def in LEVEL_DEFS:
		var lv: Dictionary = def.duplicate(true)
		lv["words"] = _parse_level(VOCAB_DIR + str(def["file"]))
		lv["total"] = (lv["words"] as Array).size()
		levels.append(lv)
		mastered[str(def["id"])] = {}
		cursors[str(def["id"])] = 0
		if int(lv["total"]) == 0:
			push_warning("[vocab] 词库为空：%s" % str(def["file"]))

func _parse_level(path: String) -> Array:
	var out: Array = []
	if not FileAccess.file_exists(path):
		push_warning("[vocab] 找不到词库文件：%s" % path)
		return out
	var text := FileAccess.get_file_as_string(path)
	var seen_keys: Dictionary = {}
	for raw_line in text.split("\n"):
		var line := raw_line.strip_edges()
		if line == "":
			continue
		if line.begins_with("Oxford") or line.begins_with("Source:"):
			continue
		# 个别词条在原始文本里把词性折到下一行（如 light n., / adj.；second det./ / number）
		# 把单独占一行的词性当成同词的另一个词条，这样总数与文件名里的单词数一致
		var cm := _cont_re.search(line)
		if cm != null:
			if not out.is_empty():
				var prev: Dictionary = out[out.size() - 1]
				out.append(_make_entry(str(prev["word"]), _normalize_pos(cm.get_string(1)), str(prev["note"]), line, out.size(), seen_keys))
			continue
		var m := _line_re.search(line)
		if m == null:
			push_warning("[vocab] 跳过无法解析的行：%s" % line)
			continue
		var raw_word := m.get_string(1).strip_edges()
		var pos := _normalize_pos(m.get_string(2))
		var note := ""
		var nm := _note_re.search(raw_word)
		if nm != null:
			note = nm.get_string(1).strip_edges()
			raw_word = raw_word.substr(0, nm.get_start()).strip_edges()
		var disp := raw_word
		var hm := _homograph_re.search(raw_word)
		if hm != null:
			disp = hm.get_string(1).strip_edges()
		out.append(_make_entry(disp, pos, note, line, out.size(), seen_keys))
	return out

func _make_entry(display: String, pos: String, note: String, raw: String, idx: int, seen_keys: Dictionary) -> Dictionary:
	var base := "%s|%s|%s" % [display.to_lower(), pos.to_lower(), note.to_lower()]
	var key := base
	var n := 2
	while seen_keys.has(key):
		key = "%s#%d" % [base, n]
		n += 1
	seen_keys[key] = true
	return {
		"word": display,
		"pos": pos,
		"note": note,
		"key": key,
		"raw": raw,
		"index": idx,
	}

func _normalize_pos(p: String) -> String:
	var s := p.strip_edges()
	var re := RegEx.new()
	re.compile("\\s*,\\s*")
	s = re.sub(s, ", ", true)
	re.compile("\\s*/\\s*")
	s = re.sub(s, "/", true)
	return s.strip_edges()

# ---------- 进度读写 ----------

func _load_progress() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(data) != TYPE_DICTIONARY:
		return
	var lvs = data.get("levels", {})
	if typeof(lvs) != TYPE_DICTIONARY:
		return
	for lv in levels:
		var id := str(lv["id"])
		var src = lvs.get(id, {})
		if typeof(src) != TYPE_DICTIONARY:
			continue
		var set_dict: Dictionary = {}
		var valid: Dictionary = {}
		for w in lv["words"]:
			valid[str(w["key"])] = true
		var arr = src.get("mastered", [])
		if typeof(arr) == TYPE_ARRAY:
			for k in arr:
				var ks := str(k)
				if valid.has(ks):
					set_dict[ks] = true
		mastered[id] = set_dict
		var c := int(src.get("cursor", 0))
		cursors[id] = clampi(c, 0, maxi(0, int(lv["total"]) - 1))

func _save_progress() -> void:
	if not _can_save:
		return
	var out := {"version": 1, "levels": {}}
	for lv in levels:
		var id := str(lv["id"])
		var arr: Array = []
		var set_dict: Dictionary = mastered.get(id, {})
		for w in lv["words"]:
			var k := str(w["key"])
			if set_dict.has(k):
				arr.append(k)
		out["levels"][id] = {
			"mastered": arr,
			"cursor": int(cursors.get(id, 0)),
		}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(out, "\t"))

func _apply_debug_seed() -> void:
	var seed_arg := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--vocab-seed:"):
			seed_arg = a.substr("--vocab-seed:".length())
	if seed_arg == "":
		return
	# 调试种子只在 --vocab-nosave 下生效，避免误写玩家存档
	if _can_save:
		return
	for part in seed_arg.split(","):
		var kv := part.split("=", true, 1)
		if kv.size() != 2:
			continue
		var id := kv[0].strip_edges().to_upper()
		var lv_idx := _level_index_by_id(id)
		if lv_idx < 0:
			continue
		var lv: Dictionary = levels[lv_idx]
		var words: Array = lv["words"]
		var count := -1
		var v := kv[1].strip_edges().to_lower()
		if v == "full" or v == "all":
			count = words.size()
		elif v.is_valid_int():
			count = clampi(int(v), 0, words.size())
		if count < 0:
			continue
		var set_dict: Dictionary = {}
		for i in count:
			set_dict[str(words[i]["key"])] = true
		mastered[id] = set_dict
		cursors[id] = 0 if count < words.size() else 0

# ---------- 查询 ----------

func _level_index_by_id(id: String) -> int:
	for i in levels.size():
		if str(levels[i]["id"]).to_upper() == id:
			return i
	return -1

func level_count() -> int:
	return levels.size()

func level_id(index: int) -> String:
	if index < 0 or index >= levels.size():
		return ""
	return str(levels[index]["id"])

func total_words(level_index: int) -> int:
	if level_index < 0 or level_index >= levels.size():
		return 0
	return int(levels[level_index]["total"])

func mastered_count(level_index: int) -> int:
	if level_index < 0 or level_index >= levels.size():
		return 0
	var id := str(levels[level_index]["id"])
	if _counts.has(id):
		return int(_counts[id])
	var n := _compute_count(levels[level_index])
	_counts[id] = n
	return n

func _compute_count(lv: Dictionary) -> int:
	var id := str(lv["id"])
	var set_dict: Dictionary = mastered.get(id, {})
	var n := 0
	for w in lv["words"]:
		if set_dict.has(str(w["key"])):
			n += 1
	return n

func _recount_all() -> void:
	_counts.clear()
	for lv in levels:
		_counts[str(lv["id"])] = _compute_count(lv)

func remaining_count(level_index: int) -> int:
	return maxi(0, total_words(level_index) - mastered_count(level_index))

func progress_ratio(level_index: int) -> float:
	var t := total_words(level_index)
	if t <= 0:
		return 0.0
	return clampf(float(mastered_count(level_index)) / float(t), 0.0, 1.0)

func total_all_words() -> int:
	var n := 0
	for i in levels.size():
		n += total_words(i)
	return n

func total_all_mastered() -> int:
	var n := 0
	for i in levels.size():
		n += mastered_count(i)
	return n

func is_complete(level_index: int) -> bool:
	var t := total_words(level_index)
	return t > 0 and mastered_count(level_index) >= t

## 只有第一个词库默认解锁；其余必须完全掌握上一等级
func is_unlocked(level_index: int) -> bool:
	if level_index < 0 or level_index >= levels.size():
		return false
	if level_index == 0:
		return true
	return is_complete(level_index - 1)

func is_mastered(level_index: int, word_key: String) -> bool:
	if level_index < 0 or level_index >= levels.size():
		return false
	var id := str(levels[level_index]["id"])
	var set_dict: Dictionary = mastered.get(id, {})
	return set_dict.has(word_key)

func get_word(level_index: int, word_index: int) -> Dictionary:
	if level_index < 0 or level_index >= levels.size():
		return {}
	var words: Array = levels[level_index]["words"]
	if word_index < 0 or word_index >= words.size():
		return {}
	return words[word_index]

func get_cursor(level_index: int) -> int:
	if level_index < 0 or level_index >= levels.size():
		return 0
	var id := str(levels[level_index]["id"])
	return int(cursors.get(id, 0))

func set_cursor(level_index: int, word_index: int, save := false) -> void:
	if level_index < 0 or level_index >= levels.size():
		return
	var id := str(levels[level_index]["id"])
	var t := total_words(level_index)
	var c := clampi(word_index, 0, maxi(0, t - 1))
	if int(cursors.get(id, 0)) == c:
		return
	cursors[id] = c
	if save:
		_save_progress()

# ---------- 分组（每组 15 个单词，进度只看当前组） ----------

func group_count(level_index: int) -> int:
	var t := total_words(level_index)
	if t <= 0:
		return 0
	return int(ceil(float(t) / float(GROUP_SIZE)))

func group_of_word(level_index: int, word_index: int) -> int:
	var gc := group_count(level_index)
	if gc <= 0:
		return 0
	return clampi(word_index / GROUP_SIZE, 0, gc - 1)

## 返回 [start, end) 下标范围
func group_range(level_index: int, group: int) -> Vector2i:
	var t := total_words(level_index)
	if t <= 0:
		return Vector2i(0, 0)
	var g := clampi(group, 0, maxi(0, group_count(level_index) - 1))
	var s := g * GROUP_SIZE
	var e := mini(t, s + GROUP_SIZE)
	return Vector2i(s, e)

func group_total(level_index: int, group: int) -> int:
	var r := group_range(level_index, group)
	return maxi(0, r.y - r.x)

func group_mastered_count(level_index: int, group: int) -> int:
	var r := group_range(level_index, group)
	if r.y <= r.x or level_index < 0 or level_index >= levels.size():
		return 0
	var id := str(levels[level_index]["id"])
	var set_dict: Dictionary = mastered.get(id, {})
	var words: Array = levels[level_index]["words"]
	var n := 0
	for i in range(r.x, r.y):
		if set_dict.has(str(words[i]["key"])):
			n += 1
	return n

func group_progress_ratio(level_index: int, group: int) -> float:
	var total := group_total(level_index, group)
	if total <= 0:
		return 0.0
	return clampf(float(group_mastered_count(level_index, group)) / float(total), 0.0, 1.0)

func is_group_complete(level_index: int, group: int) -> bool:
	var total := group_total(level_index, group)
	return total > 0 and group_mastered_count(level_index, group) >= total

## 在指定组内从 start 开始环形找未掌握词（只在本组内找）
func find_unmastered_in_group(level_index: int, group: int, start: int, include_start := true) -> int:
	var r := group_range(level_index, group)
	var n := r.y - r.x
	if n <= 0:
		return -1
	var s := clampi(start, r.x, r.y - 1) - r.x
	var begin := 0 if include_start else 1
	for off in range(begin, n + begin):
		var idx := r.x + posmod(s + off, n)
		var w := get_word(level_index, idx)
		if w.is_empty():
			continue
		if not is_mastered(level_index, str(w["key"])):
			return idx
	return -1

## 从 group 的下一组开始环形找下一个还有未掌握词的组，返回该组第一个未掌握词
func find_next_group_word(level_index: int, group: int) -> int:
	var gc := group_count(level_index)
	if gc <= 0:
		return -1
	var g := clampi(group, 0, gc - 1)
	for step in range(1, gc + 1):
		var gg := (g + step) % gc
		var r := group_range(level_index, gg)
		var idx := find_unmastered_in_group(level_index, gg, r.x, true)
		if idx >= 0:
			return idx
	return -1

## 从 start 开始环形找一个未掌握的单词；include_start=true 时先看 start 本身
func find_unmastered(level_index: int, start: int, include_start := true) -> int:
	var t := total_words(level_index)
	if t <= 0:
		return -1
	var s := posmod(start, t)
	var begin := 0 if include_start else 1
	for off in range(begin, t + begin):
		var idx := posmod(s + off, t)
		var w := get_word(level_index, idx)
		if w.is_empty():
			continue
		if not is_mastered(level_index, str(w["key"])):
			return idx
	return -1

## 让当前下标落在当前组（或下一个未完成组）的未掌握词上；如果没有剩余返回 -1
func ensure_cursor_word(level_index: int) -> int:
	if level_index < 0 or level_index >= levels.size():
		return -1
	if remaining_count(level_index) <= 0:
		return -1
	var total := total_words(level_index)
	var c := clampi(get_cursor(level_index), 0, maxi(0, total - 1))
	var g := group_of_word(level_index, c)
	var nxt := find_unmastered_in_group(level_index, g, c, true)
	if nxt < 0:
		nxt = find_next_group_word(level_index, g)
	if nxt >= 0 and nxt != get_cursor(level_index):
		set_cursor(level_index, nxt, true)
	return nxt

## 标记记住：写入已掌握单词库并立即落盘
func mark_mastered(level_index: int, word_key: String) -> bool:
	if level_index < 0 or level_index >= levels.size() or word_key == "":
		return false
	var id := str(levels[level_index]["id"])
	var set_dict: Dictionary = mastered.get(id, {})
	if set_dict.has(word_key):
		return false
	set_dict[word_key] = true
	mastered[id] = set_dict
	_counts[id] = int(_counts.get(id, 0)) + 1
	_save_progress()
	changed.emit()
	return true

## 当前词答“没记住”：留在当前组的未掌握池里，移到本组下一个未掌握词并记住位置
func advance_after_miss(level_index: int, current_index: int) -> int:
	var t := total_words(level_index)
	if t <= 0:
		return -1
	var g := group_of_word(level_index, current_index)
	var nxt := find_unmastered_in_group(level_index, g, current_index, false)
	if nxt < 0:
		nxt = find_unmastered_in_group(level_index, g, current_index, true)
	if nxt >= 0:
		set_cursor(level_index, nxt, true)
	return nxt

## 当前词答“记住了”后取下一个未掌握词（先本组，后下一组；返回 -1 表示全部掌握）
func advance_after_mastered(level_index: int, current_index: int) -> int:
	var t := total_words(level_index)
	if t <= 0:
		return -1
	var g := group_of_word(level_index, current_index)
	var nxt := find_unmastered_in_group(level_index, g, current_index, false)
	if nxt < 0:
		nxt = find_next_group_word(level_index, g)
	if nxt >= 0:
		set_cursor(level_index, nxt, true)
	return nxt