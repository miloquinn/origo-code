# origo-code（元代码）

面向 HarmonyOS 的原生代码编辑器，基于 ArkUI + UI Design Kit 构建，支持多语言本地离线执行、在线插件市场与 WebAssembly 工具链扩展。应用中文名为**元代码**，包名为 `com.niki.xxcode`。

- **开源仓库**：[github.com/miloquinn/origo-code](https://github.com/miloquinn/origo-code)
- **目标版本**：`v4.2.0` · Target SDK `26.0.0` · 兼容 API `12+`
- **开源协议**：[MIT License](LICENSE)

---

## 核心特性

### 1. HarmonyOS 原生界面与沉浸光感
- **自适应工作区**：手机端使用 `HdsNavigation` + `HdsTabs` 沉浸光感悬浮导航（编辑 / 文件 / 控制台 / 设置）；宽屏平板与 2in1 设备自动切换为常驻导航轨 + 可拖拽文件侧栏 + 编辑区 + 底部控制台。
- **跨版本兼容**：API 23+ 启用系统悬浮材质与动态渐变模糊，API 26+ 在宽屏面板启用 `ImmersiveMaterial`，API 12–22 自动回退至标准 ArkUI 布局与主题表面色。
- **深浅色系统跟随**：支持跟随系统深浅色与多套内置配色主题实时切换。

### 2. 原生编辑体验
- **实时词法高亮**：基于原生 `RichEditor` 与增量行缓存 `HighlightSession`，只局部更新 span 样式，保留系统输入法光标与原生撤销栈。
- **高效编辑辅助**：状态栏实时显示当前 `行 / 列` 与总行数；支持自动缩进、括号/引号智能配对、自动换行切换（设置页）、移动端快捷编码符号工具条（含跨标签与格式化后可逆的 `DocumentHistory` 撤销/重做）。
- **查找、替换与全局跳转**：支持当前文件查找高亮与项目全文搜索，点击结果直接滚动并定位至对应行与匹配片段。
- **草稿会话持久化**：未保存的编辑内容与打开标签在切后台或重启后自动恢复。
- **Markdown 实时预览**：支持宽屏分栏对照与手机端弹出式安全渲染预览。

### 3. 本地多语言离线执行
所有内置运行时随包封装在 `resources/rawfile/runtime`，拦截虚拟域名 `https://origo-runtime.invalid/`，不上传用户代码，每次运行使用独立 Web Worker 与临时环境，支持 `stdin`、命令行参数、手动停止与超时强杀（输出上限 64 Ki 字符 / 2,000 条）：

| 语言 | 运行时版本 | 说明 |
| --- | --- | --- |
| JavaScript | 内置 Web Worker | 支持 `console`、`readline()`、`args` |
| TypeScript | TypeScript 5.9.3 | 单文件实时转译执行（不做类型检查与 Node.js 模块） |
| Python | CPython 3.12.7 / Pyodide 0.27.7 | 随包标准库、`input()`、`sys.stdin`、`sys.argv` |
| Lua | Lua 5.4 / Wasmoon 1.16.0 | 标准库、`io.read`、`io.stdin`、`arg`、临时虚拟文件 |
| SQL | SQLite 3.54.0 | 每次新建内存数据库，支持多语句、事务与触发器（展示前 200 行） |
| C / C++ | 插件 `community.c-wasm` (Clang 22.1.8) | 通过在线插件市场或本地包安装，支持 GNU C17 / C++20 编译运行与 WASI `.wasm` 导出 |

### 4. 在线插件市场 & Obsidian 式插件工作流
- **在线插件市场与极简注册表**：参考 Obsidian 社区插件机制，作者仅需向 `plugins/community-plugins.json` 提交 PR 声明 `owner/repo`，GitHub Action 自动拉取最新 Release 校验并更新 `plugins/catalog.json`；App 支持搜索下载、**检查全部更新** 与 **GitHub `owner/repo` 直装**（BRAT 试用流）。
- **工作区热重载 & 声明式插件设置**：支持扫描工作区 `.origo/plugins/<id>/` 一键热重载开发插件；插件可在 `manifest.json` 声明 `settings`（`toggle` / `text` / `number` / `select`），自动渲染原生设置 Sheet 并持久化到 `data.json`，通过 `api.getSettings()` 注入 Worker。
- **命令面板（`Ctrl+Shift+P`）**：支持模糊搜索编辑器内置命令与所有已启用插件命令，一键触发执行。
- **官方与示例插件**：
  - `community.c-wasm`：Clang 22.1.8 本地 C/C++ 编译运行与 WASI `.wasm` 产物导出
  - `origo.json-tools`：JSON 格式化（支持自定义缩进与键名排序设置）、压缩与语法校验
  - `origo.code-stats`：代码行数、词数与 `TODO/FIXME` 统计
  - `community.hello`：最小命令扩展开发示例
- **脚手架与安全边界**：运行 `python3 scripts/create-plugin.py <id>` 一键生成独立插件仓库与自动发布 Action；宿主执行 ZIP32 包校验、路径穿越拦截、全文件 SHA-256 核验、Worker 隔离与资源租约。

---

## 快速构建与测试

### macOS (zsh / bash)

```bash
source ./env.sh
ohpm install

# 桌面内核与扩展测试
node scripts/core-tests.cjs
node scripts/local-runtime-tests.cjs

# 打包官方插件、生成在线目录并运行插件测试（首次构建 C 插件会下载锁定工具链）
python3 scripts/build-plugin-catalog.py
node scripts/plugin-tests.cjs

# 构建 Debug HAP（自动加载 .signing.local.json 本地签名）
./build.sh
```

### Windows (PowerShell)

```powershell
. .\env.ps1
ohpm install
node scripts/core-tests.cjs
node scripts/local-runtime-tests.cjs
python scripts/build-plugin-catalog.py
node scripts/plugin-tests.cjs
hvigorw --mode module -p product=default -p module=entry@default -p buildMode=debug assembleHap --no-daemon
```

> 签名材料与本机 `.signing.local.json` 不进入 Git，配置说明见 [DEVELOPMENT.md](DEVELOPMENT.md)。

---

## 代码结构与文档索引

- `entry/src/main/ets/pages/CodeEditor.ets`：主工作区页面、标签与多级文件控制
- `entry/src/main/ets/components/CodeEditorView.ets`：原生 `RichEditor` 实时高亮、搜索标注、自动缩进与桥接器
- `entry/src/main/ets/components/layouts/NativeWorkspace.ets`：手机沉浸导航与宽屏自适应布局
- `entry/src/main/ets/core/document/`：`TextDocument`、`DocumentStore`、`DocumentHistory`
- `entry/src/main/ets/core/languages/`：可替换词法分析与增量行缓存
- `entry/src/main/ets/core/extensions/`：原生 ArkTS 扩展宿主 API v1
- `entry/src/main/ets/core/plugins/`：`.origo-plugin` 包协议、ZIP32 预检与在线目录协议
- `entry/src/main/ets/services/`：文件树、本地执行、在线插件市场、草稿持久化、Markdown 渲染与主题服务
- `examples/plugins/`：官方及示例插件源码
- `plugins/catalog.json`：在线插件市场静态目录索引

延伸阅读：[架构现状与演进](docs/ARCHITECTURE.md) · [插件开发标准](docs/PLUGINS.md) · [原生扩展 API](docs/EXTENSIONS.md) · [本地运行指南](docs/LOCAL_RUN.md) · [参与开发](CONTRIBUTING.md) · [第三方声明](THIRD_PARTY_NOTICES.md)
