# Origo Code Windows 开发

在 DevEco Studio 中打开 `F:\code\origo-code`，等待工程同步和 OHPM 依赖安装。应用包名仍为 `com.niki.xxcode`，应用显示名仍为“元代码”；仓库迁移不改变已发布应用身份。

PowerShell 构建：

```powershell
cd F:\code\origo-code
. .\env.ps1
ohpm install
hvigorw --mode module -p product=default -p module=entry@default -p buildMode=debug assembleHap --no-daemon
```

脚本从 DevEco 的标准路径和 Windows 安装注册表检测工具目录，也可传入 `-DevEcoHome`。环境只作用于当前 PowerShell 会话。依赖由 OHPM 管理。

仓库不保存签名证书、私钥、签名密码、Mac 本地 SDK 路径或构建缓存。当前构建配置不指定签名；真机安装和上架前，在 Windows DevEco Studio 的 Project Structure → Signing Configs 中配置本机签名，不要将证书和密码提交到 Git。SDK 保留原工程目标 `5.1.0(18)`，兼容版本 `5.0.0(12)`。

迁移保留了主分支的非敏感提交历史，以及 Mac 上尚未提交的源码和测试改动。含签名材料的原历史仅在 Mac 本地备份中保留，迁移后提交哈希会改变。
