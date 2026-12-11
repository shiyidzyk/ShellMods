extends Node
# ============================================================
# ShellHUD 1.1.0 (ModCore 版)
# Buckshot Roulette 弹仓统计 / 顺序揭示
# 只读游戏内部数据，不修改任何游戏逻辑与存档
#
# Copyright (C) 2026 辻弌 (https://github.com/shiyidzyk)
# SPDX-License-Identifier: GPL-3.0-only
# 所有游戏内部访问都通过 BuckshotAPI，本文件不出现游戏节点名与字段名
# ============================================================

const MOD_ID := "shellhud"
const MOD_VERSION := "1.1.0"
const HOTKEYS := [KEY_F5, KEY_F6, KEY_F7, KEY_F8, KEY_F9, KEY_F10, KEY_F11, KEY_F]
const CFG_NAME := "shell_hud_config.cfg"
const TESTED_GAME := "2.2.0.6"
const TESTED_ENGINE := "4.1.1"
var data_dir: String = "user://"

enum Mode { OFF = 0, PROB = 1, NEXT = 2, FULL = 3 }

const L10N := {
	"EN": {
		"l": "LIVE", "b": "BLANK",
		"head": "CHAMBER  LIVE %d  BLANK %d  (%d)",
		"prob": "NEXT %d%% LIVE",
		"next": "NEXT: %s",
		"peek": "PRESS F TO PEEK",
		"peek_mp": "PRESS F TO PEEK  [%d]",
		"empty_next": "NEXT --", "empty_ord": "ORDER --",
		"nopk": "NO PEEKS LEFT THIS MATCH",
		"cum": "SHOT %dL/%dB   YOU HIT %d   DEALER HIT %d   INV %d   BEER %d",
		"mode": "MODE: %s",
		"modes": ["OFF", "PROB", "NEXT", "FULL"],
		"mpfull": "FULL ORDER DISABLED IN MULTIPLAYER",
		"cursor": "CURSOR RESET", "hudon": "HUD ON", "hudoff": "HUD OFF",
		"hint_full": "filled = LIVE  hollow = BLANK", "hint_next": "press F to peek",
	},
	"ZHS": {
		"l": "实弹", "b": "空包",
		"head": "弹仓　实弹 %d　空包 %d　共 %d 发",
		"prob": "下一发实弹概率 %d%%",
		"next": "下一发：%s",
		"peek": "按 F 查看下一发",
		"peek_mp": "按 F 查看下一发　[剩余 %d 次]",
		"empty_next": "下一发 --", "empty_ord": "顺序 --",
		"nopk": "本局查看次数已用完",
		"cum": "已打 实%d/空%d　你挨 %d　恶魔挨 %d　逆变 %d　啤酒 %d",
		"mode": "模式：%s",
		"modes": ["关闭", "概率", "单发", "完整顺序"],
		"mpfull": "完整顺序在多人模式不可用",
		"cursor": "光标已重置", "hudon": "HUD 已开启", "hudoff": "HUD 已关闭",
		"hint_full": "实心=实弹　空心=空包", "hint_next": "按 F 查看下一发",
	},
	"ZHT": {
		"l": "實彈", "b": "空包",
		"head": "彈倉　實彈 %d　空包 %d　共 %d 發",
		"prob": "下一發實彈機率 %d%%",
		"next": "下一發：%s",
		"peek": "按 F 查看下一發",
		"peek_mp": "按 F 查看下一發　[剩餘 %d 次]",
		"empty_next": "下一發 --", "empty_ord": "順序 --",
		"nopk": "本局查看次數已用完",
		"cum": "已打 實%d/空%d　你挨 %d　惡魔挨 %d　逆變 %d　啤酒 %d",
		"mode": "模式：%s",
		"modes": ["關閉", "機率", "單發", "完整順序"],
		"mpfull": "完整順序在多人模式不可用",
		"cursor": "游標已重置", "hudon": "HUD 已開啟", "hudoff": "HUD 已關閉",
		"hint_full": "實心=實彈　空心=空包", "hint_next": "按 F 查看下一發",
	},
	"JA": {
		"l": "実弾", "b": "空砲",
		"head": "薬室　実弾 %d　空砲 %d　計 %d",
		"prob": "次は実弾 %d%%",
		"next": "次：%s",
		"peek": "F で確認",
		"peek_mp": "F で確認　[残り %d 回]",
		"empty_next": "次 --", "empty_ord": "順番 --",
		"nopk": "この試合の確認回数を使い切りました",
		"cum": "発射 実%d/空%d　自分被弾 %d　悪魔被弾 %d　インバーター %d　ビール %d",
		"mode": "モード：%s",
		"modes": ["OFF", "確率", "単発", "全順序"],
		"mpfull": "マルチでは全順序を使えません",
		"cursor": "カーソルをリセット", "hudon": "HUD ON", "hudoff": "HUD OFF",
		"hint_full": "塗り=実弾　枠=空砲", "hint_next": "F で確認",
	},
	"KO": {
		"l": "실탄", "b": "빈탄",
		"head": "약실　실탄 %d　빈탄 %d　계 %d",
		"prob": "다음 실탄 확률 %d%%",
		"next": "다음: %s",
		"peek": "F 키로 확인",
		"peek_mp": "F 키로 확인　[남은 %d 회]",
		"empty_next": "다음 --", "empty_ord": "순서 --",
		"nopk": "이번 판 확인 횟수를 다 썼습니다",
		"cum": "발사 실%d/빈%d　내 피격 %d　악마 피격 %d　인버터 %d　맥주 %d",
		"mode": "모드: %s",
		"modes": ["OFF", "확률", "단발", "전체 순서"],
		"mpfull": "멀티에서는 전체 순서를 쓸 수 없습니다",
		"cursor": "커서 초기화", "hudon": "HUD 켜짐", "hudoff": "HUD 꺼짐",
		"hint_full": "채움=실탄　테두리=빈탄", "hint_next": "F 키로 확인",
	},
	"RU": {
		"l": "БОЕВОЙ", "b": "ХОЛОСТОЙ",
		"head": "ПАТРОНЫ  БОЕВ %d  ХОЛОСТ %d  (%d)",
		"prob": "СЛЕДУЮЩИЙ БОЕВОЙ: %d%%",
		"next": "СЛЕДУЮЩИЙ: %s",
		"peek": "F — ПОДСМОТРЕТЬ",
		"peek_mp": "F — ПОДСМОТРЕТЬ  [%d]",
		"empty_next": "СЛЕДУЮЩИЙ --", "empty_ord": "ПОРЯДОК --",
		"nopk": "ПОДСМОТРЫ НА МАТЧ ЗАКОНЧИЛИСЬ",
		"cum": "ВЫСТРЕЛ %dБ/%dХ   ВЫ %d   ДЕМОН %d   ИНВЕРТОР %d   ПИВО %d",
		"mode": "РЕЖИМ: %s",
		"modes": ["ВЫКЛ", "ШАНС", "ОДИН", "ПОРЯДОК"],
		"mpfull": "ПОЛНЫЙ ПОРЯДОК НЕДОСТУПЕН В СЕТИ",
		"cursor": "КУРСОР СБРОШЕН", "hudon": "HUD ВКЛ", "hudoff": "HUD ВЫКЛ",
		"hint_full": "залит=БОЕВОЙ  пусто=ХОЛОСТОЙ", "hint_next": "F — подсмотреть",
	},
	"UA": {
		"l": "БОЙОВИЙ", "b": "ХОЛОСТИЙ",
		"head": "ПАТРОНИ  БОЙОВ %d  ХОЛОСТ %d  (%d)",
		"prob": "НАСТУПНИЙ БОЙОВИЙ: %d%%",
		"next": "НАСТУПНИЙ: %s",
		"peek": "F — ПІДГЛЯНУТИ",
		"peek_mp": "F — ПІДГЛЯНУТИ  [%d]",
		"empty_next": "НАСТУПНИЙ --", "empty_ord": "ПОРЯДОК --",
		"nopk": "ПІДГЛЯДАННЯ НА МАТЧ ЗАКІНЧИЛИСЬ",
		"cum": "ПОСТРІЛ %dБ/%dХ   ВИ %d   ДЕМОН %d   ІНВЕРТОР %d   ПИВО %d",
		"mode": "РЕЖИМ: %s",
		"modes": ["ВИКЛ", "ШАНС", "ОДИН", "ПОРЯДОК"],
		"mpfull": "ПОВНИЙ ПОРЯДОК НЕДОСТУПНИЙ У МЕРЕЖІ",
		"cursor": "КУРСОР СКИНУТО", "hudon": "HUD УВІМК", "hudoff": "HUD ВИКЛ",
		"hint_full": "залитий=БОЙОВИЙ  порожній=ХОЛОСТИЙ", "hint_next": "F — підглянути",
	},
	"PL": {
		"l": "OSTRY", "b": "ŚLEPY",
		"head": "BĘBEN  OSTRY %d  ŚLEPY %d  (%d)",
		"prob": "NASTĘPNY OSTRY: %d%%",
		"next": "NASTĘPNY: %s",
		"peek": "F — PODEJRZYJ",
		"peek_mp": "F — PODEJRZYJ  [%d]",
		"empty_next": "NASTĘPNY --", "empty_ord": "KOLEJNOŚĆ --",
		"nopk": "SKOŃCZYŁY SIĘ PODEJRZENIA",
		"cum": "STRZAŁ %dO/%dŚ   TY %d   DEMON %d   INWERTOR %d   PIWO %d",
		"mode": "TRYB: %s",
		"modes": ["WYŁ", "SZANSA", "JEDEN", "KOLEJNOŚĆ"],
		"mpfull": "PEŁNA KOLEJNOŚĆ NIEDOSTĘPNA W SIECI",
		"cursor": "KURSOR ZRESETOWANY", "hudon": "HUD WŁ", "hudoff": "HUD WYŁ",
		"hint_full": "pełny=OSTRY  pusty=ŚLEPY", "hint_next": "F — podejrzyj",
	},
	"DE": {
		"l": "SCHARF", "b": "PLATZ",
		"head": "KAMMER  SCHARF %d  PLATZ %d  (%d)",
		"prob": "NÄCHSTE SCHARF: %d%%",
		"next": "NÄCHSTE: %s",
		"peek": "F ZUM SPÄHEN",
		"peek_mp": "F ZUM SPÄHEN  [%d]",
		"empty_next": "NÄCHSTE --", "empty_ord": "REIHENFOLGE --",
		"nopk": "KEINE SPÄH-BLICKE MEHR",
		"cum": "SCHUSS %dS/%dP   DU %d   DÄMON %d   INVERTER %d   BIER %d",
		"mode": "MODUS: %s",
		"modes": ["AUS", "CHANCE", "EINZEL", "REIHENFOLGE"],
		"mpfull": "VOLLE REIHENFOLGE IM MP NICHT VERFÜGBAR",
		"cursor": "CURSOR ZURÜCKGESETZT", "hudon": "HUD AN", "hudoff": "HUD AUS",
		"hint_full": "gefüllt=SCHARF  leer=PLATZ", "hint_next": "F zum Spähen",
	},
	"FR": {
		"l": "CHARGÉ", "b": "À BLANC",
		"head": "BARILLET  CHARGÉ %d  À BLANC %d  (%d)",
		"prob": "PROCHAINE CHARGÉE: %d%%",
		"next": "PROCHAINE: %s",
		"peek": "F POUR VOIR",
		"peek_mp": "F POUR VOIR  [%d]",
		"empty_next": "PROCHAINE --", "empty_ord": "ORDRE --",
		"nopk": "PLUS D'APERÇUS CETTE PARTIE",
		"cum": "TIR %dC/%dB   TOI %d   DÉMON %d   INVERSEUR %d   BIÈRE %d",
		"mode": "MODE : %s",
		"modes": ["OFF", "CHANCE", "UNE", "ORDRE"],
		"mpfull": "ORDRE COMPLET INDISPONIBLE EN MULTI",
		"cursor": "CURSEUR RÉINITIALISÉ", "hudon": "HUD ON", "hudoff": "HUD OFF",
		"hint_full": "plein=CHARGÉ  vide=À BLANC", "hint_next": "F pour voir",
	},
	"IT": {
		"l": "CARICO", "b": "VUOTO",
		"head": "CAMERA  CARICO %d  VUOTO %d  (%d)",
		"prob": "PROSSIMO CARICO: %d%%",
		"next": "PROSSIMO: %s",
		"peek": "F PER VEDERE",
		"peek_mp": "F PER VEDERE  [%d]",
		"empty_next": "PROSSIMO --", "empty_ord": "ORDINE --",
		"nopk": "NESSUNA OCCHIATA RIMASTA",
		"cum": "SPARO %dC/%dV   SUBITI %d   DEMONE %d   INVERTER %d   BIRRA %d",
		"mode": "MODALITÀ: %s",
		"modes": ["OFF", "PROB", "UNO", "ORDINE"],
		"mpfull": "ORDINE COMPLETO NON DISPONIBILE IN MP",
		"cursor": "CURSORE RIPRISTINATO", "hudon": "HUD ON", "hudoff": "HUD OFF",
		"hint_full": "pieno=CARICO  vuoto=VUOTO", "hint_next": "F per vedere",
	},
	"ES": {
		"l": "REAL", "b": "SALVA",
		"head": "CÁMARA  REAL %d  SALVA %d  (%d)",
		"prob": "SIGUIENTE REAL: %d%%",
		"next": "SIGUIENTE: %s",
		"peek": "F PARA VER",
		"peek_mp": "F PARA VER  [%d]",
		"empty_next": "SIGUIENTE --", "empty_ord": "ORDEN --",
		"nopk": "SIN VISTAZOS EN ESTA PARTIDA",
		"cum": "DISPARO %dR/%dS   RECIBIDOS %d   DEMONIO %d   INVERSOR %d   CERVEZA %d",
		"mode": "MODO: %s",
		"modes": ["OFF", "PROB", "UNA", "ORDEN"],
		"mpfull": "ORDEN COMPLETA NO DISPONIBLE EN MULTI",
		"cursor": "CURSOR REINICIADO", "hudon": "HUD ON", "hudoff": "HUD OFF",
		"hint_full": "lleno=REAL  vacío=SALVA", "hint_next": "F para ver",
	},
	"ES LATAM": {
		"l": "REAL", "b": "SALVA",
		"head": "CÁMARA  REAL %d  SALVA %d  (%d)",
		"prob": "SIGUIENTE REAL: %d%%",
		"next": "SIGUIENTE: %s",
		"peek": "F PARA VER",
		"peek_mp": "F PARA VER  [%d]",
		"empty_next": "SIGUIENTE --", "empty_ord": "ORDEN --",
		"nopk": "SIN VISTAZOS EN ESTA PARTIDA",
		"cum": "DISPARO %dR/%dS   RECIBIDOS %d   DEMONIO %d   INVERSOR %d   CERVEZA %d",
		"mode": "MODO: %s",
		"modes": ["OFF", "PROB", "UNA", "ORDEN"],
		"mpfull": "ORDEN COMPLETA NO DISPONIBLE EN MULTI",
		"cursor": "CURSOR REINICIADO", "hudon": "HUD ON", "hudoff": "HUD OFF",
		"hint_full": "lleno=REAL  vacío=SALVA", "hint_next": "F para ver",
	},
	"PT": {
		"l": "REAL", "b": "VAZIA",
		"head": "CÂMARA  REAL %d  VAZIA %d  (%d)",
		"prob": "PRÓXIMA REAL: %d%%",
		"next": "PRÓXIMA: %s",
		"peek": "F PARA VER",
		"peek_mp": "F PARA VER  [%d]",
		"empty_next": "PRÓXIMA --", "empty_ord": "ORDEM --",
		"nopk": "SEM ESPIADAS NESTA PARTIDA",
		"cum": "TIRO %dR/%dV   RECEBIDOS %d   DEMÔNIO %d   INVERSOR %d   CERVEJA %d",
		"mode": "MODO: %s",
		"modes": ["OFF", "PROB", "UMA", "ORDEM"],
		"mpfull": "ORDEM COMPLETA INDISPONÍVEL NO MULTI",
		"cursor": "CURSOR REINICIADO", "hudon": "HUD ON", "hudoff": "HUD OFF",
		"hint_full": "cheia=REAL  vazia=VAZIA", "hint_next": "F para ver",
	},
	"TR": {
		"l": "DOLU", "b": "BOŞ",
		"head": "ŞARJÖR  DOLU %d  BOŞ %d  (%d)",
		"prob": "SIRADAKİ DOLU: %d%%",
		"next": "SIRADAKİ: %s",
		"peek": "GÖRMEK İÇİN F",
		"peek_mp": "GÖRMEK İÇİN F  [%d]",
		"empty_next": "SIRADAKİ --", "empty_ord": "SIRA --",
		"nopk": "BU MAÇTA GÖZ ATMA KALMADI",
		"cum": "ATIŞ %dD/%dB   SEN %d   ŞEYTAN %d   İNVERTÖR %d   BİRA %d",
		"mode": "MOD: %s",
		"modes": ["KAPALI", "OLASILIK", "TEK", "SIRA"],
		"mpfull": "TAM SIRA ÇOK OYUNCUDA KAPALI",
		"cursor": "İMLEÇ SIFIRLANDI", "hudon": "HUD AÇIK", "hudoff": "HUD KAPALI",
		"hint_full": "dolu=DOLU  boş=BOŞ", "hint_next": "F ile gör",
	},
	"EE": {
		"l": "TERAV", "b": "PIME",
		"head": "SALV  TERAV %d  PIME %d  (%d)",
		"prob": "JÄRGMINE TERAV: %d%%",
		"next": "JÄRGMINE: %s",
		"peek": "F VAATAMISEKS",
		"peek_mp": "F VAATAMISEKS  [%d]",
		"empty_next": "JÄRGMINE --", "empty_ord": "JÄRJEKORD --",
		"nopk": "SELLES MÄNGUS VAATAMISI POLE",
		"cum": "LASK %dT/%dP   SINA %d   DEEMON %d   INVERTER %d   ÕLU %d",
		"mode": "REŽIIM: %s",
		"modes": ["VÄLJAS", "TÕENÄOSUS", "ÜKS", "JÄRJEKORD"],
		"mpfull": "TÄISJÄRJEKORD MITMEMÄNGUS POLE SAADAVAL",
		"cursor": "KURSOR LÄHTESTATUD", "hudon": "HUD SEES", "hudoff": "HUD VÄLJAS",
		"hint_full": "täis=TERAV  tühi=PIME", "hint_next": "F vaatamiseks",
	},
}

