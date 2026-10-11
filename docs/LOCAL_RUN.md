# 本地运行

打开对应后缀的文件，点击“运行”。“更多 → 运行配置”提供标准输入、运行参数和超时；默认自动识别文件语言。运行中点击“停止”，或者达到超时后，宿主会终止整个执行 Worker。

| 语言 | 安装方式 | 当前支持 |
| --- | --- | --- |
| JavaScript / TypeScript | 内置 | 单文件脚本、console、readline()、args；TS 转译，不做类型检查 |
| Python | 内置 CPython 3.12.7 | 随包标准库、input()、sys.stdin、sys.argv |
| Lua | 内置 Lua 5.4 / Wasmoon 1.16.0 | 标准库、io.read、io.stdin、arg、临时虚拟文件 |
| SQL | 内置 SQLite 3.54.0 | 多语句、事务、触发器、查询；每次新建内存数据库 |
| C / C++ | 本地安装 community.c-wasm 1.1.0 | Clang 22.1.8、GNU C17 / GNU C++20、标准库、stdin / argv、WASI .wasm 导出 |

运行过程不需要联网。Python 不能安装第三方包，JavaScript / TypeScript 不提供 Node.js 模块，Lua 不提供系统进程或宿主文件访问。C / C++ 当前是单文件程序，尚无工作区多文件工程或第三方库。其他语言仍可以编辑和保存，也可以按 [插件标准](PLUGINS.md) 增加运行器。

所有运行文件都是本次执行的临时文件，不能直接访问工作区；下一次运行不会保留 Python / Lua 全局变量或 SQL 数据库。控制台每次最多 64 Ki 字符 / 2,000 条消息；SQL 继续执行完整查询，但仅展示前 200 行。64 位 SQL 整数超出 JavaScript 安全范围时以字符串展示，BLOB 以字节数组展示。

## 立即尝试

模板库新增了 Python、Lua、SQL、C 和 C++ 的可运行示例。也可以建立下面这些文件：

```python
# demo.py
import math
print("Python 本地运行", math.factorial(5))
```

```lua
-- demo.lua
print("Lua 本地运行", math.floor(6 * 7))
-- 在运行配置中填写标准输入，再取消下面这行的注释：
-- print(io.read("*l"), arg[1])
```

```sql
-- demo.sql；两个查询的结果都会输出
CREATE TABLE scores(name TEXT, score INTEGER);
INSERT INTO scores VALUES('元代码', 42), ('离线', 60);
SELECT * FROM scores ORDER BY score;
SELECT AVG(score) AS average FROM scores;
```

```cpp
// demo.cpp；先安装 C / C++ 插件
#include <iostream>
#include <vector>
#include <numeric>
int main() {
    std::vector<int> values{20, 22};
    std::cout << std::accumulate(values.begin(), values.end(), 0) << std::endl;
}
```

安装 C / C++ 插件后，“更多 → 构建 / 打包”生成 WebAssembly，“更多 → 导出编译产物”通过系统选择器保存。产物是 WASI Preview 1 模块，需要对应的 WASI 运行环境。

## 开发验证

```powershell
. .\env.ps1
python scripts/vendor-local-runtimes.py
python scripts/build-c-plugin.py
node scripts/core-tests.cjs
node scripts/local-runtime-tests.cjs
node scripts/plugin-tests.cjs
python scripts/native-added-runtimes-smoke.py --device 127.0.0.1:5555
```

vendor/manifest.json 固定每个内置文件的来源、大小和 SHA-256。SQLite 文件从官方 ZIP 提取，并校验整个 ZIP 的固定 SHA-256；初次获取时核对了官方发布页 SHA3-256。Wasmoon 文件来自 npm 1.16.0 分发包，初次获取时核对了 npm SHA-512 完整性信息。没有修改上游分发文件。
