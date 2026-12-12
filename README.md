# ShellMods — Buckshot Roulette 通用 Mod 框架（ModCore）

一个 autoload，一套语义 API，所有 mod 都挂在它下面。

游戏侧 `override.cfg` 里只有一行：

```ini
[autoload]

ModCore="*D:/.../Buckshot Roulette_windows/_shellmods/core.gd"
```

装 mod = 把文件夹丢进 `_shellmods/mods/`，删 mod = 删文件夹。不用再动 `override.cfg`，不用再为每个 mod 写一套安装脚本。

---

## 免责声明

- 非官方作品，与 Buckshot Roulette 的开发者无关，未获其授权或背书。
- 仅用于单机模式。检测到联机时框架只提供只读数据，所有写入接口直接拒绝。
- 可能造成存档、成就、统计数据异常，使用前请自行备份存档。
- 按现状提供，不作任何担保，使用后果自负。
- 分发物不含任何游戏本体文件，需自备正版游戏。

---

## 目录结构

```
ShellMods/                        ← 这个仓库
├─ install.ps1 / .cmd             安装入口：拷贝 _shellmods + 维护 override.cfg 一行
├─ uninstall.ps1 / .cmd           卸载入口
├─ _shellmods/                    ← 整个会被拷进游戏目录
│  ├─ core.gd                     ModCore 1.1.0，唯一 autoload
│  ├─ api.gd                      BuckshotAPI v1，所有游戏内部名只在这里
│  ├─ mods.json                   各 mod 的启用开关
│  ├─ modcore.log                 统一日志
│  ├─ last_session.json           上次运行快照（版本、能力、加载结果、热键冲突）
│  ├─ manager/                    本地网页管理器（manager.cmd）
│  └─ mods/
│     ├─ shellhud/  hud.gd  + mod.json + mod.api.json    1.1.0  弹仓 HUD
│     └─ trainer/   trainer.gd + mod.json + mod.api.json 0.2.0  修改器
└─ docs/
```

## 安装

1. 关掉游戏。
2. 双击 `install.cmd`（或 `powershell -ExecutionPolicy Bypass -File install.ps1 -GameDir "D:\...\Buckshot Roulette_windows"`）。
3. 脚本会：备份 `override.cfg` → 拷贝 `_shellmods` → 写入唯一的 `ModCore=` 行 → 清掉旧的 `ShellHUD` / `ShellHUD_Trainer` 目录与它们的 autoload 行（`-KeepLegacy` 可保留）。
4. 进游戏：HUD 直接出现在左下角，`F1` 开修改器。

首次安装会保留你原有的 `mods.json`（启用开关不重置）。

## 卸载

`uninstall.cmd`：删掉 `ModCore=` 那一行（`[autoload]` 空了就整段删掉），再删 `_shellmods`。`-KeepMods` 只删核心文件、保留 `mods/`。

---

## 写一个 mod

```
_shellmods/mods/mymod/
├─ mod.json
├─ mod.api.json
└─ mymod.gd
```

`mod.json`：

```json
{
  "id": "mymod",
  "name": "My Mod",
  "version": "0.1.0",
  "entry": "mymod.gd",
  "api_version": 1,
  "requires": ["health", "shell"],
  "default_enabled": true
}
```

`mod.api.json`（声明文件，管理器只认这个）：

```json
{
  "api": "shellmods",
  "api_version": 1
}
```

声明只是"我按 ShellMods API 写的"这句承诺，不做哈希、不做签名；能不能跑由游戏内日志和 `last_session.json` 判断。

入口脚本就是一个 `Node`（`extends Node`）。ModCore 会 `load(entry).new()` 后挂到场景树，脚本里这样拿 API：

```gdscript
extends Node

func _ready() -> void:
    var core = get_parent()
    var api = core.api
    if not api.feature("item"):
        core.mod_log("mymod", "this build lacks item access")
        return
    api.set_hp(api.SIDE_DEALER, 1)

func _process(delta: float) -> void:
    pass

func _input(event: InputEvent) -> void:
    pass
```

规则：

- **只能通过 `api` 访问游戏**，不要在 mod 里写死游戏节点路径或字段名。这条一破，框架"游戏改了只更新 API"的承诺就失效。
- 用 `api.feature("...")` 判断能力，探测失败要显式退出并记日志，不要静默降级（GDScript 没有 try/catch，全靠 `has()` / `has_method()` / `is_instance_valid()` 前置检查）。
- 热键写在 `HOTKEYS` 常量里（`const HOTKEYS := [KEY_F1]`），ModCore 会检查 mod 之间以及和游戏 `InputMap` 的冲突，结果写进 `last_session.json`。
- 日志统一走 `core.mod_log(id, msg)`，不要自己开文件。

## API v1 能力

