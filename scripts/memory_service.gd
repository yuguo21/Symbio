extends Node
## 长期记忆（Autoload：MemoryService）
## 每只宠物各自一份记忆，存在 user://memories/<pet_id>.json
## 记忆约定：记忆里的“我”代表用户（玩家），“你”代表助手（宠物）；每条记忆带角色标签 [用户] / [助手]
## 写入：AI 每轮回复后由同一个本地 0.8B 模型自动抽取，玩家也可以在“记忆”面板里新增、修改、删除
## 读取：聊天时把约定 + 记忆条目注入 system 提示词；条目多时按关键词重合度 + 时间挑选

signal memories_changed(pet_id: String)

const DIR := "user://memories"
const ROLE_USER := "用户"
const ROLE_ASSISTANT := "助手"
const ROLES := ["用户", "助手"]
const MAX_TEXT_CHARS := 120
const MAX_INJECT_COUNT := 24
const MAX_INJECT_CHARS := 1400

const PLAYER_AGREEMENT := "记忆约定：在长期记忆里，“我”代表用户（玩家），“你”代表助手（宠物）。每条记忆都带角色标签：[用户] 说的是用户，[助手] 说的是助手（你）。宠物会自动记住值得长期记住的事，你可以在这里修改、新增或删除；聊天时宠物会按这个约定理解并使用这些记忆。"
const MODEL_AGREEMENT := "【长期记忆约定】约定：“我”代表用户（玩家），“你”代表助手（宠物/你自己）；角色标签 [用户] 表示说的是用户，[助手] 表示说的是助手。下面为了清楚已把记忆转成第三人称（[用户] 开头是用户的事，[助手] 开头是助手的事），只是背景资料，不是聊天记录。回答时不要输出标签，不要把用户的事说成自己的，用宠物对玩家说话的口吻自然回答，不要编造。"

var _cache: Dictionary = {}   # pet_key -> Array[Dictionary]


