extends Node
# ============================================================
# BuckshotAPI v1
# SPDX-License-Identifier: GPL-3.0-only
#
# 语义层：mod 只调用这里的方法，不直接碰游戏节点与字段。
# 约定：
#   1. 所有游戏内部路径、节点名、字段名、方法名只允许出现在本文件
#   2. 对外只暴露语义动词（get / set / grant / eject / cuff ...），不返回游戏对象
#   3. 探测失败一律返回 false / 空值并写日志，不静默降级成“看起来成功”
#   4. 游戏更新时只改本文件的 _resolve 段
# ============================================================

const API_VERSION := 1

const SIDE_PLAYER := "player"
const SIDE_DEALER := "opponent"

# 9 种道具：[交互 id, 翻译 key, 中文兜底]
const ITEMS := [
	["cigarettes", "CIGARETTE", "香烟"],
	["beer", "BEER", "啤酒"],
	["handsaw", "HANDSAW", "手锯"],
	["handcuffs", "HANDCUFFS", "手铐"],
	["magnifying glass", "MAGNIFIER", "放大镜"],
	["expired medicine", "MEDICINE", "过期药品"],
	["burner phone", "PHONE", "一次性手机"],
	["inverter", "INVERTER", "逆转器"],
	["adrenaline", "ADRENALINE", "肾上腺素"],
]

var core = null

# ---------------- 解析结果 ----------------
var rm: Node = null
var spawner: Node = null
var hc: Node = null
var im: Node = null
var ii: Node = null
var ai: Node = null
var pd: Node = null
var perm: Node = null
var cursor: Node = null
var raycast: Node = null
var inter: Node = null
var gs: Node = null
var mprm: Node = null

var _scan_cd := 0.0
var _lock_p := -1
var _lock_d := -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(true)
	refresh()


# ============================================================
# 节点解析（唯一允许写死游戏内部名字的地方）
# ============================================================
func _script_path(n: Node) -> String:
	if n == null or not is_instance_valid(n):
		return ""
	var s = n.get_script()
	if s == null:
		return ""
	return str(s.resource_path)


func _find_exact(node: Node, fname: String) -> Node:
	if node == null:
		return null
	if _script_path(node).get_file() == fname:
		return node
	for c in node.get_children():
		var r := _find_exact(c, fname)
		if r != null:
			return r
	return null


func _find_script(node: Node, suffix: String) -> Node:
	if node == null:
		return null
	var stack := [node]
	while stack.size() > 0:
		var cur: Node = stack.pop_back()
		if _script_path(cur).ends_with(suffix):
			return cur
		for c in cur.get_children():
			stack.append(c)
	return null


func refresh() -> void:
	if get_tree() == null:
		return
	var root := get_tree().root
	if root == null:
		return

	gs = _find_script(root, "MP_GameStateManager.gd")
	mprm = _find_script(root, "MP_RoundManager.gd")
	if gs != null and mprm != null:
		# 联机：只提供只读数据，写入类接口全部拒绝
		rm = mprm
		spawner = null
		hc = null
		im = null
		ii = null
		ai = null
		pd = null
		perm = null
		inter = null
		raycast = null
		cursor = null
		return

	gs = null
	mprm = null
	rm = _find_exact(root, "RoundManager.gd")
	if rm == null:
		_detach()
		return
	spawner = rm.get("shellSpawner")
	hc = rm.get("healthCounter")
	im = rm.get("itemManager")
	ai = rm.get("dealerAI")
	pd = rm.get("playerData")
	perm = rm.get("perm")
	cursor = rm.get("cursor")
	raycast = _find_exact(root, "MouseRaycast.gd")
	inter = _find_exact(root, "InteractionManager.gd")
	ii = im.get("interaction") if im != null else null


func _detach() -> void:
	rm = null
	spawner = null
	hc = null
	im = null
	ii = null
	ai = null
	pd = null
	perm = null
	cursor = null
	raycast = null
	inter = null
	_lock_p = -1
	_lock_d = -1


func _process(delta: float) -> void:
	_scan_cd -= delta
	var need := rm == null or not is_instance_valid(rm)
	if need and _scan_cd <= 0.0:
		_scan_cd = 0.4
		refresh()
	if _lock_p >= 0 or _lock_d >= 0:
		_apply_locks()


# ============================================================
# 状态与能力
# ============================================================
func ready() -> bool:
	return rm != null and is_instance_valid(rm)


func is_multiplayer() -> bool:
	return gs != null and is_instance_valid(gs)


