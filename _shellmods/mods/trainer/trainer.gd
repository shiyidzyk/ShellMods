# ShellHUD Trainer 0.2.0 (ModCore 版)
# SPDX-License-Identifier: GPL-3.0-only
#
# 单机运行时修改器（血量 / 弹仓 / 道具）
# 所有游戏内部访问都通过 BuckshotAPI，本文件不出现任何游戏节点名与字段名。
# 呼出：F1

extends Node

const MOD_ID := "trainer"
const VERSION := "0.2.0"
const HOTKEYS := [KEY_F1]

const PW := 276.0
const PH := 344.0
const X0 := 10.0
const X1 := 266.0
const W := 256.0

const C_BG := Color(0.055, 0.065, 0.062, 0.90)
const C_BG2 := Color(0.10, 0.12, 0.115, 0.95)
const C_LINE := Color(0.26, 0.30, 0.28, 0.85)
const C_TXT := Color(0.88, 0.905, 0.875, 1.0)
const C_DIM := Color(0.55, 0.60, 0.56, 1.0)
const C_ACC := Color(0.58, 0.96, 0.52, 1.0)
const C_DAN := Color(0.96, 0.44, 0.38, 1.0)
const C_WARN := Color(0.98, 0.78, 0.32, 1.0)

const L10N := {
	"EN": ["ShellHUD Trainer", "HP", "You", "Dealer", "Max", "Zero", "Kill", "Lock",
		"Chamber", "All live", "All blank", "Pos", "Sync known", "Items",
		"F1 close · 1-8 flip", "Grid full", "Not connected", "MP not supported",
		"Final round: HP<=2 is cut to 1", "Medicine: 50% self-damage", "Adrenaline: give only"],
	"ZHS": ["ShellHUD 修改器", "血量", "你", "恶魔", "满血", "归零", "秒杀", "锁血",
		"弹仓", "全实", "全空", "指定", "同步已知", "道具",
		"F1 关闭 · 数字 1-8 翻弹", "格子已满", "未连接", "多人模式不支持",
		"末轮血量≤2 会被剪成 1", "过期药有 50% 自伤", "肾上腺素仅支持给格子"],
	"ZHT": ["ShellHUD 修改器", "血量", "你", "惡魔", "滿血", "歸零", "秒殺", "鎖血",
		"彈倉", "全實", "全空", "指定", "同步已知", "道具",
		"F1 關閉 · 數字 1-8 翻彈", "格子已滿", "未連線", "多人模式不支援",
		"末輪血量≤2 會被剪成 1", "過期藥有 50% 自傷", "腎上腺素僅支援給格子"],
	"JA": ["ShellHUD トレーナー", "HP", "自分", "ディーラー", "全回復", "ゼロ", "撃破", "固定",
		"弾倉", "全部実弾", "全部空砲", "位置", "既知を同期", "アイテム",
		"F1 閉じる · 1-8 反転", "枠が満杯", "未接続", "マルチ非対応",
		"最終RはHP2以下が1に固定", "期限切れ薬は50%自傷", "アドレナリンは付与のみ"],
	"KO": ["ShellHUD 트레이너", "체력", "나", "딜러", "최대", "0으로", "처치", "고정",
		"탄창", "전부 실탄", "전부 공포탄", "위치", "알려진 정보 동기화", "아이템",
		"F1 닫기 · 1-8 반전", "칸이 가득 참", "연결 안 됨", "멀티 미지원",
		"마지막 라운드 HP2 이하는 1로", "기한 지난 약 50% 자해", "아드레날린은 지급만"],
	"RU": ["ShellHUD Trainer", "HP", "Вы", "Дилер", "Макс", "В ноль", "Убить", "Фикс",
		"Патронник", "Все боевые", "Все холостые", "Поз.", "Синхр. изв.", "Предметы",
		"F1 закрыть · 1-8 перевернуть", "Мест нет", "Не подключено", "MP не поддерживается",
		"Финал: HP<=2 станет 1", "Просроч. лек. 50% урона", "Адреналин только выдать"],
	"UA": ["ShellHUD Trainer", "HP", "Ви", "Дилер", "Макс", "У нуль", "Вбити", "Фікс",
		"Патронник", "Усі бойові", "Усі холості", "Поз.", "Синхр. відоме", "Предмети",
		"F1 закрити · 1-8 перевернути", "Місць немає", "Не підключено", "MP не підтримується",
		"Фінал: HP<=2 стане 1", "Простроч. ліки 50% шкоди", "Адреналін лише видати"],
	"PL": ["ShellHUD Trainer", "HP", "Ty", "Krupier", "Maks", "Do zera", "Zabij", "Blok",
		"Komora", "Wszystkie ostre", "Wszystkie slepe", "Poz.", "Synchronizuj", "Przedmioty",
		"F1 zamknij · 1-8 odwroc", "Brak miejsca", "Brak polaczenia", "MP nieobslugiwane",
		"Final: HP<=2 zmieni sie w 1", "Przeterminowane leki 50% obrazen", "Adrenalina tylko daj"],
	"DE": ["ShellHUD Trainer", "HP", "Du", "Dealer", "Max", "Auf 0", "Toeten", "Sperre",
		"Kammer", "Alle scharf", "Alle blind", "Pos.", "Bekanntes sync.", "Items",
		"F1 schliessen · 1-8 umdrehen", "Platz voll", "Nicht verbunden", "MP nicht unterstuetzt",
		"Finale: HP<=2 wird 1", "Abgelaufene Medizin 50% Schaden", "Adrenalin nur geben"],
	"FR": ["ShellHUD Trainer", "PV", "Vous", "Croupier", "Max", "A zero", "Tuer", "Verrou",
		"Barillet", "Toutes reelles", "Toutes a blanc", "Pos.", "Synchro connu", "Objets",
		"F1 fermer · 1-8 inverser", "Grille pleine", "Non connecte", "MP non pris en charge",
		"Finale : PV<=2 devient 1", "Medicament perime 50% degats", "Adrenaline : donner seulement"],
	"IT": ["ShellHUD Trainer", "PF", "Tu", "Dealer", "Max", "A zero", "Uccidi", "Blocca",
		"Camera", "Tutte cariche", "Tutte a vuoto", "Pos.", "Sincronizza", "Oggetti",
		"F1 chiudi · 1-8 inverti", "Griglia piena", "Non connesso", "MP non supportato",
		"Finale: PF<=2 diventa 1", "Medicina scaduta 50% danno", "Adrenalina solo dai"],
	"ES": ["ShellHUD Trainer", "PV", "Tu", "Crupier", "Max", "A cero", "Matar", "Bloquear",
		"Recamara", "Todas reales", "Todas de fogueo", "Pos.", "Sincronizar", "Objetos",
		"F1 cerrar · 1-8 invertir", "Rejilla llena", "Sin conexion", "MP no compatible",
		"Final: PV<=2 pasa a 1", "Medicina caducada 50% dano", "Adrenalina solo dar"],
	"PT": ["ShellHUD Trainer", "HP", "Voce", "Crupie", "Max", "Zerar", "Matar", "Travar",
		"Camara", "Todas reais", "Todas vazias", "Pos.", "Sincronizar", "Itens",
		"F1 fechar · 1-8 inverter", "Grade cheia", "Nao conectado", "MP nao suportado",
		"Final: HP<=2 vira 1", "Remedio vencido 50% dano", "Adrenalina so dar"],
	"TR": ["ShellHUD Trainer", "HP", "Sen", "Krupiye", "Maks", "Sifirla", "Oldur", "Kilit",
		"Sarjor", "Hepsi dolu", "Hepsi bos", "Konum", "Bilineni esitle", "Esyalar",
		"F1 kapat · 1-8 cevir", "Izgara dolu", "Bagli degil", "MP desteklenmiyor",
		"Final: HP<=2 ise 1 olur", "Suresi gecmis ilac 50% hasar", "Adrenalin sadece ver"],
	"EE": ["ShellHUD Trainer", "HP", "Sina", "Diiler", "Max", "Nulli", "Tapa", "Lukk",
		"Salv", "Koik tais", "Koik tuhjad", "Pos.", "Sunkrooni", "Esemed",
		"F1 sulge · 1-8 poora", "Ruudustik tais", "Uhendus puudub", "MP ei toetata",
		"Finaal: HP<=2 muutub 1-ks", "Aegunud ravim 50% kahju", "Adrenaliin ainult anna"],
}