const MP_NOPE := {
	"EN": "MULTIPLAYER: THE GAME HIDES THE CHAMBER ORDER",
	"ZHS": "多人对局看不到弹序：游戏本身不发给客机",
	"ZHT": "多人對局看不到彈序：遊戲本身不發給客機",
	"JA": "マルチでは弾の順番は取得できません",
	"KO": "멀티에서는 탄 순서를 알 수 없습니다",
	"RU": "В СЕТИ ИГРА СКРЫВАЕТ ПОРЯДОК ПАТРОНОВ",
	"UA": "У МЕРЕЖІ ГРА ПРИХОВУЄ ПОРЯДОК ПАТРОНІВ",
	"PL": "W SIECI GRA UKRYWA KOLEJNOŚĆ PATRONÓW",
	"DE": "IM MP VERBIRGT DAS SPIEL DIE REIHENFOLGE",
	"FR": "EN MULTI LE JEU CACHE L'ORDRE DES BALLES",
	"IT": "IN MP IL GIOCO NASCONDE L'ORDINE",
	"ES": "EN MULTI EL JUEGO OCULTA EL ORDEN",
	"ES LATAM": "EN MULTI EL JUEGO OCULTA EL ORDEN",
	"PT": "NO MULTI O JOGO OCULTA A ORDEM",
	"TR": "ÇOK OYUNCUDA SIRA OYUN TARAFINDAN GİZLENİR",
	"EE": "MITMEMÄNGUS PEIDAB MÄNG JÄRJEKORRA",
}