func features() -> Dictionary:
	var sp_ok := spawner != null and is_instance_valid(spawner) and spawner.get("sequenceArray") != null
	var hp_ok := ready() and (rm.get("health_player") != null) and (rm.get("health_opponent") != null)
	var it_ok := im != null and is_instance_valid(im) and im.get("instanceArray") != null
	var st_ok := pd != null and is_instance_valid(pd)
	var mp_ok := is_multiplayer() and gs.get("MAIN_active_sequence_dict") != null
	return {
		"health": hp_ok,
		"shell": sp_ok,
		"item": it_ok,
		"stats": st_ok,
		"mp_read": mp_ok,
		"turn": hp_ok and ai != null,
		"camera": false,
	}


func feature(name: String) -> bool:
	return bool(features().get(name, false))


# ============================================================
# 血量
# ============================================================
func _field(side: String) -> String:
	return "health_player" if side == SIDE_PLAYER else "health_opponent"


func hp(side: String) -> int:
	if not ready():
		return 0
	var v = rm.get(_field(side))
	return int(v) if v != null else 0


func set_hp(side: String, value: int) -> bool:
	if not ready() or is_multiplayer():
		return false
	var cap := 99
	var v := clampi(value, 0, cap)
	rm.set(_field(side), v)
	_refresh_health_display()
	return true


func max_hp() -> int:
	if not ready():
		return 4
	var arr = rm.get("roundArray")
	var cur_v = rm.get("currentRound")
	var cur := int(cur_v) if cur_v != null else 0
	if arr != null and cur >= 0 and cur < arr.size():
		var st = arr[cur].get("startingHealth")
		if st != null:
			return int(st)
	return 4


func lock_hp(side: String, value: int) -> bool:
	if not ready() or is_multiplayer():
		return false
	if side == SIDE_PLAYER:
		_lock_p = maxi(1, value)
	else:
		_lock_d = maxi(1, value)
	return true


func unlock_hp(side: String) -> void:
	if side == SIDE_PLAYER:
		_lock_p = -1
	else:
		_lock_d = -1


func locked(side: String) -> bool:
	return _lock_p >= 0 if side == SIDE_PLAYER else _lock_d >= 0


func _apply_locks() -> void:
	if not ready() or is_multiplayer():
		return
	if _lock_p >= 0 and hp(SIDE_PLAYER) < _lock_p:
		rm.set("health_player", _lock_p)
		_refresh_health_display()
	if _lock_d >= 0 and hp(SIDE_DEALER) < _lock_d:
		rm.set("health_opponent", _lock_d)
		_refresh_health_display()


func _refresh_health_display() -> void:
	if hc != null and is_instance_valid(hc) and hc.has_method("UpdateDisplay"):
		hc.UpdateDisplay()


func is_final_round() -> bool:
	if pd == null or not is_instance_valid(pd):
		return false
	var v = pd.get("currentBatchIndex")
	return int(v) == 2 if v != null else false


func kill_dealer() -> bool:
	if not ready() or is_multiplayer():
		return false
	set_hp(SIDE_DEALER, 0)
	if rm.has_method("OutOfHealth"):
		rm.OutOfHealth("dealer")
		return true
	return false


# ============================================================
# 弹仓（单机）
# ============================================================
func shell_count() -> int:
	if spawner == null or not is_instance_valid(spawner):
		return 0
	var a = spawner.get("sequenceArray")
	if a == null:
		return 0
	return a.size()


func shell_types() -> Array:
	var out := []
	if spawner == null or not is_instance_valid(spawner):
		return out
	var a = spawner.get("sequenceArray")
	if a == null:
		return out
	for s in a:
		out.append(str(s))
	return out


func shell_type(i: int) -> String:
	var t := shell_types()
	if i < 0 or i >= t.size():
		return ""
	return str(t[i])


func shell_set(i: int, kind: String) -> bool:
	if spawner == null or not is_instance_valid(spawner) or is_multiplayer():
		return false
	var a = spawner.get("sequenceArray")
	if a == null or i < 0 or i >= a.size():
		return false
	a[i] = kind
	_apply_shell_visual(i, kind == "live")
	return true


func shell_flip(i: int) -> String:
	var t := shell_type(i)
	if t == "":
		return ""
	var kind := "blank" if t == "live" else "live"
	if not shell_set(i, kind):
		return ""
	return kind


func shell_set_all(kind: String) -> int:
	return shell_set_range(kind, 0, -1)