# [交互 id, 翻译 key(桌面显示名), 中文兜底]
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

enum { K_NORMAL, K_ON, K_DANGER, K_OFF }

var core = null
var api = null

var open := false
var ctl: Control = null
var ctl_layer: CanvasLayer = null
var font: Font = null
var hits: Array = []
var mouse_local := Vector2(-9999, -9999)

var shell_pos := 0
var sync_ai := true

var toast_txt := ""
var toast_t := 0.0
var kill_cd := 0.0

var lang_code := ""
var L: Array = L10N["EN"]
var _was_attached := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	core = get_parent()
	if core != null:
		api = core.api
	_setup_panel()
	_log("loaded v" + VERSION)


func _log(s: String) -> void:
	if core != null:
		core.mod_log(MOD_ID, s)
	else:
		print("[Trainer] ", s)


func _setup_panel() -> void:
	ctl_layer = CanvasLayer.new()
	ctl_layer.layer = 101
	ctl_layer.name = "TrainerPanelLayer"
	add_child(ctl_layer)

	ctl = PanelView.new()
	ctl.host = self
	ctl.visible = false
	ctl_layer.add_child(ctl)


class PanelView extends Control:
	var host = null

	func _ready():
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _gui_input(e):
		if host != null:
			host._on_gui(e)

	func _draw():
		if host != null:
			host._paint(self)


