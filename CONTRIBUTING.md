# 参与元代码开发

项目只面向 HarmonyOS，仓库名称为 origo-code，应用中文名为元代码，包名仍为 `com.niki.xxcode`。

Windows 环境与签名配置见 [DEVELOPMENT.md](DEVELOPMENT.md)。不要提交证书、私钥、密码或本机 `.signing.local.json`。

贡献入口：

- 原生 UI：`components/NativePage.ets` 和 `components/layouts/NativeWorkspace.ets`；依据窗口宽度适配，新增 SDK 接口应保留版本和设备能力判断。
- 文档与高亮：`core/document`、`core/languages`；保持核心不依赖 UI，偏移使用 UTF-16，并验证增量结果与全量分析一致。
- 扩展：参照 `extensions/TextToolsExtension.ets` 和 [扩展 API](docs/EXTENSIONS.md)，通过宿主注册命令与语言服务。

提交改动前运行对应检查：

```powershell
. .\env.ps1
node scripts/core-tests.cjs
hvigorw --mode module -p product=default -p module=entry@default -p buildMode=debug assembleHap --no-daemon
```

核心检查在桌面执行，不替代 ArkTS 编译与设备验证。界面改动在深色、浅色以及手机、宽屏窗口检查；需要设备操作的回归脚本见开发说明。大文件优化应注明设备、文件大小、输入和滚动场景，避免用桌面解析速度代表手机体验。
