# 可安装插件 API v1

元代码 4.2.0 提供自有 `.origo-plugin` 包标准与**在线插件市场**。用户从“更多 → 插件管理”或设置进入管理页，既可以从开源插件目录一键下载（流式接收后严格核验字节大小与 SHA-256，再进入安装前权限预览），也可以通过系统文件选择器导入本地 `.origo-plugin` 包或选择内部工作区中的插件包。校验完成后预览发布者、版本和能力，用户点击安装才激活。相同 ID 的包可以明确替换；管理页支持启用、停用和卸载，重启保留安装状态。

这不是 VSIX 兼容层。作者编写 JavaScript，并可携带 WebAssembly 工具链。运行环境为经典 Web Worker，不提供 Node.js、原生动态库、DOM、系统进程、网络、工作区遍历或原生控制器。调用者通过下面的 SDK 传递文档快照、运行输入和编译产物。

## 五分钟制作一个插件（Obsidian 式完整工作流）

需要 Python 3.9+。既可以使用脚手架 CLI 一键生成完整独立插件仓库，也可以复制 [hello-world](../examples/plugins/hello-world)：

```bash
# 1) 生成标准插件项目（含 manifest.json、main.js、TypeScript 类型与 Release Action）
python3 scripts/create-plugin.py dev.my-plugin --name "我的插件" --author "YourName" --out /tmp/my-plugin
```

### 本地热重载（`.origo/plugins/`）

1. 将开发中的插件文件夹放进当前工作区的 `.origo/plugins/<plugin-id>/`（至少包含 `manifest.json` 与 `main.js`，无需手动计算 `files` 哈希）。
2. 在 App 内打开 **插件管理 → 扫描工作区 → 热重载**，修改 `main.js` 后一键重载立即生效。
3. 按 `Ctrl+Shift+P` 或点右上角 **更多 → 命令面板** 即可搜索并执行插件命令。

### 打包分发与社区收录

```bash
# 手动打包成可分发安装包
python3 scripts/package-plugin.py /tmp/my-plugin dist/dev.my-plugin-1.0.0.origo-plugin
```

- **直连 GitHub 测试安装（BRAT 模式）**：把插件仓库推送到 GitHub 并打上 `v1.0.0` Tag，内置 Action 会自动上传 `.origo-plugin` 到 GitHub Release；在 App **插件管理 → 从 GitHub 仓库安装** 输入 `owner/repo` 即可拉取试用。
- **提交社区市场收录**：向本仓库 `plugins/community-plugins.json` 提交一行极简 PR（`id`、`name`、`author`、`description`、`repo`、`category`），CI 会自动同步最新版本与 SHA-256 至 `plugins/catalog.json`。

[SDK 类型定义](../sdk/plugin-v1.d.ts) 和 [JSON Schema](../sdk/manifest.schema.json) 可供开发工具使用。打包器生成完整的 files 列表和 SHA-256，不必手工维护。宿主始终再次校验完整清单和归档。

## 包结构与清单

包为 UTF-8 清单加普通 ZIP32 文件，根目录必须包含 manifest.json；禁止 ZIP64、数据描述符、加密、额外字段、符号链接以及目录穿越。建议始终使用配套打包器。资源路径仅允许 ASCII 字母、数字、下划线、点、短横线和斜杠；禁止绝对路径、反斜杠、点目录、末尾点与大小写冲突。根清单之外的每个文件必须恰好出现在 files 中。

```json
{
  "formatVersion": 1,
  "apiVersion": 1,
  "runtime": "worker-js",
  "id": "community.hello",
  "name": "插件示例",
  "publisher": "你的名称",
  "version": "1.0.0",
  "description": "为当前文档追加一行标记",
  "main": "main.js",
  "capabilities": ["commands", "documents.read", "documents.write"],
  "contributes": {
    "commands": [{"id": "community.hello.append", "title": "插入插件标记"}],
    "languages": [],
    "runners": []
  }
}
```

这是源清单；打包器添加 files 数组，每项为 path、bytes 和 64 位小写 sha256。插件 ID 使用小写命名空间；命令和运行器 ID 必须以插件 ID 加点为前缀。版本采用三段数字，可加预发布后缀。不兼容 formatVersion、apiVersion 或 runtime 的包会拒绝。发布者名称是作者自填；哈希检测损坏和文件不一致，不认证作者身份。