func _get_font() -> Font:
	if font == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Segoe UI",
			"Noto Sans CJK SC", "Arial", "sans-serif"])
		f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
		font = f
	return font


# ---------------- 语言 ----------------
func _canon(lc: String) -> String:
	var s := lc.replace("-", "_").to_upper()
	if L10N.has(s):
		return s
	if s.begins_with("ZH"):
		if s.find("TW") >= 0 or s.find("HK") >= 0 or s.find("HANT") >= 0:
			return "ZHT"
		return "ZHS"
	if s.begins_with("ES_LATAM") or s.begins_with("ES_419") or s == "ES_MX":
		return "ES"
	if s.begins_with("PT"):
		return "PT"
	var head := s.substr(0, 2)
	match head:
		"JA": return "JA"
		"KO": return "KO"
		"RU": return "RU"
		"UK": return "UA"
		"PL": return "PL"
		"DE": return "DE"
		"FR": return "FR"
		"IT": return "IT"
		"ES": return "ES"
		"TR": return "TR"
		"ET": return "EE"
		"EN": return "EN"
	return "EN"


func _sync_lang() -> void:
	var code := _canon(str(TranslationServer.get_locale()))
	if code != lang_code:
		lang_code = code
		L = L10N.get(code, L10N["EN"])


func _tr(i: int) -> String:
	if i >= 0 and i < L.size():
		return str(L[i])
	return str(L10N["EN"][i])


# ---------------- 主循环 ----------------
func _process(delta: float) -> void:
	_sync_lang()
	toast_t = max(0.0, toast_t - delta)
	kill_cd = max(0.0, kill_cd - delta)

	var now_attached: bool = api != null and api.ready()
	if now_attached != _was_attached:
		_was_attached = now_attached
		_log("attached" if now_attached else "detached")

	if open:
		_layout_panel()
		mouse_local = ctl.get_local_mouse_position()
		ctl.queue_redraw()


func _layout_panel() -> void:
	var vs := get_viewport().get_visible_rect().size
	ctl.position = Vector2(vs.x - PW - 12.0, 12.0)
	ctl.size = Vector2(PW, PH)


# ---------------- 数值 ----------------
func _max_hp() -> int:
	return api.max_hp() if api != null else 4


func _hp(side: String) -> int:
	return api.hp(side) if api != null else 0


func _set_hp(side: String, v: int) -> void:
	if api != null:
		api.set_hp(side, v)


func _seq() -> Array:
	return api.shell_types() if api != null else []


# ---------------- 弹仓 ----------------
func _flip(i: int) -> void:
	var kind := api.shell_flip(i) if api != null else ""
	if kind == "":
		return
	if sync_ai:
		api.sync_dealer_known(i, true)
	_toast(("%d: " % (i + 1)) + kind, 1.2)


func _set_all(kind: String) -> void:
	if api == null:
		return
	var n := api.shell_set_all(kind)
	if n < 0:
		return
	if sync_ai:
		api.sync_dealer_known_all(true)
	_toast("%s × %d" % [kind, n], 1.2)


# ---------------- 血量 ----------------
func _on_max(who: String) -> void:
	_set_hp(who, _max_hp())
	_toast(_tr(1) + " → %d" % _max_hp(), 1.0)


