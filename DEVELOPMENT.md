# origo-code（元代码）Windows 开发

在 DevEco Studio 中打开 `F:\code\origo-code`，等待工程同步和 OHPM 依赖安装。应用包名仍为 `com.niki.xxcode`，应用显示名仍为“元代码”；仓库迁移不改变已发布应用身份。

PowerShell 构建：

```powershell
cd F:\code\origo-code
. .\env.ps1
ohpm install
hvigorw --mode module -p product=default -p module=entry@default -p buildMode=debug assembleHap --no-daemon
```

脚本从 DevEco 的标准路径和 Windows 安装注册表检测工具目录，也可传入 `-DevEcoHome`。环境只作用于当前 PowerShell 会话。依赖由 OHPM 管理。

华为应用市场发布包使用 Release 模式构建 APP：

```powershell
hvigorw --mode project -p product=default -p buildMode=release assembleApp --no-daemon
```

上传产物位于 `build/outputs/default/origo-code-default-signed.app`。构建前配置本机 release 签名，并核对 `AppScope/app.json5` 的版本名和递增版本码。

仓库不保存签名证书、私钥、签名密码、Mac 本地 SDK 路径或构建缓存。`hvigorfile.ts` 可加载受 Git 忽略保护的 `.signing.local.json`，按 debug/release 选择本机签名；不存在此文件时维持原有未签名构建。签名材料与使用说明位于 `F:\Certs\projects\origo-code\harmonyos\README.md`。复制本机配置到其他设备前，需要同步对应的证书、P12 和完整 DevEco `material` 树并修正路径。不要将本机配置提交到 Git。目标 SDK 已升级为本机安装的 `26.0.0`，兼容版本保留 `5.0.0(12)`。

迁移保留了主分支的非敏感提交历史，以及 Mac 上尚未提交的源码和测试改动。含签名材料的原历史仅在 Mac 本地备份中保留，迁移后提交哈希会改变。

## 原生界面与沉浸光感

`NativePage` 统一标题栏、主题和系统栏；`NativeWorkspace` 按实际容器宽度切换手机标签和大屏侧栏（840 vp）。手机悬浮导航包含编辑、文件、控制台和设置，顶部原生小标题随当前标签切换。设置标签与独立设置页面共用 `SettingsContent`，字体、行高和行号修改立即同步到编辑器。编辑区统一使用 ArkUI `RichEditor` 实时高亮，收起键盘即可阅读，设置使用原生 Select、Slider、Toggle，运行配置和模板预览使用系统 Sheet，文件操作使用系统 Menu。

API 20 及以上的工作区与二级页面使用 UI Design Kit `HdsNavigation`；API 23 及以上启用 HDS 系统小标题，API 20–22 使用兼容标题，较低版本使用 ArkUI `Navigation` 标准标题。编辑页的保存、运行、更多使用系统 Symbol 图标，直接放入原生标题栏菜单，不再占用单独的文字操作行。HDS 顶栏与菜单按钮通过 `systemMaterialEffect` 使用沉浸光感材质，手机悬浮导航通过 `HdsTabs.barFloatingStyle` 使用同一套系统材质。模块元数据 `ohos.arkui.UIMaterial.state=enable` 开启应用材质。效果跟随系统材质策略和算力等级，旧系统使用标准 ArkUI 导航和标签，不调用新材质接口。编辑正文保留清晰的主题背景。

设置中的字号、行高和行号附带原生代码预览；滑块操作结束时保存，返回设置时重新读取偏好。API 20 且支持完整 HDS 组件时，快捷入口和版本信息使用 `HdsListItemCard`；大屏设置内容居中并限制为 760 vp。API 23 及以上直接在 `HdsNavigation` 上启用 `withTheme({ enableThemeColorMode: true })`，使原生标题随应用主题切换。

悬浮导航采用内容重叠布局：各标签的滚动视口延伸到屏幕底边，导航区域不再缩短视口。设置列表和标签容器通过 `NativeFullViewport` 同时扩展布局位置与尺寸；API 20 及以上使用 `LayoutPolicy.matchParent` 并忽略上下布局安全区，避免百分比高度只上移列表、留下底部空白。列表通过 `contentEndOffset` 保留末项滚动空间，编辑区在滚动内容内部保留末尾空间。`NativePage` 明确忽略底部系统布局安全区；系统手势区和导航遮挡只影响末尾滚动距离。较低版本保留百分比高度，不调用组件安全区接口。

