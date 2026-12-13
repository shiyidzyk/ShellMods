# ShellMods

Buckshot Roulette 的 Mod 框架（ModCore）与本地网页管理器。

- 游戏侧只用一个 autoload：`override.cfg` 里一行 `ModCore=`，指向 `_shellmods/core.gd`。
- 所有游戏内部节点名、字段名集中在 `_shellmods/api.gd`（ShellMods API v1），mod 只调用 API。
- 装 mod = 把文件夹放进 `_shellmods/mods/`；启停由 `mods.json` 控制，不需要改 `override.cfg`，也不需要每个 mod 自带安装脚本。

适用游戏：Buckshot Roulette **2.2.0.6**（Steam / Windows）　｜　引擎：Godot 4.1.1
平台：仅 Windows（安装脚本为 PowerShell，管理器是本地 PowerShell 服务）

---

## 免责声明

- 非官方作品，与 Buckshot Roulette 的开发者、发行方及 Steam 无隶属、合作或背书关系，未获授权。
- 分发物不含任何游戏本体文件、美术、音频或存档，使用需自备正版游戏。
- 属于注入式修改（autoload）：可能造成游戏崩溃、存档 / 成就 / 统计异常。使用前请备份存档，风险自负。
- 联机对局中，框架与 mod 只读取本机内存中已有的数据，写操作一律被拒绝（返回 `false` 或 `-1`），只有 `mp_*` 只读接口可用。联机使用可能与同桌玩家的预期不符或违反平台规则，是否使用由你判断并承担后果。
- 按现状提供，不提供任何明示或默示担保。

---

## 安装

1. 关闭游戏。
2. 双击 `install.cmd`；或手动执行 `powershell -ExecutionPolicy Bypass -File install.ps1 -GameDir "<游戏目录>\Buckshot Roulette_windows"`。
3. 脚本做的事：备份 `override.cfg` → 把 `_shellmods/` 拷进游戏目录 → 写入唯一一行 `ModCore=` → 移除旧版独立 mod（`ShellHUD`、`ShellHUD_Trainer`）的目录与它们的 autoload 行（加 `-KeepLegacy` 则保留）。
4. 启动游戏：`_shellmods/mods/` 里启用的 mod 会被加载。

本仓库只含框架，不提供任何 mod：装完框架游戏里不会有可见变化，mod 需自行安装（把文件夹放进 `_shellmods/mods/`，或用管理器导入 `.zip`）。

重复安装时已有的 `mods.json` 不会被覆盖，启用状态保留。

## 卸载

运行 `uninstall.cmd`：删掉 `override.cfg` 中的 `ModCore=` 行（`[autoload]` 因此变空时整段删除），再删 `_shellmods/`。加 `-KeepMods` 只删框架文件，保留 `mods/`。

## 目录结构

```
ShellMods/
├─ install.ps1 / install.cmd        安装
├─ uninstall.ps1 / uninstall.cmd    卸载
├─ _shellmods/                      整个目录会被拷进游戏目录
│  ├─ core.gd                       ModCore 1.2.0，唯一的 autoload
│  ├─ api.gd                        ShellMods API v1
│  ├─ mods.json                     各 mod 的启用开关
│  ├─ modcore.log                   统一日志（运行期生成）
│  ├─ last_session.json             上次运行快照，能力状态变化时写入（运行期生成）
│  ├─ manager/                      本地网页管理器
│  │  ├─ manager.cmd                启动入口，打开常驻控制台窗口
│  │  ├─ server.ps1                 本地服务
│  │  ├─ manager.ps1                旧 WinForms 界面的实现
│  │  ├─ index.html / style.css / app.js   已打包的前端
│  │  ├─ game.txt                   可选：从仓库副本启动时指定游戏目录
│  │  └─ manager-legacy.cmd         旧的 WinForms 界面（备用）
│  └─ mods/                         放 mod 的目录，本仓库内为空
├─ manager-ui/                      管理器前端源码（React + Glisse）
└─ docs/                            截图
```

## 管理器

双击 `_shellmods\manager\manager.cmd`：打开一个常驻的控制台窗口，同时启动只监听 `127.0.0.1` 的服务（默认端口 `8787`，被占用时顺延，最多到 `8800`），并打开浏览器。

窗口里先打印说明：这个窗口由谁拉起、服务用来做什么、关掉它会怎样；随后是数字菜单：

| 选项 | 作用 |
| --- | --- |
| `1` | 打开管理页面 |
| `2` | 进入控制台 |
| `3` | 重启服务 |
| `4` | 启动游戏 |
| `5` | 查看 `modcore.log` 末尾 30 行 |
| `0` | 停止服务并退出 |
| `h` | 重看说明 |

控制台里的命令中英等价，英文不区分大小写：