func _on_zero(who: String) -> void:
	_set_hp(who, 0)
	_toast(_tr(1) + " → 0", 1.0)


func _on_kill() -> void:
	if kill_cd > 0.0 or api == null:
		return
	kill_cd = 1.5
	if api.kill_dealer():
		_log("kill_dealer called")


func _toggle_lock(who: String) -> void:
	if api == null:
		return
	if api.locked(who):
		api.unlock_hp(who)
	else:
		api.lock_hp(who, maxi(1, _hp(who)))


# ---------------- 道具 ----------------
func _give_item(name: String) -> void:
	if api == null:
		_toast(_tr(16), 1.5)
		return
	var idx: int = api.grant_item(name)
	if idx == -2:
		_toast(_tr(15), 1.5)
		return
	if idx < 0:
		_toast("no resource: " + name, 2.0)
		_log("missing item resource " + name)
		return
	_toast("%s → %d" % [name, idx + 1], 1.2)
	_log("give item %s at grid %d" % [name, idx])


func _use_item(name: String) -> void:
	if api == null:
		return
	var seq := _seq()
	match name:
		"cigarettes":
			if not api.trigger_item(name):
				_toast(_tr(1) + ": " + _tr(4), 1.2)
		"beer":
			if seq.size() <= 1:
				_toast("chamber <= 1", 1.5)
				return
			if api.trigger_item(name):
				_toast("beer: -1 shell", 1.2)
			else:
				_toast("beer n/a", 1.5)
		"handsaw":
			api.trigger_item(name)
			_toast("damage 2", 1.2)
		"handcuffs":
			api.trigger_item(name)
			_toast("dealer cuffed", 1.2)
		"magnifying glass":
			if seq.size() > 0:
				_toast("1: " + str(seq[0]), 2.5)
			else:
				_toast(_tr(18), 1.5)
		"expired medicine":
			_toast(_tr(19), 2.0)
			if not api.trigger_item(name):
				_toast("medicine n/a", 1.5)
		"burner phone":
			if seq.size() < 2:
				_toast(_tr(17), 1.5)
				return
			var p := randi_range(1, seq.size() - 1)
			_toast("%d: %s" % [p + 1, str(seq[p])], 3.0)
		"inverter":
			if seq.size() > 0:
				_flip(0)
		"adrenaline":
			_toast(_tr(20), 2.0)
		_:
			_toast("n/a", 1.0)