顶栏采用 HDS 原生毛玻璃：API 23 及以上使用渐变模糊与系统材质，静止时保留 12 的模糊半径，滚动后过渡到 20；API 20–22 使用兼容的普通模糊。编辑、文件、控制台和设置分别提供自己的 `Scroller`，通过 `bindToScrollable` 绑定当前页面，空列表不绑定尚未挂载的控制器。设置列表延伸到原生标题栏背后，首项避让距离使用窗口测得的状态栏高度与 HDS MINI 标准标题高度；标签内容不裁剪这一重叠区域，因此文字和卡片可真正透过顶栏模糊。新版标题使用系统材质底色，旧版滚动模糊使用应用主题的半透明底色；深浅色文字与图标在滚动前后均使用应用主题颜色。`maskExtraHeight` 设为 0，防止模糊遮罩延伸到正文工具按钮并拦截点击。

手机各页面分别配置标题栏菜单：编辑页为保存、运行、更多；文件页为打开工作区、新建文件；控制台为复制输出、清空输出，有运行记录时提供运行历史；设置页不提供编辑操作，设置项自行保存。文件页和控制台的正文不再重复显示同一组操作。低版本标准导航使用相同的菜单配置。运行 `scripts/native-page-actions.py --device <设备地址>` 验证页面切换、标题及操作隔离、新建文件入口和文档保留；大屏附加 `--wide`。

本地执行复用一个保持挂载的 ArkWeb 页面，每次运行新建 Web Worker；页面的计时器在超时后终止 Worker，避免死循环阻塞页面。JavaScript 直接执行，TypeScript 5.9.3 转译后执行，Python 使用 CPython 3.12.7 / Pyodide 0.27.7。运行资产内置在 `resources/rawfile/runtime`，虚拟域名 `origo-runtime.invalid` 的所有请求均由本地资源拦截器响应，其他路径和外部请求被拒绝；不加载 CDN，不上传代码，不绑定原生对象。标准输入和参数随执行请求进入临时环境，输出限制为 64 Ki 字符 / 2,000 条；运行完成后销毁环境。Python 仅支持随包标准库，不支持第三方包和直接访问工作区；TypeScript 不做类型检查，也不提供 Node.js 模块。资产来源、版本和 SHA-256 在 `runtime/vendor/manifest.json` 中记录；`python scripts/vendor-local-runtimes.py` 检查或恢复固定版本资产。

编辑器本身为原生控件。主题选择存入本地 preferences，重启后恢复；新安装默认跟随系统深浅色，EntryAbility 配置变化通知 ThemeService。

文件 tab 栏由 `NativeFileTabBar` 共用于手机和宽屏工作区：原生横向 List 提供链式弹性滚动和边缘回弹，胶囊轮廓保留按压缩放与弹簧恢复，右侧圆形加号保持固定。当前标签右侧显示独立的 × 按钮，长按任意标签也可通过系统 Menu 关闭。关闭只释放编辑会话，不删除已保存的文件；未保存的标签提供保存、不保存和取消，保存取消或失败时保留标签。新增、切换、关闭标签及窗口宽度变化时自动显示当前标签；正常编辑不会重置用户的滚动位置。API 23 及以上跟随系统“减弱动效”设置。手机使用底部文件标签，大屏常驻导航轨提供文件、控制台和设置入口，“更多”菜单也可切换文件列表。

大屏由 `WideWorkspaceRail`、原生 `SideBarContainer`、编辑区和控制台组成。侧栏初始宽度按窗口宽度调整至 240–320 vp，可拖动分隔区调整至 360 vp；控制台高度随实际可用高度调整，最多占 45%，收起文件与控制台后空间交还编辑区。API 26 且设备支持时，导航轨、文件侧栏、文件 tab 栏和控制台通过 `uiMaterial.ImmersiveMaterial` 使用系统沉浸光感与触摸光反馈；API 12–25 和不支持材质的设备使用主题表面色。正文保持不透明背景，切换文件不会自动关闭大屏控制台。