| 命令 | 作用 |
| --- | --- |
| `帮助` / `help` | 列出全部命令 |
| `状态` / `status` | 端口、令牌、运行时长、请求数、mod 数量、游戏是否在运行 |
| `端口` / `port`、`令牌` / `token` | 分别打印端口、带令牌的页面地址 |
| `打开` / `open` | 用浏览器打开管理页面 |
| `列表` / `mods` | 列出 `mods/` 下的 mod 与启停状态 |
| `日志 [N]` / `log [N]` | 打印 `modcore.log` 末尾 N 行，默认 30 |
| `持续输出 游戏 [关键词]` / `tail game [关键词]` | 实时滚动 `modcore.log`（游戏与 mod 日志） |
| `持续输出 网页 [关键词]` / `tail web [关键词]` | 实时滚动 `server.log`（管理器服务日志） |
| `游戏` / `game` | 启动游戏 |
| `重启` / `restart` | 重启服务，会开一个新窗口 |
| `菜单` / `menu` | 回到数字菜单 |
| `退出` / `quit` | 停止服务并关闭窗口 |

持续输出只由 `Ctrl+C` 停止，其它按键不会打断；停下后服务继续运行。关键词可选，只显示包含该词的行。非输出状态下按 `Ctrl+C` 会暂停输入并给出两个选项：`1` 返回菜单（服务继续）、`2` 终止服务并关闭窗口。

关窗口等于停止服务：页面随之无法访问，`mods/` 与 `mods.json` 不受影响。需要常驻就最小化窗口，或右键任务栏托盘图标退出。检测到已有实例在运行时，新窗口只打开管理页面，提示后自动关闭，不会起第二个服务。

可以做的事：

- 列出 `mods/` 下的 mod，开关即写 `mods.json`，**下次启动游戏生效**。
- 导入 `.zip`：包内必须有 `mod.json` 与 `mod.api.json`，且 `mod.api.json` 的 `api` 为 `shellmods`、`api_version` 为 `1`；不合规的包直接拒绝，不会写进 `mods/`。已经放进 `mods/` 但缺声明或声明不符的 mod 仍会列出，并标注原因。
- 删除 mod、安装 / 修复 / 卸载框架（只改动 `override.cfg` 里的 `ModCore=` 行）。
- 查看 `last_session.json`：上次的能力快照、各 mod 加载结果与原因、热键冲突。快照只在「至少一项能力可用、且状态相对上次发生变化」时写入，退出游戏不会把它刷成全部不可用。
- 查看 `modcore.log` 尾部并按关键词过滤、启动游戏、打开游戏目录或 `mods/` 目录。

安全模型：只绑回环地址；每次启动生成一次性 token，写操作必须携带 `X-ModCore-Token` 请求头。`server.log` 只记录写操作与非 200 响应（`/api/state` 这类轮询不记），超过 1 MB 转存为 `server.log.old`，只保留一份。退出时删除 `session.json`，不留失效会话。

改界面时才需要 Node：

```
cd manager-ui
npm install
npm run build
```

打包产物已提交在 `_shellmods/manager/` 下，使用管理器本身不需要安装 Node。

## 写一个 mod

```
_shellmods/mods/mymod/
├─ mod.json
├─ mod.api.json
└─ mymod.gd
```

### mod.json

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

| 字段 | 说明 |
| --- | --- |
| `id` | 唯一标识；经管理器导入时校验为字母、数字、下划线、点、短横线，1–64 字符（手动拷入目录不做校验） |
| `name` | 显示名 |
| `version` | 你的版本号，只用于显示与日志 |
| `entry` | 入口脚本，相对 mod 目录 |
| `api_version` | 必须为 `1`，与框架的 `API_VERSION` 不一致时该 mod 不加载 |
| `requires` | 需要的 API 能力名，见下文「API v1」 |
| `default_enabled` | `mods.json` 里没有记录时默认是否启用 |

`requires` 的语义：这些能力**没就绪时 mod 不加载，但会记为待加载状态**。ModCore 在启动时 API 通常还未就绪（要进入对局才能读到游戏数据），等 `features()` 里出现所需能力后会自动重试加载；能力始终不出现，则在 `last_session.json` 里留下 `missing features: ...`。

### mod.api.json

```json
{
  "api": "shellmods",
  "api_version": 1
}
```

这是**兼容性声明**，用途只有一个：告诉管理器「这个 mod 是按 ShellMods API v1 写的」，管理器据此决定是否允许导入、是否把版本不符的包拒掉。

它**不是**签名、也不是完整性校验，不包含哈希，不证明 mod 的来源或安全性。安装第三方 mod 前请自行确认来源。

### 入口脚本

入口是一个 `Node`，由 ModCore `load(entry).new()` 后挂到场景树，因此 `get_parent()` 就是 ModCore：

```gdscript
extends Node

var core
var api

func _ready() -> void:
    core = get_parent()
    api = core.api
    if not api.feature("shell"):
        core.mod_log("mymod", "shell capability missing, stop")
        return

func _process(delta: float) -> void:
    pass

func _input(event: InputEvent) -> void:
    pass
```

