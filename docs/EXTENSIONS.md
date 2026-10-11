# Origo 扩展 API v1

这是项目内部的 HarmonyOS 原生扩展接口，用于随 HAP 编译的可信 ArkTS 扩展。第三方可以通过 [可安装插件 API v1](PLUGINS.md) 制作和导入 JS/WASM 插件；安装包由 ImportedExtension 适配到这个宿主，脚本在独立 Web Worker 中运行。原生 ArkTS 扩展处于应用进程内，能力声明约束宿主接口调用，不提供进程隔离。

## Manifest

`NativeExtension.manifest` 对应 `core/extensions/ExtensionApi.ets` 中的接口：

| 字段 | 含义 |
| --- | --- |
| `id` | 小写命名空间，例如 `community.example`；命令使用此 ID 加点号作前缀 |
| `name` / `version` | 展示名称与扩展版本 |
| `apiVersion` | 当前必须为 `1`，不兼容版本拒绝激活 |
| `capabilities` | 所需宿主能力：`documents.read`、`documents.write`、`commands`、`languages` |

## 最小原生扩展

在 `entry/src/main/ets/extensions` 新建一个 ArkTS 类：

```typescript
import { ExtensionContext, ExtensionManifest, NativeExtension } from '../core/extensions/ExtensionApi';

export class ExampleExtension implements NativeExtension {
  readonly manifest: ExtensionManifest = {
    id: 'community.example', name: '示例', version: '1.0.0', apiVersion: 1,
    capabilities: ['commands', 'documents.read', 'documents.write']
  };

  activate(context: ExtensionContext): void {
    context.registerCommand('community.example.appendNote', '追加说明', () => {
      const document = context.getActiveDocument();
      if (!document) { return; }
      context.applyEdit(document.uri, document.version, {
        start: document.text.length, end: document.text.length, text: '\n// 元代码\n'
      });
    });
  }
}
```

目前在编辑页面 `initializeExtensions()` 中调用 `host.activate(new ExampleExtension())` 注册，并更新菜单使用的命令列表。示例 `TextToolsExtension.ets` 已实际接入。今后应将扩展发现与激活移入独立工作区控制器，避免每个扩展修改页面。

## 注册点与生命周期

- `registerCommand(id, title, handler)`：处理器可异步执行，参数目前为 `string[]`。重复 ID 和越过扩展命名空间的 ID 被拒绝。
- `registerLanguage(definition)`：声明扩展名、关键字、行注释和块分隔符；适合简单语法。扩展名同时进入文件识别和默认保存后缀注册表。
- `registerLanguageProvider(provider)`：自定义 `tokenizeLine(text, previousState)`，支持自己的词法分析算法，不要求使用内置正则规则。
- `getActiveDocument()`：获得独立快照。快照 `uri` 当前为标签会话 ID；偏移单位为 UTF-16，范围末端不包含在编辑中。
- `applyEdit(uri, expectedVersion, edit)`：当前支持活动文档，成功后返回新快照并通知界面。过期版本、错误范围或非活动文档不会写入。

注册方法返回幂等清理函数，宿主也会在卸载时清理所有注册项。激活失败自动回滚贡献项。清理后旧上下文失效；异步命令在恢复执行时也必须通过上下文检查。取得快照之后用户继续输入，扩展应重新读取并计算，不能用旧版本覆盖用户内容。

语言提供器必须返回原文本的完整 token 分段：`start/end` 为行内 UTF-16 范围，`value` 与范围对应，token 顺序不能交错。多行状态由提供器定义，以字符串存储。宿主内置样式角色为 `text`、`keyword`、`string`、`comment`、`number`、`function`、`operator`、`type`。编辑器按文档版本缓存分析结果，收起键盘后继续显示同一份高亮。

## 外部插件与后续范围

外部包已经提供本地导入、权限预览、启停、同 ID 替换、卸载、独立 Worker、超时终止、版本化文档编辑及编译产物导出。外部作者使用可序列化的 [插件 SDK](../sdk/plugin-v1.d.ts)，不能持有原生页面、控制器或系统上下文。尚未实现：

- 在线插件目录、下载和自动更新。
- VS Code VSIX、Node.js、原生动态库兼容。
- 补全、诊断、格式化、预览、侧栏视图、配置、快捷键和工作区事件。
- 后台文档编辑与统一撤销事务。

外部 API 的主版本由 apiVersion 校验，格式由 formatVersion 校验；不兼容包拒绝导入。原生自定义词法提供器暂不开放为跨 Worker 回调，外部语言使用声明式高亮。