官方接口说明：[HdsNavigation](https://developer.huawei.com/consumer/en/doc/harmonyos-references/ui-design-hdsnavigation)、[HdsTabs](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/ui-design-hdstabs)、[HDS 系统材质](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ui-design-hds-component-material)。

## 模拟器功能检查

安装 debug HAP 后，在一次性的开发模拟器上执行：

```powershell
. .\env.ps1
python scripts/native-ui-smoke.py --device 127.0.0.1:5555 --output entry/build/native-ui-review/phone
python scripts/native-ui-smoke.py --device 127.0.0.1:10010 --wide --output entry/build/native-ui-review/tablet
python scripts/native-settings-edge-smoke.py --device 127.0.0.1:5555 --output entry/build/native-ui-review/edge-settings-phone
python scripts/native-file-tabs-smoke.py --device 127.0.0.1:5555 --output entry/build/native-ui-review/file-tabs
python scripts/native-local-runtime-smoke.py --device 127.0.0.1:5555 --output entry/build/native-ui-review/local-runtime
python scripts/native-wide-layout-smoke.py --device 127.0.0.1:10026 --wide --output entry/build/native-ui-review/wide-layout
```

脚本创建唯一命名的测试文件，检查原生输入、中文增量编辑、收起键盘后的阅读与撤销/重做、扩展命令、保存状态、本地 JS 输出、查找、设置返回、文件重开和重复运行，并保存界面截图。`--wide` 用于宽度至少 840 vp 的窗口。模拟器首次使用需完成应用欢迎页和输入法初始化。测试产物在 Git 忽略的 `entry/build/native-ui-review` 中。

设置专项检查覆盖设置标签和独立设置页的深浅主题，验证列表覆盖顶栏背后及页面底边、首项位于标题下方、末项滚动后完整避开底栏，并检查返回编辑器后文档保留；检查结束后恢复原主题。大屏使用 `--wide` 检查独立设置页。

文件标签专项检查覆盖空标签关闭、未保存确认与取消、系统保存选择器取消、保存后关闭和文件重开、长按关闭后台标签时保存正确的文档，以及深浅主题下的关闭按钮。大屏附加 `--wide`。

大屏专项检查覆盖侧栏收起后的空间回收、控制台展开与收起、运行结果和正文同时显示、文件切换保留控制台，以及深浅主题下的可读性。端口按 `hdc list targets` 的实际结果指定。

## 编辑器内核与扩展检查

```powershell
. .\env.ps1
node scripts/core-tests.cjs
```

脚本使用 DevEco 自带 TypeScript 编译器运行无 UI 依赖的 ArkTS 核心，不代替 Hvigor 的 ArkTS 编译。检查随机 UTF-16 范围编辑、全量与增量高亮一致性、共享缓存、语言注册恢复、扩展生命周期和异步版本冲突，并输出桌面核心参考耗时。若编译器位于其他目录，可指定 `ORIGO_TYPESCRIPT`。

原生扩展示例已接入“更多 → 扩展命令”。开发协议见 [docs/EXTENSIONS.md](docs/EXTENSIONS.md)，当前架构与大文件瓶颈见 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)。

可安装 JS/WASM 插件的包协议与 SDK 见 [docs/PLUGINS.md](docs/PLUGINS.md)。从本地导入、安装确认、同 ID 替换、启停和卸载已经实现，在线下载待实现。C 示例工具链单独分发，不增加基础 HAP 大小。开发与检查：

```powershell
python scripts/package-plugin.py examples/plugins/hello-world build/plugins/community.hello-1.0.0.origo-plugin
python scripts/build-c-plugin.py
node scripts/plugin-tests.cjs
node scripts/local-runtime-tests.cjs
python scripts/native-added-runtimes-smoke.py --device 127.0.0.1:5555
python scripts/native-plugin-smoke.py --device 127.0.0.1:5555 --output entry/build/native-ui-review/plugins-phone
python scripts/native-plugin-smoke.py --device 127.0.0.1:5557 --wide --output entry/build/native-ui-review/plugins-wide
python scripts/native-plugin-picker-smoke.py --device 127.0.0.1:5555 --output entry/build/native-ui-review/plugin-picker
```

C 示例恢复脚本联网下载锁定的工具链并检查 SHA-256，之后安装、编译、执行和产物导出均离线。插件检查使用真实工具链编译 WASI Preview 1 模块，覆盖标准输入、参数、退出码和诊断；设备脚本在一次性模拟器上导入两个示例、执行文档命令、运行 C 并生成 .wasm。测试固定示例插件 ID 可能替换设备上的同 ID 插件，仅用于开发设备。

系统选择器专项测试通过标准插件生成小型测试包，经系统保存选择器导出，再从系统文件选择器导入并安装，验证实际授予的文件 URI；结束时卸载测试生成插件。该脚本目前只用于手机模拟器。

在华为 HarmonyOS 开发模拟器中检查系统切色（会把模拟器切回浅色，并将应用主题设为跟随系统）：

```powershell
python scripts/native-theme-smoke.py --device 127.0.0.1:5555 --output entry/build/native-ui-review/themes
```

该脚本检查系统配置变化后的编辑区颜色与内容，并保存深浅色的编辑、收起键盘后的阅读和运行配置 Sheet 截图。模拟器回归分别在 API 26 手机和 API 20 平板执行；API 12 回退分支尚未在设备上验证，实际鸿蒙电脑和真机性能也仍需检查。