| 分组 | 方法 |
| --- | --- |
| 状态 | `ready()` `is_multiplayer()` `features()` `feature(name)` |
| 血量 | `hp(side)` `set_hp(side, v)` `max_hp()` `lock_hp(v)` `unlock_hp()` `locked()` `is_final_round()` `kill_dealer()` |
| 弹仓 | `shell_count()` `shell_types()` `shell_type(i)` `shell_set(i, t)` `shell_flip(i)` `shell_set_all(t)` `shell_set_range(a, b, t)` `sync_dealer_known()` `sync_dealer_known_all()` `eject_shell()` |
| 道具 | `grant_item(id)` `trigger_item(id)` `use_medicine()` `saw_off()` `cuff_dealer()` |
| 统计 | `beer_drank()` `ejects()` `is_beer_eject()` |
| 交互 | `freeze_interaction(on)` `set_mouse_visible(on)` `rescue_cursor()` |
| 联机只读 | `mp_active()` `mp_sequence_visible()` `mp_sequence_in_shotgun()` `mp_length_on_outcome()` `mp_shooter_shell()` `mp_shell_to_eject()` `mp_round_index()` `mp_phone()` `mp_props()` `mp_prop_state(p)` `mp_item_active_id()` `mp_item_kind(p)` |

`side` 用 `api.SIDE_PLAYER` / `api.SIDE_DEALER`。`grant_item` 失败码：`-1` 通用失败、`-2` 格子满、`-3` 缺资源。

`features()` 返回的键：`health` `shell` `item` `stats` `mp_read` `turn` `camera`（`camera` 目前恒为 `false`，自由视角待办中）。

## 管理器（游戏外，本地网页）

双击 `_shellmods\manager\manager.cmd`，会起一个**只监听 127.0.0.1** 的小服务（默认 `8787`，被占用就顺延到 `8800`），并打开浏览器：

- 列出所有 mod，开关即写 `mods.json`（下次启动游戏生效）
- 拖入 zip 一键导入；只接受带 `mod.api.json` 声明的 mod（缺声明 → 未声明，`mod.json` 不全 → 损坏，没有 `mod.json` → 未知 mod，都不给导入，但仍在列表里标出来）
- 删除 mod、安装 / 修复 / 卸载框架（只动 `override.cfg` 的 `ModCore` 行）
- 读 `last_session.json` 显示上次能力、加载失败原因、热键冲突
- 日志尾部 + 关键词过滤、启动游戏、打开目录

界面是深色玻璃拟态：背景是一层 WebGL 动态环境光（暗红主调 + 冷蓝侧光缓慢流动），上面叠淡网格、暗角和噪点；卡片是半透明玻璃，顶部一条扫描高光。页头右上角是框架状态 pill 和「深色 / 浅色」主题按钮，选择记在浏览器 `localStorage`。页头、页脚这些直接压在背景上的字会跟着背景实时亮度自动加深或提亮，并叠一层很淡的文字阴影，光带扫过时也不掉对比度。删除 mod 用页面内的模态确认框：背景加 8px 高斯模糊，对话框从 0.8 弹性弹入，取消或点遮罩时回缩到 0.9 并淡出，模糊同时收回；竖向滚动条槽位常驻，弹窗锁滚动时整页不会横向跳动。玻璃边缘会跟着动态背景泛光：每块玻璃的四条边各取身后背景的颜色，光带扫到哪条边，哪条边就亮起同色的细边线和向外渐隐的光晕，光带离开后淡回近乎无色；浅色主题下更淡。浏览器不支持 WebGL 或系统开启「减少动态效果」时没有动态背景，边缘保持普通细边。

安全：只绑回环；每次启动生成一次性 token，写操作必须带 `X-ModCore-Token`；服务常驻托盘，右键「退出」。重复双击 `manager.cmd` 只会再开一个浏览器页面。

稳定性：监听器被瞬断（连接被重置、系统休眠后旧连接失效）会自己重建并继续服务，重建时间记在 `/api/health` 的 `recovered_at`；托盘退出立即结束进程，不再等后台线程。`manager.cmd` 若发现旧实例进程还在但端口无响应，会强杀旧进程后重新起一个。

旧的 WinForms 窗口保留在 `manager-legacy.cmd`，作为备用。

不做运行中实时联动（那需要进程间通信），也不做在线下载。

## 版本

| 组件 | 版本 | 说明 |
| --- | --- | --- |
| ModCore | 1.1.0 | 框架本体，暂不对外发布 |
| API | 1 | `mod.json` 的 `api_version` 对齐这里 |
| ShellHUD | 1.1.0 | 迁入框架，Nexus 现有页面更新 |
| ShellHUD Trainer | 0.2.0 | 九项功能不变，全面走 API |

适配游戏 2.2.0.6 / Godot 4.1.1。游戏更新后先看 `last_session.json` 的 `features` 与 `modcore.log`，能修的在 `api.gd` 里修。

## 第三方资源

`_shellmods/manager/vendor/color4bg.ambient-light.min.js` 取自 [color4bg.js](https://github.com/winterx/color4bg.js)，MIT 许可，版权归 (c) 2025 winterx，许可原文见 `vendor/LICENSE-color4bg.txt`。只调用其 `AmbientLightBg` 预设渲染背景，未改动源码。系统开启「减少动态效果」时跳过该动画，退回纯 CSS 背景。

## 许可

GPL-3.0-only，见 `LICENSE`。