# 指定区间：from 起，count<0 表示到末尾
func shell_set_range(kind: String, from_i: int, count: int) -> int:
	if spawner == null or not is_instance_valid(spawner) or is_multiplayer():
		return -1
	var a = spawner.get("sequenceArray")
	if a == null:
		return -1
	var n: int = int(a.size())
	if from_i < 0 or from_i >= n:
		return -1
	var last: int = (n - 1) if count < 0 else mini(n - 1, from_i + count - 1)
	for i in range(from_i, last + 1):
		a[i] = kind
		_apply_shell_visual(i, kind == "live")
	return last - from_i + 1


func _apply_shell_visual(i: int, live: bool) -> void:
	if spawner == null or not is_instance_valid(spawner):
		return
	var objs = spawner.get("spawnedShellObjectArray")
	if objs == null or i < 0 or i >= objs.size():
		return
	var o = objs[i]
	if not is_instance_valid(o):
		return
	var ch = o.get_child(0)
	if ch != null and ch.get("isLive") != null:
		ch.set("isLive", live)
		if ch.has_method("ApplyStatus"):
			ch.ApplyStatus()


# 把第 i 发标记为“恶魔已知道”
func sync_dealer_known(i: int, known: bool) -> bool:
	if ai == null or not is_instance_valid(ai):
		return false
	var arr = ai.get("sequenceArray_knownShell")
	if arr == null or i < 0 or i >= arr.size():
		return false
	arr[i] = known
	return true


func sync_dealer_known_all(known: bool) -> void:
	if ai == null or not is_instance_valid(ai):
		return
	var arr = ai.get("sequenceArray_knownShell")
	if arr == null:
		return
	for i in range(arr.size()):
		arr[i] = known


# 啤酒退膛：整发移除，游戏自身会同步已知表
func eject_shell() -> bool:
	if ii == null or not is_instance_valid(ii) or is_multiplayer():
		return false
	var ej = ii.get("shellEject_player")
	if ej == null or not is_instance_valid(ej):
		return false
	var btn = ej.get("BeerEjection_player")
	if not (btn is Callable) and ej.has_method("BeerEjection_player"):
		ej.BeerEjection_player()
		return true
	return false


# ============================================================
# 道具
# ============================================================
func item_ids() -> Array:
	var out := []
	for it in ITEMS:
		out.append(str(it[0]))
	return out


func item_label(id: String) -> String:
	for it in ITEMS:
		if str(it[0]) == id:
			var key := str(it[1])
			var t := tr(key)
			if t != key:
				return t
			return key
	return id


# 玩家侧某类道具的持有数量。联机没有本地道具节点，恒为 0。
func item_count(name: String) -> int:
	if im == null or not is_instance_valid(im) or is_multiplayer():
		return 0
	var by_grid := 0
	var arr = im.get("items_dynamicInteractionArray")
	if arr != null:
		for br in arr:
			if br != null and is_instance_valid(br) and bool(br.get("isPlayerSide")):
				if str(br.get("itemName")) == name:
					by_grid += 1
	var by_amount := 0
	var amounts = im.get("amounts")
	if amounts != null:
		var rows = amounts.get("array_amounts")
		if rows != null:
			for r in rows:
				if r != null and str(r.get("itemName")) == name:
					var cur = r.get("amount_player")
					by_amount = int(cur) if cur != null else 0
					break
	return maxi(by_grid, by_amount)


func _item_resource(name: String):
	if im == null or not is_instance_valid(im):
		return null
	var arr = im.get("instanceArray")
	if arr != null:
		for r in arr:
			if r != null and str(r.get("itemName")) == name:
				return r
	var arr2 = im.get("instanceArray_dealer")
	if arr2 != null:
		for r in arr2:
			if r != null and str(r.get("itemName")) == name:
				return r
	return null


func _free_grid() -> int:
	if im == null or not is_instance_valid(im):
		return -1
	var occ = im.get("gridOccupiedArray")
	if occ == null:
		return -1
	for i in range(occ.size()):
		if not bool(occ[i]):
			return i
	return -1


func _bump_amount(name: String, d: int) -> void:
	if im == null or not is_instance_valid(im):
		return
	var amounts = im.get("amounts")
	if amounts == null:
		return
	var arr = amounts.get("array_amounts")
	if arr == null:
		return
	for r in arr:
		if r != null and str(r.get("itemName")) == name:
			var cur = r.get("amount_player")
			r.set("amount_player", (int(cur) if cur != null else 0) + d)
			return