| 能力 | 允许的贡献或宿主操作 |
| --- | --- |
| commands | 在扩展命令菜单注册命令 |
| languages | 注册扩展名、关键字、行注释和词法块 |
| documents.read | 获取当前文档快照；运行器也必须声明 |
| documents.write | 返回当前文档的版本化编辑，须同时声明读取 |
| runners | 为语言提供 run / build 处理器 |
| artifacts | 生成待导出的文件；build 操作必须声明 |

语言定义形如 {"id":"c","extensions":["c","h"],"keywords":["int","return"],"lineComment":"//","blocks":[{"open":"/*","close":"*/","token":"comment"}]}。block.token 支持 comment 或 string；注册的是声明式词法规则，尚不支持跨 Worker 的自定义 tokenizeLine 回调。

运行器定义形如 {"id":"community.c-wasm.c","title":"C 编译与运行","languages":["c"],"operations":["run","build"],"timeoutMs":60000}。启用后自动接入编辑器运行和“构建 / 打包”，语言也加入运行配置。不同启用插件不能争用同一个语言与操作，须先停用原运行器。标准预设采用运行器建议超时；自定义超时遵循用户填写值。

## JavaScript 入口

每次调用创建新的 Worker，加载 main.js 后查找全局 self.origoPlugin 中的对应处理器。全局变量不能用于跨调用持久化。

```javascript
self.origoPlugin = {
  commands: {
    'community.hello.append': async (context, api) => {
      const document = api.getActiveDocument();
      if (!document) return;
      api.log('正在更新当前文档');
      return { edit: api.replaceDocument(document, document.text + '\n// Hello\n') };
    }
  }
};
```

处理器签名为 (context, api) => void | PluginResult | Promise<...>。context 包含 code、fileName、language、stdin、args；没有 documents.read 时不传文档内容。标准输入和参数只传给运行器，命令不接收运行配置。默认 exitCode=0，整数非零表示失败；失败或超时不会应用编辑或保存新产物。

运行器的 context.language 为本次执行语言；命令为 plugin，当前文档的实际语言可从快照 languageId 读取。

| SDK | 用法 |
| --- | --- |
| api.apiVersion | 固定为 1 |
| api.log(...values) | 输出到原生控制台 |
| api.assetUrl(path) | 获得当前包已声明文件的本地资源地址 |
| api.importScript(path) | 同步加载包内经典 .js 脚本 |
| api.readBytes(path) / readText(path) | 读取包内已声明资源 |
| api.getSettings() | 读取用户在插件设置页配置的值（按 `manifest.settings` 默认值兜底，持久化于 `data.json`） |
| api.getActiveDocument() | 返回独立快照，含 uri、version、text、languageId |
| api.replaceDocument(snapshot, text) | 创建整篇替换的编辑结果，不直接修改宿主 |
| api.emitArtifact(name, bytes, mime) | 发送 Uint8Array / ArrayBuffer 为待导出产物 |

PluginResult 可返回 exitCode 与 edit。edit 为 {uri,expectedVersion,start,end,text}，范围使用 UTF-16 偏移，末端不包含；目前仅命令支持修改调用时的活动文档。宿主检查能力、文档版本、范围和上下文有效性，用户继续输入导致版本变化时拒绝覆盖。一次调用不能同时编辑文档和生成产物。

运行器通过 self.origoPlugin.runners[runnerId].run / .build 导出。例如：

```javascript
self.origoPlugin = {
  runners: {
    'community.example.lang': {
      run: async (context, api) => {
        api.log(context.stdin, context.args);
        // 从包内加载解释器或 WASM 工具链，执行 context.code。
        return { exitCode: 0 };
      },
      build: async (context, api) => {
        // 此处 bytes 来自工具链实际编译，必须是完整产物。
        const bytes = await compile(context.code, api);
        api.emitArtifact('program.wasm', bytes, 'application/wasm');
      }
    }
  }
};
```