const MP_UNK := {
	"EN": "UNKNOWN", "ZHS": "未知", "ZHT": "未知",
	"JA": "不明", "KO": "알 수 없음",
	"RU": "НЕИЗВЕСТНО", "UA": "НЕВІДОМО", "PL": "NIEZNANE",
	"DE": "UNBEKANNT", "FR": "INCONNU", "IT": "SCONOSCIUTO",
	"ES": "DESCONOCIDO", "ES LATAM": "DESCONOCIDO",
	"PT": "DESCONHECIDO", "TR": "BİLİNMİYOR", "EE": "TEADMATA",
}

const MP_CUM := {
	"EN": "SHOT %dL/%dB   YOU HIT %d   OPP HIT %d   INV %d   BEER %d",
	"ZHS": "已打 实%d/空%d　你挨 %d　对手挨 %d　逆变 %d　啤酒 %d",
	"ZHT": "已打 實%d/空%d　你挨 %d　對手挨 %d　逆變 %d　啤酒 %d",
	"JA": "撃破 %d実/%d空　自分 %d　相手 %d　反転 %d　ビール %d",
	"KO": "발사 %d실/%d공　피격 %d　상대 %d　인버터 %d　맥주 %d",
	"RU": "ВЫСТРЕЛ %dЖ/%dП   ВЫ %d   СОПЕРНИК %d   ИНВ %d   ПИВО %d",
	"UA": "ПОСТРІЛ %dЖ/%dП   ВИ %d   СУПЕРНИК %d   ІНВ %d   ПИВО %d",
	"PL": "STRZAŁ %dŻ/%dP   TY %d   PRZECIWNIK %d   INW %d   PIWO %d",
	"DE": "SCHUSS %dL/%dB   DU %d   GEGNER %d   INV %d   BIER %d",
	"FR": "TIR %dV/%dB   VOUS %d   ADV %d   INV %d   BIÈRE %d",
	"IT": "COLPO %dV/%dC   TU %d   AVV %d   INV %d   BIRRA %d",
	"ES": "DISPARO %dV/%dB   TÚ %d   RIVAL %d   INV %d   CERVEZA %d",
	"ES LATAM": "DISPARO %dV/%dB   TÚ %d   RIVAL %d   INV %d   CERVEZA %d",
	"PT": "TIRO %dV/%dB   VOCÊ %d   ADV %d   INV %d   CERVEZA %d",
	"TR": "ATIŞ %dD/%dB   SEN %d   RAKİP %d   INV %d   BİRA %d",
	"EE": "LASK %dP/%dT   SINA %d   VASTANE %d   INV %d   ÕLU %d",
}

