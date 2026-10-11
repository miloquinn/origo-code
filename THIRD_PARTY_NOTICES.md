# 本地运行环境的开源组件

元代码 4.1.0 随安装包提供以下固定版本组件，运行时不从网络下载它们。

| 组件 | 版本 | 许可与源代码 |
| --- | --- | --- |
| Pyodide | 0.27.7 | [MPL-2.0 / 对应版本源码](https://github.com/pyodide/pyodide/tree/0.27.7) |
| CPython | 3.12.7 | [Python 许可 / 对应版本源码](https://github.com/python/cpython/tree/v3.12.7) |
| TypeScript | 5.9.3 | [Apache-2.0 / 对应版本源码](https://github.com/microsoft/TypeScript/tree/v5.9.3) |

上述运行环境按上游分发文件原样提供，没有修改上游源码。完整许可文本和 TypeScript 第三方声明位于 `entry/src/main/resources/rawfile/runtime/vendor`，随应用一起打包；下载地址、文件大小及 SHA-256 位于同目录的 `manifest.json`。Pyodide 和 CPython 对应版本的源码可通过表中链接获取。

本地运行器由元代码实现；运行隔离、输出、输入和超时逻辑位于 `runtime/runner.js` 和 `runtime/worker.js`。

可选 C 示例插件单独分发，基础 HAP 不包含该工具链。插件采用 [@live-codes/clang-wasm 0.3.0 的固定源码版本](https://github.com/live-codes/clang-wasm/tree/54562a144338663c9cf8019eb7e29b9e949a3010)，包含 Clang 22.1.8、链接器和 WASI 标准库，按原分发文件提供。原始下载地址与 SHA-256 位于 `examples/plugins/c-wasm/toolchain-lock.json`；根 LICENSE、LICENSES/LGPL-2.1.txt、THIRD-PARTY-NOTICES 以及工具链 LICENSE、NOTICE 全部随插件打包。对应上游源码与许可入口见这些声明。
