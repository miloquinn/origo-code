# C / C++ 本地编译插件

用 python scripts/build-c-plugin.py 生成 build/plugins/community.c-wasm-1.1.0.origo-plugin，
在应用“更多 → 插件管理 → 从本地导入”中安装。固定工具链文件首次构建时下载，之后按 SHA-256 校验；插件安装和运行都不需要网络。

打开 .c、.cpp、.cc 或 .cxx 文件后点击“运行”；“更多 → 构建 / 打包”生成 WASI Preview 1 .wasm，
在“更多 → 导出编译产物”保存。标准运行预设使用插件建议的 60 秒上限，自定义超时则遵循输入值。

示例使用 Clang 22.1.8 / GNU C17、GNU C++20，支持单文件程序、随包 C / C++ 标准库（含容器、算法、iostream）、stdin 与 argv。
1.1.0 保持 community.c-wasm 插件 ID，可替换 1.0.0，保留 C 运行器并增加 C++ 运行器。
工作区多文件编译、第三方库、操作系统进程、网络和线程尚未接入；产物为 WebAssembly，
需 WASI Preview 1 运行环境。

运行适配使用 [@live-codes/clang-wasm 0.3.0](https://github.com/live-codes/clang-wasm/tree/54562a144338663c9cf8019eb7e29b9e949a3010/packages/clang-wasm)，
toolchain-lock.json 记录固定的原始文件、SHA-256；工具链文件与许可证随插件打包。源码和第三方许可入口见同包 vendor 中的声明。
