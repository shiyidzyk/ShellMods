extends Node
# ============================================================
# ModCore v1.2.0
# SPDX-License-Identifier: GPL-3.0-only
#
# 唯一 autoload 入口：override.cfg 里只写这一行。
# 职责：
#   1. 建立 API（api.gd）
#   2. 扫描 mods/*/mod.json，逐个加载，单个失败不影响其它
#   3. 热键登记与冲突检测
#   4. 统一日志（modcore.log）与本次会话快照（last_session.json）
# ============================================================

const CORE_VERSION := "1.2.0"
const API_VERSION := 1

var base_dir := ""
var api = null

var mods_dir := ""
var enabled := {}
var loaded: Array = []      # [{id, name, version, node}]
var failed: Array = []      # [{id, reason}]
var hotkeys := {}           # keycode -> [owner ids]

var _log_path := ""
var _mods_cfg_path := ""
var _pending := {}          # 只差能力未就绪的 mod：id -> {id,name,version,entry,dir,requires}
var _retry_cd := 0.0
var _saw_api := false
var _feat_sig := ""         # 上次写入快照时的能力状态，用于只在变化时写盘


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(true)
	base_dir = _resolve_base_dir()
	_log_path = base_dir.path_join("modcore.log")
	_mods_cfg_path = base_dir.path_join("mods.json")
	mods_dir = base_dir.path_join("mods")

	log_line("core v%s | godot %s" % [CORE_VERSION, str(Engine.get_version_info().get("string", "?")).replace("\n", " ")])

	_load_enabled()
	_build_api()
	_load_mods()
	_write_session()
	log_line("ready: %d loaded, %d failed | keys=%s" % [loaded.size(), failed.size(), str(hotkeys.keys())])


func _resolve_base_dir() -> String:
	var sc = get_script()
	if sc != null:
		var p := str(sc.resource_path)
		if p != "":
			var d := p.get_base_dir()
			if d != "" and not d.begins_with("res://") and not d.begins_with("user://"):
				return d
	return OS.get_executable_path().get_base_dir().path_join("_shellmods")


# ============================================================
# 日志
# ============================================================
func log_line(msg: String) -> void:
	print("[ModCore] ", msg)
	if _log_path == "":
		return
	var f = FileAccess.open(_log_path, FileAccess.READ_WRITE)
	if f == null:
		f = FileAccess.open(_log_path, FileAccess.WRITE)
	if f == null:
		return
	f.seek_end()
	f.store_line("%s | %s" % [Time.get_time_string_from_system(), msg])
	f.close()


func mod_log(mod_id: String, msg: String) -> void:
	log_line("[%s] %s" % [mod_id, msg])


# ============================================================
# 配置
# ============================================================
func _load_enabled() -> void:
	var f = FileAccess.open(_mods_cfg_path, FileAccess.READ)
	if f == null:
		enabled = {}
		return
	var txt := f.get_as_text()
	f.close()
	var data = JSON.parse_string(txt)
	if data is Dictionary and data.get("mods") is Dictionary:
		enabled = data["mods"]
	else:
		enabled = {}


func save_enabled() -> void:
	var data := {"api_version": API_VERSION, "mods": enabled}
	var f = FileAccess.open(_mods_cfg_path, FileAccess.WRITE)
	if f == null:
		log_line("ERROR cannot write mods.json")
		return
	f.store_string(JSON.stringify(data, "\t"))
	f.close()


func is_enabled(id: String, dflt: bool) -> bool:
	if enabled.has(id):
		return bool(enabled[id])
	return dflt


func set_enabled(id: String, on: bool) -> void:
	enabled[id] = on
	save_enabled()