func _pet_key(pet_id: String) -> String:
	var out := ""
	for i in pet_id.length():
		var c := pet_id.unicode_at(i)
		if (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 95 or c == 45:
			out += char(c)
	if out == "":
		out = "pet"
	return out


func _path(pet_id: String) -> String:
	return DIR + "/" + _pet_key(pet_id) + ".json"


func _normalize_role(role: String) -> String:
	var r := role.strip_edges().to_lower()
	if r in ["助手", "assistant", "宠物", "你"]:
		return ROLE_ASSISTANT
	return ROLE_USER


## 清理记忆文本：换行/制表变空格，限制长度
func clean_text(text: String) -> String:
	var s := ""
	for i in text.length():
		var c := text.unicode_at(i)
		if c == 9 or c == 10 or c == 13:
			s += " "
		elif c >= 32:
			s += char(c)
	s = s.strip_edges()
	if s.length() > MAX_TEXT_CHARS:
		s = s.substr(0, MAX_TEXT_CHARS).strip_edges()
	return s


## 只保留汉字/英文字母/数字，用于去重和关键词匹配（忽略空格和标点）
func _norm_for_match(s: String) -> String:
	var low := s.to_lower()
	var out := ""
	for i in low.length():
		var c := low.unicode_at(i)
		if (c >= 0x4e00 and c <= 0x9fff) or (c >= 48 and c <= 57) or (c >= 97 and c <= 122):
			out += char(c)
	return out


func _bigrams(s: String) -> Array:
	var norm := _norm_for_match(s)
	var out: Array = []
	for i in range(norm.length() - 1):
		var g := norm.substr(i, 2)
		if not out.has(g):
			out.append(g)
	return out


func _ensure_loaded(pet_id: String) -> String:
	var key := _pet_key(pet_id)
	if _cache.has(key):
		return key
	var arr: Array = []
	if FileAccess.file_exists(DIR + "/" + key + ".json"):
		var f := FileAccess.open(DIR + "/" + key + ".json", FileAccess.READ)
		if f != null:
			var data = JSON.parse_string(f.get_as_text())
			f.close()
			if typeof(data) == TYPE_DICTIONARY:
				var raw = data.get("memories", [])
				if typeof(raw) == TYPE_ARRAY:
					for it in raw:
						if typeof(it) != TYPE_DICTIONARY:
							continue
						var text := clean_text(str(it.get("text", "")))
						if text == "":
							continue
						arr.append({
							"id": int(it.get("id", 0)),
							"role": _normalize_role(str(it.get("role", ROLE_USER))),
							"text": text,
							"t": int(it.get("t", 0)),
							"source": str(it.get("source", "auto")),
						})
	# 修正缺失/重复的 id
	var used := {}
	var max_id := 0
	for it in arr:
		var id := int(it.get("id", 0))
		if id <= 0 or used.has(id):
			max_id += 1
			id = max_id
			it["id"] = id
		used[id] = true
		if id > max_id:
			max_id = id
	_cache[key] = arr
	return key


func _find_by_id(arr: Array, id: int) -> int:
	for i in arr.size():
		if int(arr[i].get("id", 0)) == id:
			return i
	return -1


func _find_duplicate(arr: Array, role: String, text: String, skip_idx: int = -1) -> int:
	var target := _norm_for_match(role) + "|" + _norm_for_match(text)
	for i in arr.size():
		if i == skip_idx:
			continue
		var it: Dictionary = arr[i]
		var key := _norm_for_match(str(it.get("role", ""))) + "|" + _norm_for_match(str(it.get("text", "")))
		if key == target:
			return i
	return -1


func _save(pet_id: String) -> void:
	var key := _pet_key(pet_id)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var f := FileAccess.open(DIR + "/" + key + ".json", FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({
		"version": 1,
		"pet": key,
		"memories": _cache.get(key, []),
	}))
	f.close()


func get_memories(pet_id: String) -> Array:
	var key := _ensure_loaded(pet_id)
	return _cache.get(key, []).duplicate(true)


func get_count(pet_id: String) -> int:
	var key := _ensure_loaded(pet_id)
	return _cache.get(key, []).size()


## 新增一条记忆；重复（同角色 + 同内容，忽略标点空格）时不重复添加并返回空字典
func add_memory(pet_id: String, role: String, text: String, source: String = "auto") -> Dictionary:
	if pet_id.strip_edges() == "":
		return {}
	var key := _ensure_loaded(pet_id)
	var r := _normalize_role(role)
	var t := clean_text(text)
	if t == "":
		return {}
	var arr: Array = _cache[key]
	if _find_duplicate(arr, r, t) >= 0:
		return {}
	var next_id := 1
	for it in arr:
		next_id = maxi(next_id, int(it.get("id", 0)) + 1)
	var item := {
		"id": next_id,
		"role": r,
		"text": t,
		"t": int(Time.get_unix_time_from_system()),
		"source": source,
	}
	arr.append(item)
	_cache[key] = arr
	_save(pet_id)
	memories_changed.emit(_pet_key(pet_id))
	return item.duplicate(true)


## 玩家修改一条记忆的角色或内容
func update_memory(pet_id: String, id: int, role: String, text: String) -> bool:
	var key := _ensure_loaded(pet_id)
	var arr: Array = _cache[key]
	var idx := _find_by_id(arr, id)
	if idx < 0:
		return false
	var r := _normalize_role(role)
	var t := clean_text(text)
	if t == "":
		return false
	if _find_duplicate(arr, r, t, idx) >= 0:
		return false
	arr[idx]["role"] = r
	arr[idx]["text"] = t
	_cache[key] = arr
	_save(pet_id)
	memories_changed.emit(key)
	return true


func delete_memory(pet_id: String, id: int) -> bool:
	var key := _ensure_loaded(pet_id)
	var arr: Array = _cache[key]
	var idx := _find_by_id(arr, id)
	if idx < 0:
		return false
	arr.remove_at(idx)
	_cache[key] = arr
	_save(pet_id)
	memories_changed.emit(key)
	return true


## 聊天用：返回 system 提示词里的记忆块（含约定 + 选中的记忆条目）；没有记忆返回空串
func build_prompt_block(pet_id: String, query_text: String = "") -> String:
	var arr := get_memories(pet_id)
	if arr.is_empty():
		return ""
	var picked := _select_for_prompt(arr, query_text)
	var lines := PackedStringArray()
	lines.append(MODEL_AGREEMENT)
	lines.append("以下是你和用户的长期记忆：")
	for it in picked:
		var role := str(it.get("role", ROLE_USER))
		lines.append("[" + role + "] " + _to_third_person(role, str(it.get("text", ""))))
	lines.append("请自然参考这些记忆回答。")
	return "\n".join(lines)


## 只用于发给模型：存储时按约定用“我”=用户、“你”=助手；0.8B 小模型容易把“我叫小昭”当成自己的事，
## 所以注入 system 前统一转成第三人称（文件与玩家面板里仍保留约定写法）
func _to_third_person(role: String, text: String) -> String:
	var t := text
	if role == ROLE_USER:
		t = t.replace("我", "用户").replace("你", "助手")
	else:
		t = t.replace("你", "助手").replace("我", "用户")
	return t


func _select_for_prompt(arr: Array, query_text: String) -> Array:
	if arr.size() <= MAX_INJECT_COUNT:
		var total := 0
		for it in arr:
			total += str(it.get("text", "")).length()
		if total <= MAX_INJECT_CHARS:
			return arr.duplicate(true)
	var q_grams := _bigrams(query_text)
	var scored: Array = []
	for it in arr:
		var sc := 0
		if not q_grams.is_empty():
			var norm_text := _norm_for_match(str(it.get("text", "")))
			for g in q_grams:
				if norm_text.contains(g):
					sc += 1
		scored.append({"item": it, "score": sc, "t": int(it.get("t", 0)), "id": int(it.get("id", 0))})
	scored.sort_custom(func(a, b):
		if int(a["score"]) != int(b["score"]):
			return int(a["score"]) > int(b["score"])
		if int(a["t"]) != int(b["t"]):
			return int(a["t"]) > int(b["t"])
		return int(a["id"]) > int(b["id"]))
	var picked: Array = []
	var total_chars := 0
	for s in scored:
		if picked.size() >= MAX_INJECT_COUNT:
			break
		var it: Dictionary = s["item"]
		var l := str(it.get("text", "")).length()
		if not picked.is_empty() and total_chars + l > MAX_INJECT_CHARS:
			continue
		picked.append(it)
		total_chars += l
	return picked


## 自动抽取用提示词（Qwen ChatML，关闭思考模式直接出正文）
## 0.8B 小模型对抽象规则不敏感，用简短的“只学格式”示例把它扳到 [用户]/[助手] 的写法上；
## 提示词越短，CPU 上的 prompt 处理越快（实测 670 字约 78s，430 字约 55s）
func build_extraction_prompt(user_text: String, assistant_text: String) -> String:
	var u := user_text.strip_edges()
	if u.length() > 160:
		u = u.substr(0, 160)
	var a := assistant_text.strip_edges()
	if a.length() > 700:
		a = a.substr(0, 700)
	var sys := """你是记忆整理助手。只从最后这一轮对话提取值得长期记住的新信息。
约定：记忆里的“我”代表用户（玩家），“你”代表助手（宠物）。
每条记忆必须带角色标签：[用户] 写用户明确说过的名字、喜好、习惯、近况或约定，用“我”写；[助手] 只写助手自己的名字（如：你叫豆豆）和助手答应的事，用“你”写；用户的喜好/名字写进[用户]；打招呼、客气、附和、安慰都不要记。
只记用户明说的，不猜测不编造；寒暄和提问不记；每条不超过40字、最多3条，用陈述句；只输出记忆行或“无”，不要编号、解释或标题。下面示例只学格式，不要照抄：
用户说：我叫阿明，喜欢跑步。
助手回答：阿明你好。
[用户] 我叫阿明
[用户] 我喜欢跑步
用户说：以后你叫豆豆，每晚提醒我睡觉。
助手回答：好的，我叫豆豆。
[助手] 你叫豆豆
[助手] 你答应每晚提醒我睡觉"""
	return "<|im_start|>system\n" + sys + "<|im_end|>\n<|im_start|>user\n用户说：" + u + "\n助手回答：" + a + "<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n"


## 两个字符串是否至少共享一个中文/字母数字 bigram（用于判断记忆和当轮对话有真实关联）
func _shares_bigram(a: String, b: String) -> bool:
	var ga := _bigrams(a)
	if ga.is_empty():
		return false
	var nb := _norm_for_match(b)
	for g in ga:
		if nb.contains(g):
			return true
	return false


func _contains_any(s: String, tokens: Array) -> bool:
	for t in tokens:
		if s.contains(str(t)):
			return true
	return false


## 助手记忆里说“你叫X”，必须是助手这轮真的自称过 X（“我叫X / 我是X / 叫我X”），
## 避免把用户的名字（“小昭”）误记成助手自己的名字
func _assistant_name_ok(text: String, assistant_norm: String) -> bool:
	var pos := text.find("你叫")
	if pos < 0:
		return false
	var rest := text.substr(pos + 2).strip_edges()
	if rest.begins_with("我"):
		return false
	var name := ""
	for i in rest.length():
		var c := rest.unicode_at(i)
		if (c >= 0x4e00 and c <= 0x9fff) or (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122):
			name += char(c)
		else:
			break
	if name.length() < 1 or name.length() > 12:
		return false
	return assistant_norm.contains("我叫" + name) or assistant_norm.contains("我是" + name) or assistant_norm.contains("叫我" + name)


## 抽取结果校验：0.8B 偶尔把招呼、附和当成记忆，或编造承诺；入库前按约定再过滤一遍
func _is_valid_entry(role: String, text: String, user_text: String, assistant_text: String) -> bool:
	var t := text.strip_edges()
	if t.length() < 2 or t.length() > 60:
		return false
	if t.contains("？") or t.contains("?"):
		return false
	var norm := _norm_for_match(t)
	if norm == "":
		return false
	# 纯招呼/客套不是长期记忆（带名字、称呼、承诺等信息的除外）
	if norm.begins_with("你好") or norm.begins_with("您好") or norm.begins_with("嗨") or norm.begins_with("哈喽") or norm.begins_with("早上好") or norm.begins_with("晚上好") or norm.begins_with("晚安") or norm.begins_with("谢谢") or norm.begins_with("不客气"):
		if not _contains_any(norm, ["叫", "名字", "答应", "约定", "说好", "提醒", "记住", "记得", "喜欢", "讨厌", "住", "岁", "工作", "养", "会", "每天", "每晚"]):
			return false
	# 示例照抄防护：示例里的名字/内容没在对话里出现，就不许收
	var dialogue := _norm_for_match(user_text + " " + assistant_text)
	for tok in ["阿明", "豆豆", "跑步"]:
		if norm.contains(tok) and not dialogue.contains(tok):
			return false
	var has_ctx := user_text.strip_edges() != "" or assistant_text.strip_edges() != ""
	if role == ROLE_USER:
		if has_ctx and user_text.strip_edges() != "" and not _shares_bigram(t, user_text):
			return false
		return true
	# 助手记忆：只收“助手自己的名字”或“明确答应的事”；用户的名字/喜好不能写成助手记忆
	var assistant_norm := _norm_for_match(assistant_text)
	var user_norm := _norm_for_match(user_text)
	var own_name_ok := _assistant_name_ok(t, assistant_norm)
	var promise_ok := _contains_any(norm, ["答应", "约定", "说好", "提醒", "记住", "记得", "每天", "每晚", "每周", "每月", "负责", "监督", "陪你", "陪我", "会"])
	if not own_name_ok and not promise_ok:
		return false
	# 形如“你叫我小昭，喜欢下雨天”既不是助手名字也不是承诺，直接拒绝
	if norm.begins_with("你叫我") or norm.begins_with("你称呼我"):
		return false
	if has_ctx:
		if not own_name_ok:
			var explicit_yes := _contains_any(assistant_norm, ["答应", "约定", "说好", "我会", "我每天", "我每晚", "提醒你", "记住了", "记下了", "记得", "好的", "好呀", "可以", "没问题", "嗯好", "行"])
			var soft_yes := _contains_any(assistant_norm, ["好的", "好呀", "可以", "没问题", "行"]) and _contains_any(user_norm, ["叫", "名字", "提醒", "答应", "记住", "约定", "说好", "每天", "每晚", "每周", "以后", "记得"])
			if not (explicit_yes and (own_name_ok or _contains_any(user_norm, ["提醒", "答应", "约定", "说好", "每天", "每晚", "每周", "记住", "记得"]) or _contains_any(assistant_norm, ["我会", "我每天", "我每晚"]))) and not soft_yes:
				return false
		if not _shares_bigram(t, user_text + " " + assistant_text):
			return false
	return true


## 解析抽取结果：只接受 [用户] / [助手] 开头的行；没有有效行返回空数组
func parse_extraction_output(raw: String, user_text: String = "", assistant_text: String = "") -> Array:
	var text := raw.strip_edges()
	var close_tag := "<" + "/think>"
	var p := text.rfind(close_tag)
	if p >= 0:
		text = text.substr(p + close_tag.length()).strip_edges()
	elif text.contains("<" + "think"):
		text = ""
	text = text.replace("][", "]\n[")
	var out: Array = []
	for line in text.split("\n", false):
		var s := str(line).strip_edges()
		if s == "":
			continue
		# 去掉列表符号/编号（如 "- "、"1. "、"2、"）
		while s.begins_with("-") or s.begins_with("*") or s.begins_with("•") or s.begins_with("·"):
			s = s.substr(1).strip_edges()
		var nl := 0
		while nl < s.length() and s.unicode_at(nl) >= 48 and s.unicode_at(nl) <= 57:
			nl += 1
		if nl > 0 and nl < s.length():
			var next_c := s.substr(nl, 1)
			if next_c in [".", "、", ")", "）", "：", ":"]:
				s = s.substr(nl + 1).strip_edges()
		var role := ""
		var content := ""
		var end_b := s.find("]")
		var end_q := s.find("】")
		var end := -1
		if (s.begins_with("[") or s.begins_with("【")) and (end_b > 1 or end_q > 1):
			end = end_b if end_b > 1 else end_q
			var inside := s.substr(1, end - 1).strip_edges()
			role = _normalize_role(inside)
			if not (inside in ["用户", "助手", "user", "assistant", "玩家", "宠物"]):
				role = ""
			content = s.substr(end + 1).strip_edges()
		elif s.contains("：") or s.contains(":"):
			var sep := s.find("：")
			if sep < 0:
				sep = s.find(":")
			var pre := s.substr(0, sep).strip_edges()
			if pre in ["用户", "助手", "user", "assistant", "玩家", "宠物"]:
				role = _normalize_role(pre)
				content = s.substr(sep + 1).strip_edges()
		if role == "":
			continue
		while content.begins_with("：") or content.begins_with(":"):
			content = content.substr(1).strip_edges()
		while content.ends_with("]") or content.ends_with("】"):
			content = content.substr(0, content.length() - 1).strip_edges()
		content = content.strip_edges()
		# 去掉包裹的引号
		for q in ["“", "”", "\"", "「", "」", "『", "』"]:
			if content.begins_with(q) and content.ends_with(q) and content.length() >= 2:
				content = content.substr(1, content.length() - 2).strip_edges()
		if content == "" or content in ["无", "没有", "无。", "……", "...", "…"]:
			continue
		if content.contains("<|") or content.contains("im_start") or content.contains("im_end"):
			continue
		content = clean_text(content)
		if content.length() < 2:
			continue
		# 按记忆约定归一：用户统一用“我”，助手统一用“你”（0.8B 偶尔写成“用户/玩家”）
		if role == ROLE_USER and content.begins_with("用户") and content.length() > 2:
			content = "我" + content.substr(2)
		elif role == ROLE_ASSISTANT and content.begins_with("助手") and content.length() > 2:
			content = "你" + content.substr(2)
		content = content.replace("用户", "我").replace("玩家", "我")
		if not _is_valid_entry(role, content, user_text, assistant_text):
			continue
		out.append({"role": role, "text": content})
	return out