读取资产的 URL 必须来自 api.assetUrl；自带库的 baseUrl 应指向同一插件包内的目录。宿主只开放本次插件的资源租约，不开放其他安装包。请求不会访问 CDN，库必须完整打包其脚本、WASM、标准库和许可文件。

## C / C++ 工具链示例

[c-wasm](../examples/plugins/c-wasm) 是完整示例，采用固定版本 @live-codes/clang-wasm 0.3.0，包含 Clang 22.1.8、链接器、标准库、运行器和许可证。下载来源、字节数、SHA-256 固定在 toolchain-lock.json，构建时逐一验证：

```powershell
python scripts/build-c-plugin.py
```

生成 build/plugins/community.c-wasm-1.1.0.origo-plugin，约 29 MB。这个开发步骤需要联网取得固定资产；安装后的编译运行完全在设备本地进行。C / C++ 插件单独分发，基础 HAP 不包含该工具链。同 ID 可以替换安装旧版本，新增 C++ 运行器。

示例支持 GNU C17 / GNU C++20 单文件程序、C / C++ 标准库、运行参数和标准输入。运行实际编译并执行程序；构建实际生成 WASI Preview 1 .wasm 文件，在“更多 → 导出编译产物”选择系统文件位置保存。产物需要 WASI Preview 1 运行器，浏览器不能直接当普通网页模块启动。当前不提供多源文件工程、第三方 C / C++ 库、原生可执行文件或 HarmonyOS HAP 打包；其他作者可以根据同一 runner/artifacts 协议携带自己的工具链。

## 在线插件目录协议（4.2.0）

在线插件市场从开源仓库 `plugins/catalog.json` 拉取静态目录（优先通过 jsDelivr CDN，失败回退 GitHub Raw，离线时可读取本地缓存 `catalog-cache.json`）。每条目录项固定声明：

- `id`、`name`、`publisher`、`version`、`description`、`category`、`apiVersion` (`1`)
- `bytes` 与 64 位小写 `sha256`（客户端流式下载完成并逐字节核验一致性后，才交由 `PluginStore.prepare()` 解包与权限预览）
- `downloadUrls`（必须为 `https://` 直链）
- `capabilities` 与 `languages`

维护者可执行 `python3 scripts/build-plugin-catalog.py` 一键打包 `examples/plugins/*` 并刷新 `plugins/catalog.json` 的精确大小与 SHA-256。

## 生命周期、限制与验证

同 ID 的包安装为新版本目录，再原子替换注册表；持久化失败保留旧版本。停用、替换、卸载清理命令和语言，恢复原有注册；运行中禁止改变插件安装状态。只有本次成功调用的结果才会生效，失败构建保留上次成功的产物。

| 上限 | 数值 |
| --- | --- |
| 插件安装数 | 128 |
| 压缩包 / 解压文件总量 | 128 MiB / 256 MiB |
| 清单 / 单个包内文件 | 256 KiB / 64 MiB |
| 包内资源文件 | 1–1024 |
| 命令 / 语言 / 运行器 | 64 / 32 / 16 |
| 调用超时 | 1–60 秒，宿主终止 Worker |
| 控制台 | 64 Ki 字符 / 2,000 条消息 |
| 单次文档编辑文本 | 1,048,576 个 UTF-16 单元 |
| 产物 | 每次最多 8 个，单个 8 MiB，总计 16 MiB |

Worker 与受控宿主接口隔离插件执行，但没有操作系统进程隔离或硬内存配额。不要将作者可自行填写的元数据当成认证。当前插件不提供在线下载和任意网络能力。

```powershell
. .\env.ps1
python scripts/package-plugin.py examples/plugins/hello-world build/plugins/community.hello-1.0.0.origo-plugin
python scripts/build-c-plugin.py
node scripts/plugin-tests.cjs
python scripts/native-plugin-smoke.py --device 127.0.0.1:5555
```

核心检查覆盖归档攻击、文件哈希、安装状态、失败替换、资源租约、旧文档版本、真实 Worker 命令及真实 C / C++ 编译、标准输入、参数、退出码、诊断和 WASI 产物。新增语言的设备回归使用 scripts/native-added-runtimes-smoke.py。设备脚本仅用于一次性开发模拟器，会导入示例并创建唯一命名的测试源文件；宽屏增加 --wide。