const MP_UNSUP := {
	"EN": "GAME STRUCTURE CHANGED - HUD MAY FAIL (BUILT FOR v%s)",
	"ZHS": "游戏结构已变，HUD 可能失效（适配 v%s）",
	"ZHT": "遊戲結構已變，HUD 可能失效（適配 v%s）",
	"JA": "構造が変更されました（v%s 対応）",
	"KO": "게임 구조가 변경되었습니다 (v%s 대응)",
	"RU": "СТРУКТУРА ИЗМЕНИЛАСЬ (СБОРКА ДЛЯ v%s)",
	"UA": "СТРУКТУРА ЗМІНИЛАСЯ (ЗБІРКА ДЛЯ v%s)",
	"PL": "ZMIENIONA STRUKTURA GRY (DLA v%s)",
	"DE": "STRUKTUR GEÄNDERT (FÜR v%s GEBAUT)",
	"FR": "STRUCTURE MODIFIÉE (POUR v%s)",
	"IT": "STRUTTURA CAMBIATA (PER v%s)",
	"ES": "ESTRUCTURA CAMBIADA (PARA v%s)",
	"ES LATAM": "ESTRUCTURA CAMBIADA (PARA v%s)",
	"PT": "ESTRUTURA MUDOU (PARA v%s)",
	"TR": "YAPI DEĞİŞTİ (v%s İÇİN)",
	"EE": "STRUKTUUR MUUTUNUD (v%s JAOKS)",
}

var core = null
var api = null

var lang_code: String = ""
var L: Dictionary = L10N["ZHS"]

var ver_broken: bool = false
var ver_broken_reason: String = ""
var struct_probe_cd: float = 0.0
var struct_strikes: int = 0

var mode: int = Mode.PROB
var mp_mode: bool = false

# ---------------- 多人模式状态 ----------------
var mp_ready: bool = false
var mp_order: bool = false
var mp_live: int = 0
var mp_blank: int = 0
var mp_sig: String = ""
var mp_outcome: int = -1
var mp_health: Dictionary = {}
var mp_items: Dictionary = {}
var mp_item_nodes: Dictionary = {}
var mp_round_idx: int = -99
var mp_last_shell: String = ""
var mp_known: Array = []
var mp_beer_pending: float = 0.0
var mp_host_seq: Array = []
var mp_props_cd: float = 0.0
var mp_props: Array = []

# 统一视图
var v_live: int = 0
var v_blank: int = 0
var v_total: int = 0
var v_seq: Array = []

# 变化检测
var prev_seq: Array = []
var prev_hp: int = -1
var prev_hd: int = -1
var prev_beer_ml: int = 0
var beer_pending_until: float = 0.0

# 累计
var cum_live: int = 0
var cum_blank: int = 0
var cum_you: int = 0
var cum_dealer: int = 0
var cum_inv: int = 0
var cum_beer: int = 0

var b_uses: int = 3
var reveal_until: float = 0.0

# UI
var layer: CanvasLayer = null
var canvas: Node2D = null
var hud_head: String = ""
var hud_reveal_text: String = ""
var hud_reveal_suffix: String = ""
var hud_reveal_squares: bool = false
var hud_sq: Array = []
var hud_cum: String = ""
var hud_toast: String = ""

var hud_font: Font = null
var font_cd: float = 0.0
var font_tmp: Font = null

var toast_text: String = ""
var toast_until: float = 0.0

var was_in_match: bool = false
var hud_enabled: bool = true
var diag_timer: float = 0.0
var _was_attached: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	core = get_parent()
	if core != null:
		api = core.api
	data_dir = _resolve_data_dir()
	_load_cfg()
	_sync_lang()
	_build_ui()
	_log("loaded v%s | engine %s | tested game %s" % [
		MOD_VERSION,
		str(Engine.get_version_info().get("string", "?" )).replace("\n", " "),
		TESTED_GAME])


func _log(msg: String) -> void:
	if core != null:
		core.mod_log(MOD_ID, msg)
	else:
		print("[ShellHUD] ", msg)


func _now() -> float:
	return float(Time.get_ticks_msec()) / 1000.0


func _resolve_data_dir() -> String:
	var s = get_script()
	if s != null:
		var p := str(s.resource_path)
		if p != "":
			var d := p.get_base_dir()
			if d != "" and not d.begins_with("res://") and not d.begins_with("user://"):
				return d
	return "user://"


func _cfg_path() -> String:
	return data_dir.path_join(CFG_NAME)


# ---------------- 配置 ----------------
func _load_cfg() -> void:
	var cf := ConfigFile.new()
	if cf.load(_cfg_path()) == OK:
		mode = int(cf.get_value("hud", "mode", Mode.PROB))
		if mode < 0 or mode > 3:
			mode = Mode.PROB
	else:
		cf.set_value("hud", "mode", Mode.PROB)
		cf.save(_cfg_path())