# ============================================================
# API
# ============================================================
func _build_api() -> void:
	var path := base_dir.path_join("api.gd")
	if not FileAccess.file_exists(path):
		log_line("ERROR api.gd missing")
		return
	var script = load(path)
	if script == null:
		log_line("ERROR api.gd failed to load")
		return
	api = script.new()
	if api == null:
		log_line("ERROR api.gd instantiate failed")
		return
	api.name = "Api"
	api.core = self
	add_child(api)
	log_line("api v%d ready" % API_VERSION)


# ============================================================
# Mod 加载
# ============================================================
func _read_json(path: String):
	var f = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var txt := f.get_as_text()
	f.close()
	return JSON.parse_string(txt)


func _list_dirs(path: String) -> Array:
	var out := []
	var da = DirAccess.open(path)
	if da == null:
		return out
	da.list_dir_begin()
	var n := da.get_next()
	while n != "":
		if da.current_is_dir() and not n.begins_with("."):
			out.append(n)
		n = da.get_next()
	da.list_dir_end()
	out.sort()
	return out


func _load_mods() -> void:
	for d in _list_dirs(mods_dir):
		var dir := mods_dir.path_join(str(d))
		var meta = _read_json(dir.path_join("mod.json"))
		if meta == null or not (meta is Dictionary):
			failed.append({"id": str(d), "reason": "mod.json missing or invalid"})
			log_line("skip %s: no mod.json" % d)
			continue

		var id := str(meta.get("id", d))
		var name := str(meta.get("name", id))
		var ver := str(meta.get("version", "?"))
		var av := int(meta.get("api_version", 0))
		var entry := str(meta.get("entry", ""))
		var dflt := bool(meta.get("default_enabled", true))
		var requires: Array = meta.get("requires", [])

		if not is_enabled(id, dflt):
			log_line("skip %s: disabled by mods.json" % id)
			continue
		if av != API_VERSION:
			failed.append({"id": id, "reason": "api_version %d != %d" % [av, API_VERSION]})
			log_line("skip %s: api_version mismatch (%d)" % [id, av])
			continue
		if entry == "":
			failed.append({"id": id, "reason": "entry missing"})
			continue

		var epath := dir.path_join(entry)
		if not FileAccess.file_exists(epath):
			failed.append({"id": id, "reason": "entry not found: " + entry})
			log_line("skip %s: entry missing" % id)
			continue

		var miss := _missing_features(requires)
		if miss.size() > 0:
			failed.append({"id": id, "reason": "missing features: " + ", ".join(miss)})
			_pending[id] = {"id": id, "name": name, "version": ver, "dir": dir, "entry": entry, "requires": requires}
			log_line("skip %s: missing features %s (will retry when api is live)" % [id, str(miss)])
			continue

		var script = load(epath)
		if script == null:
			failed.append({"id": id, "reason": "script load failed"})
			log_line("skip %s: script load failed" % id)
			continue

		var inst = script.new()
		if inst == null:
			failed.append({"id": id, "reason": "instantiate failed"})
			log_line("skip %s: instantiate failed" % id)
			continue

		inst.name = "mod_" + id
		if inst.get("MOD_ID") == null:
			pass
		add_child(inst)
		loaded.append({"id": id, "name": name, "version": ver, "node": inst})
		log_line("loaded %s v%s" % [id, ver])

		var hk = inst.get("HOTKEYS")
		if hk is Array and hk.size() > 0:
			_register(id, hk)


# ============================================================
# 延迟加载：进游戏后 API 才拿得到 RoundManager，此时把只差能力的 mod 补上
# ============================================================
func _process(delta: float) -> void:
	if api == null:
		return
	if not (api.ready() or api.is_multiplayer()):
		return
	_refresh_session_sig()
	if not _saw_api:
		_saw_api = true
		log_line("api live: %s passthrough" % ("multiplayer" if api.is_multiplayer() else "single"))
		if _pending.size() > 0:
			_retry_pending()
		_write_session()
		return
	if _pending.size() > 0:
		_retry_cd -= delta
		if _retry_cd <= 0.0:
			_retry_cd = 1.5
			_retry_pending()
			_write_session()


