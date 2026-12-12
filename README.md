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
├─ manager-ui/                    管理器前端源码（React + Glisse），打包产物在 _shellmods/manager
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

安全：只绑回环；每次启动生成一次性 token，写操作必须带 `X-ModCore-Token`；服务常驻托盘，右键「退出」。重复双击 `manager.cmd` 只会再开一个浏览器页面。

删除 mod 用 Glisse 的确认弹窗，不调用浏览器自带的确认框；删除 mod、卸载框架、覆盖导入都用同一个弹窗，弹窗打开时页面不会横向跳动。

操作结果（导入成功 / 失败、装完框架之类）以提示条显示：出现在吸顶顶栏正下方，2 秒后自动收起，红字表示失败。

右键菜单：页面上的右键换成 Glisse 的玻璃菜单（空白处是页面操作，mod 行上是启停 / 删除），不再弹浏览器自带的菜单；输入框和日志区仍保留浏览器菜单，方便复制粘贴。代价是这个页面上的浏览器扩展（翻译、广告拦截之类）的右键项也用不了了。

外观：界面用 React + [Glisse](https://github.com/0kzh/glisse)（Apple 风格的 Liquid Glass 组件库）写成，玻璃材质的按钮、开关、输入框、下拉、卡片和弹窗都由它绘制。默认深色，右上角按钮可切浅色（选择记在浏览器本地）；顶栏在页面滚动时停在顶部；背景是静止的淡彩渐变。

源码在仓库根目录的 `manager-ui/`，打包后生成 `_shellmods/manager/` 下的 `index.html`、`style.css`、`app.js`，这三个文件已经提交，**使用管理器不需要 Node**。只有改界面时才需要重新打包：

```
cd manager-ui
npm install
npm run build
```

稳定性：监听器被瞬断（连接被重置、系统休眠后旧连接失效）会自己重建并继续服务，重建时间记在 `/api/health` 的 `recovered_at`；托盘退出立即结束进程，不再等后台线程。`manager.cmd` 若发现旧实例进程还在但端口无响应，会强杀旧进程后重新起一个。

旧的 WinForms 窗口保留在 `manager-legacy.cmd`，作为备用。

不做运行中实时联动（那需要进程间通信），也不做在线下载。

## 版本

| 组件 | 版本 | 说明 |
| --- | --- | --- |
| ModCore | 1.1.0 | 框架本体 |
| API | 1 | `mod.json` 的 `api_version` 对齐这里 |
| ShellHUD | 1.1.1 | 框架内置示例 mod，声明依赖 `health` / `shell` / `item` 三项能力 |
| ShellHUD Trainer | 0.2.0 | 九项功能不变，全面走 API |

适配游戏 2.2.0.6 / Godot 4.1.1。游戏更新后先看 `last_session.json` 的 `features` 与 `modcore.log`，能修的在 `api.gd` 里修。

## 许可

GPL-3.0-only，见 `LICENSE`。