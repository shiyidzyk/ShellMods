# manager-ui

ShellMods 管理器的前端源码。界面用 React 和 [Glisse](https://github.com/0kzh/glisse) 写成。

打包后生成 `_shellmods/manager/` 下的三个文件，本地服务只发这三个文件：

| 产物 | 来源 |
| --- | --- |
| `index.html` | `index.html`（原样复制） |
| `style.css` | `style.css` |
| `app.js` | `main.jsx` 以及它引用到的 React、Glisse |

这三个文件已经提交，使用管理器不需要 Node。只有改界面时才需要重新打包：

```
npm install
npm run build
```

## 文件

- `main.jsx`：整个界面和与本地服务交互的逻辑
- `style.css`：页面布局，以及 Glisse 没有对应组件的部分（标签、mod 列表、日志区、导入区、提示条）
- `index.html`：页面模板，含设置主题的那几行
- `build.mjs`：打包脚本

## 改界面时注意

- 按钮、开关、输入框、下拉、卡片、弹窗用 Glisse 的组件，不要自己给它们加背景、边框或阴影。
- 不要给 `html` 加 `scrollbar-gutter`。Glisse 的弹窗打开时会补一段右边距来抵消滚动条，两者叠加会让页面横向跳动。
- `node_modules/` 不提交，也不随 `_shellmods` 拷进游戏目录，所以本文件夹放在仓库根目录。
- 整页右键菜单用 Glisse 的 `ContextMenu`：页面一份（`pageMenuItems`），每个 mod 行再各一份（`modMenuItems`），内层先触发并 `preventDefault()`，外层看到 `defaultPrevented` 就不再开自己的菜单。`onContextMenu` 里给输入框、日志区 `preventDefault()` 是为了放行浏览器自带菜单（要复制粘贴）。
- 行数这种「几个里选一个」用 `SegmentedControl`，别用 `Select`：`Select` 弹的是浏览器自己的列表，方角白边、深色下还会白底白字，跟玻璃风格接不上。
- 所有二次确认都走同一个 `askConfirm()` → `Dialog`（删除 mod、卸载框架、覆盖导入），不要用 `window.confirm`：浏览器自带的确认框样式跟界面完全不搭，而且会拦住整个页面。
- Glisse 1.0.2 **没有 toast / 通知组件**，顶部提示条是用 `Glass` 自己搭的（`.toast-wrap` 挂在吸顶顶栏下面，跟着顶栏一起停在顶部），显示 2 秒后自动收起。

## 第三方组件

| 组件 | 版本 | 许可 |
| --- | --- | --- |
| React、React DOM | 18.3.1 | MIT |
| Glisse | 1.0.2 | MIT |
| esbuild（仅打包时用） | 0.25.x | MIT |