# ---------------- 面板绘制 ----------------
func _txt(ci, pos: Vector2, s: String, fs: int, col: Color) -> void:
	ci.draw_string(_get_font(), pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _txt_r(ci, right_x: float, y: float, s: String, fs: int, col: Color) -> void:
	var w := _get_font().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_txt(ci, Vector2(right_x - w, y), s, fs, col)


func _button(ci, x: float, y: float, w: float, h: float, label: String, kind: int, act: String, arg) -> void:
	var r := Rect2(x, y, w, h)
	var bg := C_BG2
	var fg := C_TXT
	match kind:
		K_ON:
			bg = Color(0.10, 0.24, 0.12, 0.95)
			fg = C_ACC
		K_DANGER:
			bg = Color(0.26, 0.09, 0.09, 0.95)
			fg = C_DAN
		K_OFF:
			bg = Color(0.10, 0.11, 0.11, 0.9)
			fg = C_DIM
	if r.has_point(mouse_local) and kind != K_OFF:
		bg = bg.lightened(0.18)
	ci.draw_rect(r, bg, true)
	ci.draw_rect(r, C_LINE, false, 1.0)
	var fs := 10
	var fnt := _get_font()
	var sz := fnt.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	if sz.x > w - 6.0:
		fs = 9
		sz = fnt.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	if sz.x > w - 6.0:
		var cut := label
		while cut.length() > 1 and fnt.get_string_size(cut + "..", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w - 6.0:
			cut = cut.substr(0, cut.length() - 1)
		label = cut + ".."
		sz = fnt.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var tx := x + (w - sz.x) * 0.5
	var ty := y + h * 0.5 + fs * 0.36
	_txt(ci, Vector2(max(x + 2.0, tx), ty), label, fs, fg)
	hits.append({"r": r, "a": act, "g": arg})


func _paint(ci) -> void:
	hits = []
	ci.draw_rect(Rect2(0, 0, PW, PH), C_BG, true)
	ci.draw_rect(Rect2(0, 0, PW, PH), C_LINE, false, 1.0)
	ci.draw_rect(Rect2(0, 0, 3, PH), C_ACC, true)

	_txt(ci, Vector2(X0, 22), "SHELLHUD TRAINER", 13, C_TXT)
	_txt_r(ci, X1, 22, "v" + VERSION, 9, C_DIM)

	var attached: bool = api != null and api.ready()
	if not attached:
		var is_mp: bool = api != null and api.is_multiplayer()
		var msg := _tr(17) if is_mp else _tr(16)
		_txt(ci, Vector2(X0, 60), msg, 11, C_WARN)
		_txt(ci, Vector2(X0, 82), "waiting for RoundManager…", 9, C_DIM)
		return

	var y := 34.0
	ci.draw_line(Vector2(X0, y), Vector2(X1, y), C_LINE, 1.0)

	y = 50.0
	_txt(ci, Vector2(X0, y), _tr(1), 9, C_DIM)
	if api.is_final_round():
		_txt_r(ci, X1, y, _tr(18), 9, C_WARN)

	var lp: bool = api.locked(api.SIDE_PLAYER)
	var ld: bool = api.locked(api.SIDE_DEALER)
	_hp_row(ci, 62.0, api.SIDE_PLAYER, _tr(2), lp)
	_hp_row(ci, 84.0, api.SIDE_DEALER, _tr(3), ld)

	var by := 106.0
	_button(ci, X0, by, 84, 18, _tr(4), K_NORMAL, "max", api.SIDE_PLAYER)
	_button(ci, X0 + 86, by, 84, 18, _tr(5), K_NORMAL, "zero", api.SIDE_DEALER)
	_button(ci, X0 + 172, by, 84, 18, _tr(6), K_DANGER, "kill", "")

	by = 128.0
	_button(ci, X0, by, 126, 18, _tr(7) + " " + _tr(2),
		K_ON if lp else K_NORMAL, "lock", api.SIDE_PLAYER)
	_button(ci, X0 + 130, by, 126, 18, _tr(7) + " " + _tr(3),
		K_ON if ld else K_NORMAL, "lock", api.SIDE_DEALER)

	ci.draw_line(Vector2(X0, 152), Vector2(X1, 152), C_LINE, 1.0)
	var seq := _seq()
	_txt(ci, Vector2(X0, 168), _tr(8), 9, C_DIM)
	_txt_r(ci, X1, 168, "%d" % seq.size(), 9, C_DIM)

	var sx := X0
	var sy := 174.0
	var sz := 18.0
	for i in range(seq.size()):
		var r := Rect2(sx + i * (sz + 3.0), sy, sz, sz)
		var live := str(seq[i]) == "live"
		ci.draw_rect(r, Color(0.14, 0.12, 0.10, 1.0) if live else Color(0.09, 0.10, 0.10, 1.0), true)
		ci.draw_rect(r, C_DAN if live else C_DIM, false, 1.0)
		if live:
			ci.draw_circle(r.position + r.size * 0.5, 3.0, C_DAN)
		if i == shell_pos:
			ci.draw_rect(r.grow(2.0), C_ACC, false, 1.0)
		hits.append({"r": r, "a": "flip", "g": i})

	if seq.is_empty():
		_txt(ci, Vector2(X0, sy + 13), "-", 9, C_DIM)

	_button(ci, X0, 198, 126, 18, _tr(9), K_NORMAL, "all", "live")
	_button(ci, X0 + 130, 198, 126, 18, _tr(10), K_NORMAL, "all", "blank")

	_txt(ci, Vector2(X0, 236), "%s %d" % [_tr(11), clampi(shell_pos + 1, 1, maxi(1, seq.size()))], 9, C_DIM)
	_button(ci, X0 + 68, 222, 24, 18, "<", K_NORMAL, "pos", -1)
	_button(ci, X0 + 94, 222, 24, 18, ">", K_NORMAL, "pos", 1)
	_button(ci, X0 + 120, 222, 56, 18, "flip", K_NORMAL, "flipsel", "")
	_button(ci, X0 + 180, 222, 76, 18, _tr(12), K_ON if sync_ai else K_OFF, "sync", "")

	ci.draw_line(Vector2(X0, 246), Vector2(X1, 246), C_LINE, 1.0)
	_txt(ci, Vector2(X0, 260), _tr(13), 9, C_DIM)
	_txt_r(ci, X1, 260, "LMB / RMB", 9, C_DIM)

	for i in range(ITEMS.size()):
		var col := i % 3
		var row := i / 3
		var bx := X0 + col * 87.0
		var byy := 266.0 + row * 21.0
		_button(ci, bx, byy, 82, 19, _label_for_item(i), K_NORMAL, "give", ITEMS[i][0])

	if toast_t > 0.0:
		_txt(ci, Vector2(X0, PH - 9), toast_txt, 9, C_ACC)
	else:
		_txt(ci, Vector2(X0, PH - 9), _tr(14), 9, C_DIM)


func _hp_row(ci, y: float, who: String, name: String, locked: bool) -> void:
	var v := _hp(who)
	_txt(ci, Vector2(X0, y + 4), name, 10, C_ACC if locked else C_TXT)
	_txt(ci, Vector2(X0 + 84, y + 4), str(v), 13, C_ACC if locked else C_TXT)
	_txt(ci, Vector2(X0 + 112, y + 4), "/ " + str(_max_hp()), 9, C_DIM)
	_button(ci, X0 + 154, y - 8, 46, 18, "-1", K_NORMAL, "hp", [who, -1])
	_button(ci, X0 + 204, y - 8, 52, 18, "+1", K_NORMAL, "hp", [who, 1])


func _label_for_item(i: int) -> String:
	# 桌面提示用的是场景里 PickupIndicator.itemName（如 CIGARETTE），它本身就是翻译 key；
	# 面板是自绘文本不会自动翻，所以显式取一次。
	var key := str(ITEMS[i][1])
	var t := tr(key)
	if t != key:
		return t
	if lang_code == "ZHS" or lang_code == "ZHT":
		return str(ITEMS[i][2])
	return key


# ---------------- 交互 ----------------
func _on_gui(e) -> void:
	if e is InputEventMouseButton and e.pressed:
		var p: Vector2 = e.position
		for h in hits:
			var r: Rect2 = h["r"]
			if r.has_point(p):
				var act := str(h["a"])
				if e.button_index == MOUSE_BUTTON_RIGHT:
					if act == "give":
						_use_item(str(h["g"]))
					return
				if e.button_index == MOUSE_BUTTON_LEFT:
					_dispatch(act, h["g"])
				return


func _dispatch(act: String, arg) -> void:
	match act:
		"max":
			_on_max(str(arg))
		"zero":
			_on_zero(str(arg))
		"kill":
			_on_kill()
		"lock":
			_toggle_lock(str(arg))
		"hp":
			var who := str(arg[0])
			var d := int(arg[1])
			var base := _hp(who)
			var cap := 99 if Input.is_key_pressed(KEY_SHIFT) else _max_hp()
			_set_hp(who, clampi(base + d, 0, cap))
		"flip":
			shell_pos = int(arg)
			_flip(int(arg))
		"all":
			_set_all(str(arg))
		"pos":
			var n := _seq().size()
			if n > 0:
				shell_pos = clampi(shell_pos + int(arg), 0, n - 1)
		"flipsel":
			var n2 := _seq().size()
			if n2 > 0:
				shell_pos = clampi(shell_pos, 0, n2 - 1)
				_flip(shell_pos)
		"sync":
			sync_ai = not sync_ai
		"give":
			_give_item(str(arg))


func _toast(s: String, secs: float) -> void:
	toast_txt = s
	toast_t = secs


# ---------------- 开关面板 ----------------
func _input(e) -> void:
	if not (e is InputEventKey) or not e.pressed or e.echo:
		return
	if e.keycode == KEY_F1:
		if open:
			_close_panel()
		else:
			_open_panel()
		get_viewport().set_input_as_handled()
		return
	if not open:
		return
	if e.keycode == KEY_ESCAPE:
		_close_panel()
		get_viewport().set_input_as_handled()
		return
	if e.keycode >= KEY_1 and e.keycode <= KEY_8:
		var i := int(e.keycode - KEY_1)
		if i < _seq().size():
			shell_pos = i
			_flip(i)
		get_viewport().set_input_as_handled()


func _open_panel() -> void:
	open = true
	ctl.visible = true
	_layout_panel()
	if api != null:
		api.freeze_interaction(true)
	ctl.grab_focus()


func _close_panel() -> void:
	open = false
	if ctl != null:
		ctl.visible = false
	if api != null:
		api.freeze_interaction(false)