func _save_cfg() -> void:
	var cf := ConfigFile.new()
	cf.set_value("hud", "mode", mode)
	cf.save(_cfg_path())


# ---------------- 字体 ----------------
func _font() -> Font:
	if hud_font != null:
		return hud_font
	if _now() >= font_cd:
		font_cd = _now() + 1.5
		var tf := _theme_font_from_tree()
		if tf != null:
			hud_font = tf
			_log("font: game theme font")
			return hud_font
		var pf := _load_pack_font()
		if pf != null:
			hud_font = pf
			_log("font: pack Noto")
			return hud_font
		var sf := _load_system_font()
		if sf != null:
			hud_font = sf
			_log("font: system font")
			return hud_font
	if font_tmp == null:
		font_tmp = SystemFont.new()
	return font_tmp


func _font_ok(f) -> bool:
	if f == null or not (f is Font):
		return false
	for c in _sample_chars():
		if not f.has_char(c):
			return false
	return true


func _sample_chars() -> Array:
	match lang_code:
		"ZHS":
			return [0x5B9E, 0x5F39]
		"ZHT":
			return [0x5BE6, 0x5F48]
		"JA":
			return [0x5B9F, 0x5F3E]
		"KO":
			return [0xC2E4, 0xD0C4]
		"RU", "UA":
			return [0x0416, 0x0424]
	return [0x0041, 0x0030]


func _load_pack_font() -> Font:
	var paths := []
	match lang_code:
		"ZHT":
			paths.append("res://fonts/fonts language/NotoSansTC-Regular_traditional chinese_new.ttf")
		"JA":
			paths.append("res://fonts/fonts language/NotoSansJP-Regular_japanese_new.ttf")
		"KO":
			paths.append("res://fonts/fonts language/NotoSansKR-Regular.ttf")
	paths.append("res://fonts/fonts language/NotoSansSC-Regular_simplified chinese_new.ttf")
	paths.append("res://fonts/fonts language/NotoSans-Regular_new2.ttf")
	paths.append("res://fonts/fonts language/NotoSans-Regular_new.ttf")
	for p in paths:
		if ResourceLoader.exists(p):
			var r = load(p)
			if r is Font and _font_ok(r):
				return r
	return null


func _load_system_font() -> Font:
	for p in ["C:/Windows/Fonts/msyh.ttc", "C:/Windows/Fonts/msyhl.ttc", "C:/Windows/Fonts/simhei.ttf", "C:/Windows/Fonts/segoeui.ttf"]:
		if FileAccess.file_exists(p):
			var ff := FontFile.new()
			if ff.load_dynamic_font(p) == OK and _font_ok(ff):
				return ff
	return null


func _theme_font_from_tree() -> Font:
	if get_tree() == null:
		return null
	var stack := [get_tree().root]
	var guard := 0
	while stack.size() > 0 and guard < 4000:
		guard += 1
		var n: Node = stack.pop_back()
		if n is Control:
			var c := n as Control
			var f := c.get_theme_font("font")
			if _font_ok(f):
				return f
			var f2 := c.get_theme_font("normal_font")
			if _font_ok(f2):
				return f2
		for ch in n.get_children():
			stack.append(ch)
	return null


# ---------------- 语言 ----------------
func _sync_lang() -> void:
	var lc := ""
	if TranslationServer != null:
		lc = str(TranslationServer.get_locale()).to_upper().strip_edges()
	if lc == "":
		lc = "EN"
	var canon := _canon_locale(lc)
	if canon == lang_code:
		return
	lang_code = canon
	var d: Dictionary = L10N[canon].duplicate()
	d["mpnope"] = str(MP_NOPE.get(canon, MP_NOPE["EN"]))
	d["cum_mp"] = str(MP_CUM.get(canon, MP_CUM["EN"]))
	d["unk"] = str(MP_UNK.get(canon, MP_UNK["EN"]))
	d["unsup"] = str(MP_UNSUP.get(canon, MP_UNSUP["EN"]))
	L = d
	hud_font = null
	font_tmp = null
	font_cd = 0.0
	_log("lang -> %s (raw %s)" % [canon, lc])


func _canon_locale(lc: String) -> String:
	if lc == "":
		return "EN"
	if L10N.has(lc):
		return lc
	if lc.begins_with("ZH"):
		if lc.find("TW") >= 0 or lc.find("HK") >= 0 or lc.find("HANT") >= 0:
			return "ZHT"
		return "ZHS"
	if lc.begins_with("JA"):
		return "JA"
	if lc.begins_with("KO"):
		return "KO"
	if lc.begins_with("RU"):
		return "RU"
	if lc.begins_with("UK"):
		return "UA"
	if lc.begins_with("PL"):
		return "PL"
	if lc.begins_with("DE"):
		return "DE"
	if lc.begins_with("FR"):
		return "FR"
	if lc.begins_with("IT"):
		return "IT"
	if lc.begins_with("PT"):
		return "PT"
	if lc.begins_with("TR"):
		return "TR"
	if lc.begins_with("ET"):
		return "EE"
	if lc.begins_with("ES"):
		if lc.find("LATAM") >= 0 or lc.find("MX") >= 0 or lc.find("AR") >= 0:
			return "ES LATAM"
		return "ES"
	return "EN"


# ---------------- UI ----------------
class HudPainter extends Node2D:
	var host = null

	func _draw() -> void:
		if host != null:
			host.paint(self)


func _build_ui() -> void:
	layer = CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var p := HudPainter.new()
	p.host = self
	layer.add_child(p)
	canvas = p


