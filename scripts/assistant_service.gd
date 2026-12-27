extends Node
## 全局 Assistant：单独保存 AI 最新一条有效回答，持久化到 user://assistant.json
## 其他功能可通过 AssistantService.get_latest_reply() / get_latest() 读取，或监听 reply_updated 信号

const PATH := "user://assistant.json"
const HISTORY_PATH := "user://chat_history.json"

signal reply_updated(reply: Dictionary)

var latest_text := ""
var latest_pet := ""
var latest_time := 0


func _ready() -> void:
	_load()


func has_reply() -> bool:
	return latest_text != ""


func get_latest_reply() -> String:
	return latest_text


func get_latest() -> Dictionary:
	return {
		"text": latest_text,
		"pet": latest_pet,
		"t": latest_time,
	}


## AI 给出完整有效回复后调用：覆盖最新回答并立即落盘
func set_latest_reply(text: String, pet_id: String = "") -> void:
	var t := text.strip_edges()
	if t == "":
		return
	latest_text = t
	latest_pet = pet_id
	latest_time = int(Time.get_unix_time_from_system())
	_save()
	reply_updated.emit(get_latest())


## 清空聊天记录时一起清掉
func clear() -> void:
	if latest_text == "" and latest_pet == "" and latest_time == 0:
		return
	latest_text = ""
	latest_pet = ""
	latest_time = 0
	_save()
	reply_updated.emit(get_latest())


func _load() -> void:
	latest_text = ""
	latest_pet = ""
	latest_time = 0
	if FileAccess.file_exists(PATH):
		var f := FileAccess.open(PATH, FileAccess.READ)
		if f != null:
			var data = JSON.parse_string(f.get_as_text())
			f.close()
			if typeof(data) == TYPE_DICTIONARY:
				latest_text = str(data.get("text", "")).strip_edges()
				latest_pet = str(data.get("pet", ""))
				latest_time = int(data.get("t", 0))
	# 老版本没有 assistant.json：从聊天记录里最后一条非空 AI 回复补进来
	if latest_text == "":
		_backfill_from_history()
		if latest_text != "":
			_save()


func _backfill_from_history() -> void:
	if not FileAccess.file_exists(HISTORY_PATH):
		return
	var f := FileAccess.open(HISTORY_PATH, FileAccess.READ)
	if f == null:
		return
	var data = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(data) != TYPE_DICTIONARY:
		return
	var arr = data.get("rounds", [])
	if typeof(arr) != TYPE_ARRAY:
		return
	for i in range(arr.size() - 1, -1, -1):
		var it = arr[i]
		if typeof(it) != TYPE_DICTIONARY:
			continue
		var a := str(it.get("a", "")).strip_edges()
		if a == "":
			continue
		latest_text = a
		latest_pet = str(it.get("pet", ""))
		latest_time = int(it.get("t", 0))
		return


func _save() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({
		"version": 1,
		"text": latest_text,
		"pet": latest_pet,
		"t": latest_time,
	}))
	f.close()