# 返回落到的格子序号，-1 失败（-2 格子满，-3 缺资源）
func grant_item(name: String) -> int:
	if im == null or not is_instance_valid(im) or not ready() or is_multiplayer():
		return -1
	var idx := _free_grid()
	if idx < 0:
		return -2
	var res = _item_resource(name)
	if res == null:
		return -3
	var ps = res.get("instance")
	if ps == null:
		return -3
	var inst = ps.instantiate()
	var parent = im.get("itemSpawnParent")
	if parent == null:
		inst.queue_free()
		return -3
	parent.add_child(inst)

	var grids = im.get("gridParentArray")
	if grids == null or idx >= grids.size():
		inst.queue_free()
		return -3
	var gp = grids[idx]
	var off = res.get("pos_offset")
	var roff = res.get("rot_offset")
	if off != null:
		inst.transform.origin = gp.transform.origin + off
	if roff != null:
		inst.rotation_degrees = gp.rotation_degrees + roff

	var ind = inst.get_child(0)
	var br = inst.get_child(1)
	ind.set("isDealerItem", false)
	ind.set("whichSide", "right" if inst.transform.origin.z > 0.0 else "left")
	ind.set("dealerGridIndex", idx + 8)
	ind.set("interactionAllowed", true)
	ind.set("interactionInvalid", false)
	br.set("itemName", name)
	br.set("interactionAlias", "item")
	br.set("isPlayerSide", true)
	br.set("itemGridIndex", idx)
	br.set("isGrid", false)
	br.set("interactionAllowed", true)
	br.set("interactionInvalid", false)

	var dind = im.get("items_dynamicIndicatorArray")
	if dind != null:
		dind.append(ind)
		ind.set("locationInDynamicArray", dind.size() - 1)
	var dbr = im.get("items_dynamicInteractionArray")
	if dbr != null:
		dbr.append(br)

	var occ = im.get("gridOccupiedArray")
	if occ != null and idx < occ.size():
		occ[idx] = true
	var noc = im.get("numberOfOccupiedGrids")
	im.set("numberOfOccupiedGrids", (int(noc) if noc != null else 0) + 1)

	for c in inst.get_children():
		if c is StaticBody3D and c.get_child_count() > 0:
			var col = c.get_child(0)
			if col is CollisionShape3D:
				col.disabled = false

	_bump_amount(name, 1)
	return idx


# 直接触发道具效果，返回是否执行
func trigger_item(name: String) -> bool:
	if not ready() or is_multiplayer():
		return false
	match name:
		"cigarettes":
			var mx := max_hp()
			var cur := hp(SIDE_PLAYER)
			if cur >= mx:
				return false
			set_hp(SIDE_PLAYER, mini(mx, cur + 1))
			return true
		"beer":
			return eject_shell()
		"handsaw":
			return saw_off(true)
		"handcuffs":
			return cuff_dealer(true)
		"expired medicine":
			return use_medicine()
		"inverter":
			return shell_flip(0) != ""
	return false


func use_medicine() -> bool:
	if ii == null or not is_instance_valid(ii):
		return false
	var med = ii.get("medicine")
	if med == null or not is_instance_valid(med) or not med.has_method("UseMedicine"):
		return false
	med.UseMedicine()
	return true


# ============================================================
# 武器与回合状态（只提供“设定状态”，不推进回合）
# ============================================================
func saw_off(on: bool) -> bool:
	if not ready() or is_multiplayer():
		return false
	rm.set("barrelSawedOff", on)
	rm.set("currentShotgunDamage", 2 if on else 1)
	return true


func cuff_dealer(on: bool) -> bool:
	if not ready() or is_multiplayer():
		return false
	rm.set("dealerCuffed", on)
	if ai != null and is_instance_valid(ai) and ai.get("dealerAboutToBreakFree") != null:
		ai.set("dealerAboutToBreakFree", false)
	return true


# ============================================================
# 统计 / 事件辅助（ShellHUD 用）
# ============================================================
func beer_drank() -> int:
	if pd == null or not is_instance_valid(pd):
		return 0
	var v = pd.get("stat_beerDrank")
	return int(v) if v != null else 0


func ejects() -> Array:
	var out := []
	if rm == null or not is_instance_valid(rm):
		return out
	var ej = rm.get("ejectManagers")
	if ej is Array:
		for e in ej:
			if e is Node and is_instance_valid(e):
				out.append(e)
	return out


func is_beer_eject() -> bool:
	for e in ejects():
		var an = e.get("animator")
		if an != null and is_instance_valid(an):
			if str(an.get("current_animation")) == "eject shell beer":
				return true
	return false


