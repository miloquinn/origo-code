# origo-code（元代码）

只面向 HarmonyOS 的原生代码编辑器。仓库原名 xxcode，应用中文名为元代码，包名保留 `com.niki.xxcode`。

当前重构采用 ArkUI + UI Design Kit。手机使用系统沉浸光感悬浮导航；宽屏窗口使用文件侧栏、编辑区和底部控制台。目标 SDK 26.0.0，兼容 API 12，新材质按系统版本与设备能力启用。

## 当前可用能力

- 原生 RichEditor 编辑与实时词法高亮，收起键盘即可阅读，按文档缓存分析结果。
- 多文件标签、内部工作区文件列表、新建、打开、保存、导入、导出与搜索。
- 系统深浅色跟随、手动主题选择与偏好保存；编辑、高亮、菜单、Sheet 和系统栏统一切换。
- JavaScript、TypeScript、Python、Lua 与 SQL 本地离线执行，支持标准输入、参数、手动停止、超时停止与控制台。
- 自有原生扩展 API v1：命令、语言定义、语言提供器与版本化文档编辑。内置文本工具可从“更多 → 扩展命令”运行。
- 可安装插件 API v1：本地导入 .origo-plugin 包，预览权限、安装或替换、启用、停用与卸载；插件可以添加命令、语言高亮、运行器和可导出的编译产物。
- C / C++ 示例插件提供 Clang 22.1.8 / GNU C17、GNU C++20 单文件本地编译、运行与 WASI Preview 1 WebAssembly 导出，工具链随插件提供。

在线插件下载、VS Code VSIX 兼容、补全、LSP、大文件可编辑视口、跨标签撤销和 Markdown 排版预览尚未实现；工作区目录树也仍需继续完善。

Python 使用内置 CPython 3.12.7 / Pyodide 0.27.7，支持随包标准库，不支持安装第三方包或访问工作区；TypeScript 使用内置 5.9.3 转译器执行单文件脚本，不提供类型检查或 Node.js 模块。每次运行创建独立的 Worker，运行文件为临时文件，输出最多 64 Ki 字符 / 2,000 条。

Lua 使用 Wasmoon 1.16.0 / Lua 5.4，支持标准库、io.read / io.stdin、arg 和临时文件。SQL 使用 SQLite 3.54.0，每次创建新的内存数据库，支持多语句和事务，最多显示 200 行查询结果。使用方法和示例见 [本地运行指南](docs/LOCAL_RUN.md)。

## 开发

在 DevEco Studio 打开工程。Windows 命令行：

```powershell
. .\env.ps1
ohpm install
node scripts/core-tests.cjs
node scripts/local-runtime-tests.cjs
hvigorw --mode module -p product=default -p module=entry@default -p buildMode=debug assembleHap --no-daemon
```

签名材料与本机配置不进入 Git。工具环境、签名和模拟器检查见 [DEVELOPMENT.md](DEVELOPMENT.md)。

## 代码与贡献入口

- `entry/src/main/ets/components`：原生界面与实时高亮编辑器。
- `entry/src/main/ets/core/document`：文档模型与共享会话。
- `entry/src/main/ets/core/languages`：可替换语言分析与增量行缓存。
- `entry/src/main/ets/core/extensions`：命令注册与扩展宿主。
- `entry/src/main/ets/core/plugins`：外部插件包协议、归档预检和贡献项适配。
- `entry/src/main/ets/extensions`：随应用编译的 ArkTS 扩展。
- `entry/src/main/ets/services`：文件、主题、搜索、运行等服务；旧业务继续逐步迁移。

[架构现状与性能限制](docs/ARCHITECTURE.md) · [插件开发标准](docs/PLUGINS.md) · [原生扩展 API](docs/EXTENSIONS.md) · [参与开发](CONTRIBUTING.md)

项目代码采用 MIT License，原作者 Niki。内置运行环境的许可、版本和源码入口见 [第三方声明](THIRD_PARTY_NOTICES.md)。