func _draw_text(ci: CanvasItem, pos: Vector2, text: String, fs: int, col: Color) -> void:
	var f := _font()
	if f == null:
		return
	for o in [Vector2(-0.8, 0), Vector2(0.8, 0), Vector2(0, -0.8), Vector2(0, 0.8)]:
		ci.draw_string(f, pos + o, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.9))
	ci.draw_string(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _draw_text_center(ci: CanvasItem, y: float, text: String, fs: int, col: Color) -> void:
	var f := _font()
	if f == null:
		return
	var vs := get_viewport().get_visible_rect().size
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_draw_text(ci, Vector2((vs.x - w) * 0.5, y), text, fs, col)


func _text_w(text: String, fs: int) -> float:
	var f := _font()
	if f == null or text == "":
		return 0.0
	return f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


const FS_HEAD := 12
const FS_REV := 11
const FS_CUM := 10
const SQ := 11.0
const SQ_STEP := 15.0
const PAD := 5.0
const GAP := 2.0
const MARGIN_X := 10.0
const MARGIN_BOTTOM := 8.0


func paint(ci: CanvasItem) -> void:
	var vs := get_viewport().get_visible_rect().size
	var rev_h := (SQ + 2.0) if hud_reveal_squares else float(FS_REV)
	var total := float(FS_HEAD) + GAP + rev_h + GAP + float(FS_CUM)

	var w_head := _text_w(hud_head, FS_HEAD)
	var w_rev := 0.0
	if hud_reveal_squares and hud_sq.size() > 0:
		w_rev = float(hud_sq.size()) * SQ_STEP
		if hud_reveal_suffix != "":
			w_rev += 8.0 + _text_w(hud_reveal_suffix, FS_REV)
	elif hud_reveal_text != "":
		w_rev = _text_w(hud_reveal_text, FS_REV)
	var w_cum := _text_w(hud_cum, FS_CUM)
	var w := max(max(w_head, w_rev), w_cum)

	var x := MARGIN_X + PAD
	var top := vs.y - MARGIN_BOTTOM - PAD - total

	ci.draw_rect(Rect2(x - PAD, top - PAD, w + PAD * 2.0, total + PAD * 2.0), Color(0.0, 0.0, 0.0, 0.24), true)

	var y := top + float(FS_HEAD)
	_draw_text(ci, Vector2(x, y), hud_head, FS_HEAD, Color(0.93, 0.93, 0.88))
	y += GAP

	if hud_reveal_squares and hud_sq.size() > 0:
		var used := _draw_squares(ci, Vector2(x, y + 1.0), hud_sq)
		if hud_reveal_suffix != "":
			_draw_text(ci, Vector2(x + used + 8.0, y + SQ), hud_reveal_suffix, FS_REV, Color(0.80, 0.85, 0.95))
		y += SQ + 2.0
	elif hud_reveal_text != "":
		y += float(FS_REV)
		_draw_text(ci, Vector2(x, y), hud_reveal_text, FS_REV, Color(0.80, 0.85, 0.95))

	y += GAP + float(FS_CUM)
	_draw_text(ci, Vector2(x, y), hud_cum, FS_CUM, Color(0.72, 0.72, 0.68))

	if hud_toast != "":
		_draw_text_center(ci, 30.0, hud_toast, 13, Color(1.0, 0.86, 0.55))


func _draw_squares(ci: CanvasItem, pos: Vector2, arr: Array) -> float:
	var s := SQ
	var step := SQ_STEP
	for i in range(arr.size()):
		var x := pos.x + float(i) * step
		var t := str(arr[i])
		if t == "live":
			ci.draw_rect(Rect2(x, pos.y, s, s), Color(0.55, 0.95, 0.50), true)
			ci.draw_rect(Rect2(x, pos.y, s, s), Color(0.85, 1.0, 0.82, 0.9), false, 1.0)
		elif t == "blank":
			ci.draw_rect(Rect2(x, pos.y, s, s), Color(0.85, 0.94, 0.85), false, 1.4)
		else:
			ci.draw_rect(Rect2(x, pos.y, s, s), Color(0.55, 0.55, 0.55), false, 1.0)
			ci.draw_rect(Rect2(x + s * 0.42, pos.y + s * 0.42, s * 0.16, s * 0.16), Color(0.60, 0.60, 0.60), true)
		if i == 0:
			ci.draw_rect(Rect2(x - 3.0, pos.y - 3.0, s + 6.0, s + 6.0), Color(1.0, 0.86, 0.42), false, 1.4)
	return float(arr.size()) * step


# ---------------- 结构自检 ----------------
func _probe_structure() -> void:
	if ver_broken or get_tree() == null or api == null:
		return
	if _now() < struct_probe_cd:
		return
	struct_probe_cd = _now() + 2.0
	var reason := ""
	if not api.ready() and not api.is_multiplayer():
		var beacon := false
		for n in get_tree().root.get_children():
			if str(n.name).to_lower().find("round") >= 0:
				beacon = true
		if beacon:
			reason = "RoundManager unusable"
	elif api.is_multiplayer() and not api.feature("mp_read"):
		reason = "multiplayer sequence data missing"
	elif api.ready() and not api.is_multiplayer() and not api.feature("shell"):
			reason = "ShellSpawner.sequenceArray missing"
	if reason == "":
		struct_strikes = 0
		return
	struct_strikes += 1
	_log("structure probe strike %d: %s" % [struct_strikes, reason])
	if struct_strikes >= 3:
		_mark_unsupported(reason)


func _mark_unsupported(reason: String) -> void:
	if ver_broken:
		return
	ver_broken = true
	ver_broken_reason = reason
	_log("UNSUPPORTED structure: %s (built for %s)" % [reason, TESTED_GAME])
	_toast(str(L.get("unsup", MP_UNSUP["EN"])) % TESTED_GAME, 8.0)


# ---------------- 状态切换 ----------------
func _enter_mode() -> void:
	var mp: bool = api != null and api.is_multiplayer()
	if mp:
		_enter_mp()
		return
	mp_mode = false
	mp_ready = false
	mp_order = false
	mp_health.clear()
	mp_items.clear()
	mp_item_nodes.clear()
	mp_props.clear()
	mp_sig = ""
	mp_outcome = -1
	mp_round_idx = -99
	mp_last_shell = ""
	mp_known = []
	mp_beer_pending = 0.0
	mp_host_seq = []
	prev_seq = []
	prev_hp = api.hp(api.SIDE_PLAYER)
	prev_hd = api.hp(api.SIDE_DEALER)
	prev_beer_ml = api.beer_drank()
	_reset_cum()
	_log("attached, multiplayer=false")


func _enter_mp() -> void:
	mp_mode = true
	mp_order = false
	mp_ready = false
	mp_sig = ""
	mp_outcome = -1
	mp_health.clear()
	mp_items.clear()
	mp_item_nodes.clear()
	mp_props.clear()
	mp_props_cd = 0.0
	mp_round_idx = -99
	mp_last_shell = ""
	mp_known = []
	mp_beer_pending = 0.0
	mp_host_seq = []
	prev_seq = []
	was_in_match = false
	_log("attached, multiplayer=true")


func _reset_cum() -> void:
	cum_live = 0
	cum_blank = 0
	cum_you = 0
	cum_dealer = 0
	cum_inv = 0
	cum_beer = 0
	b_uses = 3
	reveal_until = 0.0


# ---------------- 主循环 ----------------
func _process(delta: float) -> void:
	if get_tree() == null or api == null:
		return

	_sync_lang()

	var now_attached: bool = api.ready() or api.is_multiplayer()
	if now_attached != _was_attached:
		_was_attached = now_attached
		if now_attached:
			_enter_mode()
		else:
			_enter_mp_clear()
			_set_visible(false)

	if not now_attached:
		_probe_structure()
		_set_visible(false)
		return

	if api.is_multiplayer():
		_mp_frame(delta)
		return

	if not api.feature("shell"):
		_probe_structure()
		_set_visible(false)
		return

	_poll_shells()
	_poll_health()
	_refresh_ui()

	diag_timer -= delta
	if diag_timer <= 0.0:
		diag_timer = 2.0
		var sn := "-"
		if get_tree().current_scene != null:
			sn = str(get_tree().current_scene.name)
		_log("diag scene=%s hp=%d hd=%d seq=%d hudvis=%s" % [
			sn, api.hp(api.SIDE_PLAYER), api.hp(api.SIDE_DEALER), api.shell_count(),
			str(layer.visible if layer != null else false)])


func _enter_mp_clear() -> void:
	mp_mode = false
	mp_ready = false
	mp_order = false
	mp_props.clear()
	was_in_match = false


# ---------------- 多人 ----------------
func _mp_frame(delta: float) -> void:
	if not api.mp_active():
		mp_ready = false
		was_in_match = false
		_set_visible(false)
		return
	var vis := api.mp_sequence_visible()
	if vis.size() == 0:
		mp_ready = false
		was_in_match = false
		_set_visible(false)
		return

	var sig := str(vis)
	if sig != mp_sig:
		mp_sig = sig
		_mp_new_round(vis)

	mp_ready = true
	was_in_match = true
	_mp_collect(delta)
	_refresh_ui_mp()


func _mp_props_refresh(delta: float) -> Array:
	mp_props_cd -= delta
	if mp_props_cd <= 0.0 or mp_props.size() == 0:
		mp_props_cd = 0.5
		mp_props = api.mp_props()
	return mp_props


func _mp_new_round(vis: Array) -> void:
	var live := 0
	var blank := 0
	for s in vis:
		if str(s) == "live":
			live += 1
		elif str(s) == "blank":
			blank += 1
	mp_live = live
	mp_blank = blank
	mp_beer_pending = 0.0
	mp_known = []
	for i in range(vis.size()):
		mp_known.append("")
	mp_host_seq = []
	mp_outcome = api.mp_length_on_outcome()
	mp_last_shell = api.mp_shooter_shell()
	mp_health.clear()
	mp_items.clear()
	var ridx := api.mp_round_index()
	if ridx == 0 and ridx != mp_round_idx:
		_reset_cum()
	mp_round_idx = ridx
	for p in _mp_props_refresh(1.0):
		var st := api.mp_prop_state(p)
		var sk := int(st.get("socket", -1))
		mp_health[sk] = int(st.get("hp", 0))
		mp_items[sk] = int(st.get("items_used", 0))
	_log("mp round %d seq=%d live=%d blank=%d" % [ridx, vis.size(), live, blank])


func _mp_collect(delta: float) -> void:
	var props := _mp_props_refresh(delta)
	var inh := api.mp_sequence_in_shotgun()
	var is_host: bool = inh.size() > 0

	for p in props:
		var st := api.mp_prop_state(p)
		var sk := int(st.get("socket", -1))
		var used := int(st.get("items_used", 0))
		var prev_n := int(mp_items.get(sk, used))
		mp_items[sk] = used
		if used <= prev_n:
			continue
		var kind := api.mp_item_kind(p)
		var s0 := api.mp_shell_to_eject()
		if is_host:
			# 房主：弹序直接读，只有啤酒需要单独标记，否则会被算成射击
			if kind == "beer":
				mp_beer_pending = _now() + 1.5
				cum_beer += 1
				_log("mp host beer (pending shrink)")
		else:
			if kind == "magnifier":
				_mp_know(0, s0)
			elif kind == "inverter":
				_mp_know(0, _flip_str(s0))
				if s0 == "live":
					mp_live -= 1
					mp_blank += 1
				elif s0 == "blank":
					mp_live += 1
					mp_blank -= 1
				cum_inv += 1
			elif kind == "beer":
				_mp_consume(s0, true)
			elif kind == "phone":
				var ph := api.mp_phone()
				_mp_know(int(ph[0]) - 1, str(ph[1]))

	if is_host:
		var prev: Array = mp_host_seq
		mp_order = true
		v_seq = []
		v_live = 0
		v_blank = 0
		for s in inh:
			var t := str(s)
			v_seq.append(t)
			if t == "live":
				v_live += 1
			elif t == "blank":
				v_blank += 1
		v_total = v_seq.size()
		if prev.size() > v_seq.size():
			var beer := _now() <= mp_beer_pending
			if beer:
				mp_beer_pending = 0.0
			for i in range(prev.size() - v_seq.size()):
				if beer:
					continue
				var t2 := str(prev[i]) if i < prev.size() else "blank"
				if t2 == "live":
					cum_live += 1
				elif t2 == "blank":
					cum_blank += 1
		elif prev.size() == v_seq.size() and prev.size() > 0 and str(prev[0]) != str(v_seq[0]):
			cum_inv += 1
		mp_host_seq = v_seq.duplicate()
		mp_live = v_live
		mp_blank = v_blank
	else:
		mp_order = false
		mp_host_seq = []
		v_seq = []
		var lo := api.mp_length_on_outcome()
		var sh := api.mp_shooter_shell()
		var lo_changed := lo != mp_outcome
		var sh_changed := sh != mp_last_shell
		if lo_changed or sh_changed:
			mp_outcome = lo
			mp_last_shell = sh
			_mp_consume(sh, false)

		mp_live = max(0, mp_live)
		mp_blank = max(0, mp_blank)
		v_live = mp_live
		v_blank = mp_blank
		v_total = mp_live + mp_blank
		if mp_known.size() > 0:
			if str(mp_known[0]) == "live" and mp_live <= 0:
				mp_known[0] = ""
			elif str(mp_known[0]) == "blank" and mp_blank <= 0:
				mp_known[0] = ""

	for p in props:
		var st2 := api.mp_prop_state(p)
		var sk2 := int(st2.get("socket", -1))
		var hpv := int(st2.get("hp", -1))
		if hpv < 0:
			continue
		var ph := int(mp_health.get(sk2, hpv))
		if hpv < ph:
			if sk2 == _mp_me_socket():
				cum_you += 1
			else:
				cum_dealer += 1
		mp_health[sk2] = hpv


func _flip_str(s: String) -> String:
	if s == "live":
		return "blank"
	if s == "blank":
		return "live"
	return ""


func _mp_know(i: int, s: String) -> void:
	if s != "live" and s != "blank":
		return
	if i < 0 or i >= mp_known.size():
		return
	mp_known[i] = s


func _mp_consume(kind: String, beer: bool) -> void:
	if kind != "live" and kind != "blank":
		return
	if mp_live + mp_blank <= 0:
		return
	if kind == "live":
		mp_live = max(0, mp_live - 1)
	else:
		mp_blank = max(0, mp_blank - 1)
	if mp_known.size() > 0:
		mp_known.remove_at(0)
	if beer:
		cum_beer += 1
	else:
		if kind == "live":
			cum_live += 1
		else:
			cum_blank += 1


func _mp_me_socket() -> int:
	for p in mp_props:
		var st := api.mp_prop_state(p)
		if bool(st.get("active", false)):
			return int(st.get("socket", -1))
	return -1


func _refresh_ui_mp() -> void:
	_set_visible(true)
	_build_hud()


# ---------------- 单机采集 ----------------
func _poll_shells() -> void:
	var seq := api.shell_types()
	var n := seq.size()

	if n < prev_seq.size():
		var removed := prev_seq.size() - n
		for i in range(removed):
			var t := "blank"
			if i < prev_seq.size():
				t = str(prev_seq[i])
			_on_consumed(t)

	if n > 0 and prev_seq.size() == n and str(seq[0]) != str(prev_seq[0]):
		cum_inv += 1
		_log("inverter -> " + str(seq[0]))

	prev_seq = seq


func _on_consumed(kind: String) -> void:
	var is_beer := false
	if _now() <= beer_pending_until:
		is_beer = true
		beer_pending_until = 0.0
	if api.is_beer_eject():
		is_beer = true

	if is_beer:
		cum_beer += 1
	else:
		if kind == "live":
			cum_live += 1
		else:
			cum_blank += 1


func _poll_health() -> void:
	var cur := api.beer_drank()
	if cur > prev_beer_ml:
		beer_pending_until = _now() + 8.0
	prev_beer_ml = cur

	var hp := api.hp(api.SIDE_PLAYER)
	var hd := api.hp(api.SIDE_DEALER)
	if prev_hp >= 0 and hp < prev_hp:
		cum_you += 1
	if prev_hd >= 0 and hd < prev_hd:
		cum_dealer += 1
	prev_hp = hp
	prev_hd = hd


# ---------------- 渲染 ----------------
func _set_visible(v: bool) -> void:
	if layer != null:
		layer.visible = v and hud_enabled


func _refresh_ui() -> void:
	var hp := api.hp(api.SIDE_PLAYER)
	var hd := api.hp(api.SIDE_DEALER)

	if hp <= 0 and hd <= 0:
		was_in_match = false
		_set_visible(false)
		return
	if not was_in_match:
		was_in_match = true
		_reset_cum()
		_log("new match start")

	_set_visible(true)
	var seq := api.shell_types()
	v_live = 0
	v_blank = 0
	v_total = seq.size()
	v_seq = []
	for s in seq:
		var t := str(s)
		v_seq.append(t)
		if t == "live":
			v_live += 1
		elif t == "blank":
			v_blank += 1
	_build_hud()


func _build_hud() -> void:
	var live := v_live
	var blank := v_blank
	var total := v_total
	var seq: Array = v_seq
	var order_ok := false
	if mp_mode:
		order_ok = mp_order or mp_known.size() > 0
	else:
		order_ok = seq.size() > 0
	var eff := mode
	if not order_ok and (eff == Mode.NEXT or eff == Mode.FULL):
		eff = Mode.PROB

	var head := str(L["head"]) % [live, blank, total]

	hud_reveal_text = ""
	hud_reveal_suffix = ""
	hud_reveal_squares = false
	hud_sq = []
	match eff:
		Mode.OFF:
			pass
		Mode.PROB:
			if total > 0:
				hud_reveal_text = str(L["prob"]) % int(round(100.0 * float(live) / float(total)))
			else:
				hud_reveal_text = str(L["empty_next"])
		Mode.NEXT:
			if mp_mode and not mp_order:
				var k0 := str(mp_known[0]) if mp_known.size() > 0 else ""
				if k0 != "":
					hud_reveal_text = str(L["next"]) % _shell_name(k0)
				else:
					hud_reveal_text = str(L["next"]) % str(L["unk"])
			elif total > 0:
				if _now() <= reveal_until:
					hud_reveal_text = str(L["next"]) % _shell_name(str(seq[0]))
					if mp_mode:
						hud_reveal_text += "  [%d]" % b_uses
				else:
					if mp_mode:
						hud_reveal_text = str(L["peek_mp"]) % b_uses
					else:
						hud_reveal_text = str(L["peek"])
			else:
				hud_reveal_text = str(L["empty_next"])
		Mode.FULL:
			if mp_mode and not mp_order:
				if mp_known.size() > 0:
					hud_reveal_squares = true
					var kc := []
					for i in range(mp_known.size()):
						var kv := str(mp_known[i])
						kc.append(kv if kv != "" else "?")
					hud_sq = kc
				else:
					hud_reveal_text = str(L["empty_ord"])
			elif total > 0:
				hud_reveal_squares = true
				var copy := []
				for i in range(seq.size()):
					copy.append(str(seq[i]))
				hud_sq = copy
			else:
				hud_reveal_text = str(L["empty_ord"])

	if mp_mode and eff == Mode.NEXT and b_uses <= 0 and _now() > reveal_until:
		hud_reveal_squares = false
		hud_sq = []
		hud_reveal_suffix = ""
		hud_reveal_text = str(L["nopk"])

	if total <= 0 and mp_mode:
		hud_reveal_text = str(L["empty_next"])

	hud_head = head
	var cum_fmt := str(L["cum_mp"] if mp_mode else L["cum"])
	hud_cum = cum_fmt % [cum_live, cum_blank, cum_you, cum_dealer, cum_inv, cum_beer]

	if _now() <= toast_until:
		hud_toast = toast_text
	else:
		hud_toast = ""

	if canvas != null:
		canvas.queue_redraw()


func _shell_name(s: String) -> String:
	if s == "live":
		return str(L["l"])
	if s == "blank":
		return str(L["b"])
	return "?"


func _toast(msg: String, dur: float = 2.0) -> void:
	toast_text = msg
	toast_until = _now() + dur


# ---------------- 输入 ----------------
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	if not event.pressed or event.echo:
		return
	var k: int = event.keycode

	match k:
		KEY_F7:
			_cycle_mode()
		KEY_F8:
			_set_mode(Mode.OFF)
		KEY_F9:
			_set_mode(Mode.PROB)
		KEY_F10:
			_set_mode(Mode.NEXT)
		KEY_F11:
			_set_mode(Mode.FULL)
		KEY_F:
			_use_peek()
		KEY_F6:
			_toggle_hud()
		KEY_F5:
			_rescue_cursor()


func _rescue_cursor() -> void:
	var ok: bool = api.rescue_cursor() if api != null else false
	_log("cursor rescue applied, ok=%s" % str(ok))
	_toast(str(L["cursor"]), 1.2)


func _toggle_hud() -> void:
	hud_enabled = not hud_enabled
	if layer != null:
		layer.visible = hud_enabled and was_in_match
	_toast(str(L["hudon"] if hud_enabled else L["hudoff"]), 1.2)


func _cycle_mode() -> void:
	var next := (mode + 1) % 4
	_set_mode(next)


func _set_mode(m: int) -> void:
	mode = m
	_save_cfg()
	var hint := ""
	if mode == Mode.FULL:
		hint = "　" + str(L["hint_full"])
	elif mode == Mode.NEXT:
		hint = "　" + str(L["hint_next"])
	_toast(str(L["mode"]) % str(L["modes"][mode]) + hint, 2.4)


func _use_peek() -> void:
	if mode != Mode.NEXT:
		return
	if mp_mode and not mp_order:
		return
	var seq: Array = v_seq
	if seq.size() == 0:
		return
	if mp_mode:
		if b_uses <= 0:
			_toast(str(L["nopk"]), 1.8)
			return
		b_uses -= 1
		reveal_until = _now() + 3.0
	else:
		reveal_until = _now() + 3.0