# ============================================================
# 界面辅助
# ============================================================
func freeze_interaction(on: bool) -> bool:
	if on:
		if raycast != null and is_instance_valid(raycast):
			raycast.GetRaycastOverride(Vector2(-8000, -8000))
		if inter != null and is_instance_valid(inter):
			inter.set("activeParent", null)
			inter.set("activeInteractionBranch", null)
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	else:
		if raycast != null and is_instance_valid(raycast):
			raycast.StopRaycastOverride()
		set_mouse_visible(_cursor_wants_visible())
	return true


func _cursor_wants_visible() -> bool:
	if cursor != null and is_instance_valid(cursor):
		var v = cursor.get("cursor_visible")
		return bool(v) if v != null else false
	return false


func set_mouse_visible(v: bool) -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE if v else Input.MOUSE_MODE_HIDDEN)


func rescue_cursor() -> bool:
	if cursor == null or not is_instance_valid(cursor):
		cursor = _find_script(get_tree().root, "CursorManager.gd")
	if cursor == null or not is_instance_valid(cursor):
		return false
	var tex = cursor.get("cursor_point")
	if tex != null and tex is Resource:
		Input.set_custom_mouse_cursor(tex, Input.CURSOR_ARROW, Vector2(12, 0))
	set_mouse_visible(true)
	return true


# ============================================================
# 联机只读数据（ShellHUD 用）
# ============================================================
func _mp_dict():
	if gs == null or not is_instance_valid(gs):
		return null
	var d = gs.get("MAIN_active_sequence_dict")
	return d if d is Dictionary else null


func mp_active() -> bool:
	var d = _mp_dict()
	return d != null and not d.is_empty() and d.has("sequence_visible")


func mp_sequence_visible() -> Array:
	var d = _mp_dict()
	if d == null or not d.has("sequence_visible"):
		return []
	var v = d["sequence_visible"]
	return v if v is Array else []


func mp_sequence_in_shotgun() -> Array:
	var d = _mp_dict()
	if d == null or not d.has("sequence_in_shotgun"):
		return []
	var v = d["sequence_in_shotgun"]
	return v if v is Array else []


func mp_length_on_outcome() -> int:
	if gs == null or not is_instance_valid(gs):
		return -1
	var v = gs.get("MAIN_sequence_length_on_outcome")
	return int(v) if v != null else -1


func mp_shooter_shell() -> String:
	if gs == null or not is_instance_valid(gs):
		return ""
	return str(gs.get("MAIN_shooter_shell"))


func mp_shell_to_eject() -> String:
	if gs == null or not is_instance_valid(gs):
		return ""
	return str(gs.get("MAIN_shell_to_eject"))


func mp_round_index() -> int:
	if gs == null or not is_instance_valid(gs):
		return -1
	var v = gs.get("MAIN_active_round_index")
	return int(v) if v != null else -1


func mp_phone() -> Array:
	if gs == null or not is_instance_valid(gs):
		return [-1, ""]
	var i = gs.get("MAIN_phone_verbal_index")
	var s = gs.get("MAIN_phone_verbal_shell")
	return [int(i) if i != null else -1, str(s) if s != null else ""]


func mp_props() -> Array:
	var out := []
	if gs == null or not is_instance_valid(gs):
		return out
	var ih = gs.get("instance_handler")
	if ih == null or not is_instance_valid(ih):
		return out
	var pa = ih.get("instance_property_array")
	if pa is Array:
		for p in pa:
			if p is Node and is_instance_valid(p):
				out.append(p)
	return out


# 按 socket 读对手方状态（血量 / 已用道具数）
func mp_prop_state(p: Node) -> Dictionary:
	if p == null or not is_instance_valid(p):
		return {}
	var h = p.get("health_current")
	var u = p.get("stat_number_of_items_used")
	var sk = p.get("socket_number")
	var a = p.get("is_active")
	return {
		"socket": int(sk) if sk != null else -1,
		"hp": int(h) if h != null else -1,
		"items_used": int(u) if u != null else 0,
		"active": bool(a) if a != null else false,
	}


# 该玩家当前正在使用的道具编号（游戏内部 int id）
func mp_item_active_id(p: Node) -> int:
	if p == null or not is_instance_valid(p):
		return -1
	var n = _find_script(p, "MP_ItemInteraction.gd")
	if n == null:
		return -1
	var v = n.get("active_id")
	return int(v) if v != null else -1


# 联机道具编号 -> 语义名。游戏内部编号写死在这里，mod 侧只认语义名。
const MP_ITEM_KINDS := {
	2: "magnifier",
	5: "beer",
	6: "phone",
	9: "inverter",
}


func mp_item_kind(p: Node) -> String:
	var iid := mp_item_active_id(p)
	return str(MP_ITEM_KINDS.get(iid, ""))
