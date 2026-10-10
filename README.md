# origo-code（元代码）

只面向 HarmonyOS 的原生代码编辑器。仓库原名 xxcode，应用中文名为元代码，包名保留 `com.niki.xxcode`。

当前重构采用 ArkUI + UI Design Kit。手机使用系统沉浸光感悬浮导航；宽屏窗口使用文件侧栏、编辑区和底部控制台。目标 SDK 26.0.0，兼容 API 12，新材质按系统版本与设备能力启用。

## 当前可用能力

- 原生 RichEditor 编辑与实时词法高亮，收起键盘即可阅读，按文档缓存分析结果。
- 多文件标签、内部工作区文件列表、新建、打开、保存、导入、导出与搜索。
- 系统深浅色跟随、手动主题选择与偏好保存；编辑、高亮、菜单、Sheet 和系统栏统一切换。
- 本地 JavaScript 执行与控制台；其他语言沿用远程执行服务，依赖服务可用性。
- 自有原生扩展 API v1：命令、语言定义、语言提供器与版本化文档编辑。内置文本工具可从“更多 → 扩展命令”运行。

动态插件安装、脚本隔离、补全、LSP、大文件可编辑视口、跨标签撤销和 Markdown 排版预览尚未实现；工作区目录树也仍需继续完善。

## 开发

在 DevEco Studio 打开工程。Windows 命令行：

```powershell
. .\env.ps1
ohpm install
node scripts/core-tests.cjs
hvigorw --mode module -p product=default -p module=entry@default -p buildMode=debug assembleHap --no-daemon
```

签名材料与本机配置不进入 Git。工具环境、签名和模拟器检查见 [DEVELOPMENT.md](DEVELOPMENT.md)。

## 代码与贡献入口

- `entry/src/main/ets/components`：原生界面与实时高亮编辑器。
- `entry/src/main/ets/core/document`：文档模型与共享会话。
- `entry/src/main/ets/core/languages`：可替换语言分析与增量行缓存。
- `entry/src/main/ets/core/extensions`：命令注册与扩展宿主。
- `entry/src/main/ets/extensions`：随应用编译的 ArkTS 扩展。
- `entry/src/main/ets/services`：文件、主题、搜索、运行等服务；旧业务继续逐步迁移。

[架构现状与性能限制](docs/ARCHITECTURE.md) · [扩展 API](docs/EXTENSIONS.md) · [参与开发](CONTRIBUTING.md)

MIT License。原作者 Niki。