### 规则

- **只通过 `api` 访问游戏**。在 mod 里写死游戏节点路径或字段名，等于把这个 mod 和具体游戏版本绑死：游戏更新后框架无法代为修复，需要你自行修改。
- 用 `api.feature("<name>")` 判断能力，缺能力时显式退出并写日志。GDScript 没有 `try/catch`，做前置检查用 `has()`、`has_method()`、`is_instance_valid()`。
- 热键声明在 `const HOTKEYS := [KEY_F1]`，ModCore 会检查 mod 之间以及与游戏 `InputMap` 的冲突，结果写入 `last_session.json` 的 `hotkey_conflicts`。
- 日志用 `core.mod_log(id, msg)`，会带上 mod id 写入 `modcore.log`；不要自己在 mod 目录里另开日志文件。

## API v1

| 分组 | 方法 |
| --- | --- |
| 状态 | `ready()` `is_multiplayer()` `features()` `feature(name)` |
| 血量 | `hp(side)` `set_hp(side, v)` `max_hp()` `lock_hp(side, v)` `unlock_hp(side)` `locked(side)` `is_final_round()` `kill_dealer()` |
| 弹仓 | `shell_count()` `shell_types()` `shell_type(i)` `shell_set(i, kind)` `shell_flip(i)` `shell_set_all(kind)` `shell_set_range(kind, from, count)` `sync_dealer_known(i, known)` `sync_dealer_known_all(known)` `eject_shell()` |
| 道具 | `item_ids()` `item_label(id)` `item_count(name)` `grant_item(id)` `trigger_item(id)` `use_medicine()` `saw_off(on)` `cuff_dealer(on)` |
| 统计 | `beer_drank()` `ejects()` `is_beer_eject()` |
| 交互 | `freeze_interaction(on)` `set_mouse_visible(on)` `rescue_cursor()` |
| 联机只读 | `mp_active()` `mp_sequence_visible()` `mp_sequence_in_shotgun()` `mp_length_on_outcome()` `mp_shooter_shell()` `mp_shell_to_eject()` `mp_round_index()` `mp_phone()` `mp_props()` `mp_prop_state(p)` `mp_item_active_id()` `mp_item_kind(p)` |

- `side` 取 `api.SIDE_PLAYER` 或 `api.SIDE_DEALER`；`kind` 取 `"live"` 或 `"blank"`。
- `shell_set_range(kind, from, count)` 的 `count` 取负值表示一直改到末尾；`shell_set_all(kind)` 等同于改整条弹仓。
- `grant_item(id)` 成功时返回落到的格子序号，失败返回负值：`-1` 通用失败、`-2` 格子已满、`-3` 缺少资源。
- `item_count(name)` 返回玩家侧该类道具的数量，联机恒为 0。
- `features()` 的键：`health`、`shell`、`item`、`stats`、`mp_read`、`turn`、`camera`。`camera` 在当前版本恒为 `false`（未实现自由视角）。
- 联机对局中写操作一律被拒绝：布尔返回的方法返回 `false`，`shell_set_all`、`shell_set_range`、`grant_item` 返回 `-1`，`shell_flip` 返回未改动的值；只有 `mp_*` 只读方法可用。

## 版本与适配

| 组件 | 版本 |
| --- | --- |
| ModCore | 1.2.0 |
| ShellMods API | v1（`mod.json` 的 `api_version` 对齐此值） |

游戏版本变化后：先看 `last_session.json` 的 `features` 与 `modcore.log`，字段缺失一般在 `api.gd` 内修复，只调用 API 的 mod 不需要改动。

## 已知限制

- 只适配 2.2.0.6 + Godot 4.1.1，其它游戏版本未验证；游戏更新后需先更新 `api.gd`，在此之前相关 mod 会被标记为缺能力而不加载。
- 只支持 Windows。
- 联机对局只提供本机已有的只读数据，不改变、也不校验联机状态。
- 不校验 mod 内容与来源；`mod.api.json` 仅表示 API 版本兼容。
- 安装脚本只替换 `[autoload]` 段里 `ModCore`、`ShellHUD`、`Trainer` 三行，其它行原样保留；但两个工具先后改写同一个 `override.cfg` 时彼此感知不到，可能互相覆盖，安装完请确认游戏目录里的 `override.cfg` 内容。

## 相关项目

- [ShellHUD](https://github.com/shiyidzyk/ShellHUD) — 基于本框架的 HUD，显示血量、弹仓序列与道具事件。
- [ShellHUD Trainer](https://github.com/shiyidzyk/ShellHUD-Trainer) — 基于本框架的单机修改器（血量 / 弹仓 / 道具）。

## 许可

GPL-3.0-only，全文见 `LICENSE`。