func _retry_pending() -> void:
	for id in _pending.keys():
		var p = _pending[id]
		var miss := _missing_features(p["requires"])
		if miss.size() > 0:
			continue
		var epath: String = str(p["dir"]).path_join(str(p["entry"]))
		var script = load(epath)
		var inst = script.new() if script != null else null
		if inst == null:
			log_line("retry %s failed: load/instantiate" % id)
			_pending.erase(id)
			continue
		inst.name = "mod_" + str(id)
		add_child(inst)
		loaded.append({"id": id, "name": p["name"], "version": p["version"], "node": inst})
		_drop_failed(id)
		_pending.erase(id)
		log_line("loaded %s v%s (deferred)" % [id, p["version"]])
		var hk = inst.get("HOTKEYS")
		if hk is Array and hk.size() > 0:
			_register(str(id), hk)


func _drop_failed(id: String) -> void:
	for i in range(failed.size() - 1, -1, -1):
		if str(failed[i].get("id", "")) == id:
			failed.remove_at(i)


func _missing_features(requires: Array) -> Array:
	var out := []
	if api == null:
		return out
	var feats: Dictionary = api.features()
	for r in requires:
		if not bool(feats.get(str(r), false)):
			out.append(str(r))
	return out

# ============================================================
# 热键
# ============================================================
func _register(owner: String, keys: Array) -> void:
	for k in keys:
		var code := int(k)
		if not hotkeys.has(code):
			hotkeys[code] = []
		var arr: Array = hotkeys[code]
		if not arr.has(owner):
			arr.append(owner)


func hotkeys_for(owner: String) -> Array:
	var out := []
	for code in hotkeys.keys():
		var arr: Array = hotkeys[code]
		if arr.has(owner):
			out.append(code)
	return out


func hotkey_conflicts() -> Dictionary:
	var out := {}
	# 1) mod 之间
	for code in hotkeys.keys():
		var arr: Array = hotkeys[code]
		if arr.size() > 1:
			out[code] = arr.duplicate()
	# 2) 与游戏自带按键
	for act in InputMap.get_actions():
		for ev in InputMap.action_get_events(act):
			if ev is InputEventKey:
				var c: int = ev.keycode if ev.keycode != 0 else ev.physical_keycode
				if hotkeys.has(c) and not out.has(c):
					out[c] = "game:" + str(act)
	return out


# ============================================================
# 会话快照（管理器窗口读取）
# ============================================================
func _write_session() -> void:
	var mods_info := []
	for m in loaded:
		mods_info.append({"id": m["id"], "name": m["name"], "version": m["version"], "ok": true})
	for f in failed:
		mods_info.append({"id": f["id"], "name": f["id"], "version": "?", "ok": false, "reason": f["reason"]})
	var feats: Dictionary = api.features() if api != null else {}
	# 没有任何能力可用时不写，避免开局前与退出时把快照刷成一片 false
	var any_live := false
	for k in feats:
		if bool(feats[k]):
			any_live = true
			break
	if not any_live:
		return
	var data := {
		"core_version": CORE_VERSION,
		"api_version": API_VERSION,
		"engine": str(Engine.get_version_info().get("string", "?")).replace("\n", " "),
		"features": feats,
		"mods": mods_info,
		"hotkey_conflicts": str(hotkey_conflicts()),
		"time": Time.get_datetime_string_from_system(),
	}
	var f = FileAccess.open(base_dir.path_join("last_session.json"), FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data, "\t"))
	f.close()


# 能力状态变化时才写一次快照
func _refresh_session_sig() -> void:
	if api == null:
		return
	var feats: Dictionary = api.features()
	var any_live := false
	for k in feats:
		if bool(feats[k]):
			any_live = true
			break
	var sig := str(feats) if any_live else ""
	if sig == _feat_sig:
		return
	_feat_sig = sig
	if any_live:
		_write_session()
