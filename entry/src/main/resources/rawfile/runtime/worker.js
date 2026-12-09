/* Every run gets a fresh worker, without native bridges or workspace access. */
let emitted = 0;
let lines = 0;
const outputNotice = '[System] 输出已达到上限。';
const outputLimit = 65536 - outputNotice.length;
const send = postMessage.bind(self);
function output(text) {
  if (emitted >= outputLimit || lines >= 1999) return;
  const value = String(text).slice(0, outputLimit - emitted);
  emitted += value.length;
  lines++;
  send({ type: 'output', text: value });
  if (emitted >= outputLimit || lines >= 1999) send({ type: 'output', text: outputNotice });
}
function format(value) {
  if (typeof value === 'string') return value;
  if (value instanceof Error) return value.stack || String(value);
  try { return typeof value === 'object' ? JSON.stringify(value) : String(value); }
  catch (_) { return String(value); }
}
async function runJavaScript(request) {
  let code = request.code;
  if (request.language === 'typescript') {
    importScripts('vendor/typescript/typescript.js');
    const result = ts.transpileModule(code, {
      fileName: request.fileName,
      compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS },
      reportDiagnostics: true
    });
    const errors = (result.diagnostics || []).filter(d => d.category === ts.DiagnosticCategory.Error);
    if (errors.length) throw new SyntaxError(errors.map(d => ts.flattenDiagnosticMessageText(d.messageText, '\n')).join('\n'));
    code = result.outputText;
  }
  const capturedConsole = {};
  for (const level of ['log', 'info', 'debug', 'warn', 'error']) {
    capturedConsole[level] = (...values) => output((level === 'error' ? '[Error] ' : level === 'warn' ? '[Warn] ' : '[Log] ') + values.map(format).join(' '));
  }
  self.console = capturedConsole;
  const context = { stdin: request.stdin, args: request.args };
  self.__xxcode = context;
  const inputLines = request.stdin.split(/\r?\n/);
  let inputIndex = 0;
  const readline = () => inputIndex < inputLines.length ? inputLines[inputIndex++] : null;
  const process = { argv: ['origo', request.fileName, ...request.args], stdin: request.stdin };
  const module = { exports: {} };
  const require = name => { throw new Error(`本地脚本不支持 Node.js 模块：${name}`); };
  const AsyncFunction = Object.getPrototypeOf(async function () {}).constructor;
  await new AsyncFunction('__xxcode', 'console', 'stdin', 'args', 'process', 'readline', 'module', 'exports', 'require', code)(
    context, capturedConsole, request.stdin, request.args, process, readline, module, module.exports, require);
  return 0;
}
async function runPython(request) {
  output('[System] 正在启动内置 Python…');
  for (const level of ['log', 'info', 'debug', 'warn', 'error']) {
    self.console[level] = (...values) => output(`[${level === 'error' ? 'Error' : level === 'warn' ? 'Warn' : 'Log'}] ` + values.map(format).join(' '));
  }
  // ArkWeb's intercepted responses don't expose the MIME type required by
  // instantiateStreaming. Instantiate the packaged bytes in this worker instead.
  WebAssembly.instantiateStreaming = async (source, imports) => {
    const response = await source;
    if (!response.ok) throw new Error('内置 Python 运行环境读取失败。');
    return WebAssembly.instantiate(await response.arrayBuffer(), imports);
  };
  importScripts('vendor/pyodide/pyodide.js');
  const py = await loadPyodide({ indexURL: new URL('vendor/pyodide/', self.location.href).href });
  output('[System] Python 已就绪，开始运行代码。');
  py.setStdout({ batched: text => output(text) });
  py.setStderr({ batched: text => output('[Error] ' + text) });
  py.globals.set('__origo_code', request.code);
  py.globals.set('__origo_name', request.fileName);
  py.globals.set('__origo_stdin', request.stdin);
  py.globals.set('__origo_args', JSON.stringify(request.args));
  return py.runPython(`
import sys, io, json, traceback
sys.argv = [__origo_name] + json.loads(__origo_args)
sys.stdin = io.StringIO(__origo_stdin)
__origo_exit = 0
try:
    exec(compile(__origo_code, __origo_name, 'exec'), {'__name__': '__main__', '__file__': __origo_name})
except SystemExit as error:
    if error.code is None:
        __origo_exit = 0
    elif isinstance(error.code, int):
        __origo_exit = error.code
    else:
        print(error.code, file=sys.stderr)
        __origo_exit = 1
except BaseException:
    traceback.print_exc()
    __origo_exit = 1
finally:
    sys.stdout.flush()
    sys.stderr.flush()
__origo_exit
`);
}
async function runLua(request) {
  output('[System] 正在启动内置 Lua 5.4…');
  self.console = { log: (...values) => output(values.map(format).join(' ')),
    info: (...values) => output(values.map(format).join(' ')),
    debug: (...values) => output(values.map(format).join(' ')),
    warn: (...values) => output('[Warn] ' + values.map(format).join(' ')),
    error: (...values) => output('[Error] ' + values.map(format).join(' ')) };
  WebAssembly.instantiateStreaming = async (source, imports) => {
    const response = await source;
    if (!response.ok) throw new Error('内置 Lua 运行环境读取失败。');
    return WebAssembly.instantiate(await response.arrayBuffer(), imports);
  };
  importScripts('vendor/lua/index.js');
  const factory = new wasmoon.LuaFactory(new URL('vendor/lua/glue.wasm', self.location.href).href);
  // Capture the public MEMFS write API so io.write without a final newline is
  // preserved. The default Emscripten TTY only forwards complete lines.
  const fs = (await factory.getLuaModule()).module.FS;
  const write = fs.write;
  const streams = [null, { decoder: new TextDecoder(), pending: '', prefix: '' },
    { decoder: new TextDecoder(), pending: '', prefix: '[Error] ' }];
  fs.write = function(stream, buffer, offset, length, ...rest) {
    const captured = streams[stream.fd];
    if (!captured) return write.call(this, stream, buffer, offset, length, ...rest);
    const text = captured.pending + captured.decoder.decode(buffer.subarray(offset, offset + length), { stream: true });
    const lines = text.split('\n');
    captured.pending = lines.pop().slice(0, 65536);
    lines.forEach(line => output(captured.prefix + line));
    return length;
  };
  const name = request.fileName.replace(/[\\/\x00-\x1f]/g, '_') || 'main.lua';
  const file = '/home/origo/' + name;
  await factory.mountFile('/tmp/origo-stdin', request.stdin);
  await factory.mountFile(file, request.code);
  const lua = await factory.createEngine({ injectObjects: false, enableProxy: false });
  lua.global.set('__origo_args', request.args);
  lua.global.set('__origo_name', request.fileName);
  try {
    await lua.doString('arg = __origo_args; arg[0] = __origo_name; __origo_args = nil; __origo_name = nil; ' +
      'io.stdin = assert(io.open("/tmp/origo-stdin", "r")); io.input(io.stdin)');
    output('[System] Lua 已就绪，开始运行代码。');
    await lua.doFile(file);
    return 0;
  } catch (error) {
    if (error?.name === 'ExitStatus' && Number.isInteger(error.status)) return error.status;
    // Wasmoon updates Error.message after construction. Some ArkWeb versions
    // eagerly format Error.stack, leaving the original generic error in it.
    throw new Error(error.message || String(error));
  } finally {
    try { await lua.doString('io.stdout:flush(); io.stderr:flush()'); } catch (_) {}
    for (const stream of streams.slice(1)) {
      const pending = stream.pending + stream.decoder.decode();
      if (pending) output(stream.prefix + pending);
    }
    lua.global.close();
  }
}
async function runSQL(request) {
  output('[System] 正在启动内置 SQLite…');
  importScripts('vendor/sqlite/sqlite3.js');
  const response = await fetch(new URL('vendor/sqlite/sqlite3.wasm', self.location.href).href);
  if (!response.ok) throw new Error('内置 SQLite 运行环境读取失败。');
  const module = await WebAssembly.compile(await response.arrayBuffer());
  const sqlite = await sqlite3InitModule({
    instantiateWasm: (imports, ready) => {
      const instance = new WebAssembly.Instance(module, imports);
      ready(instance, module);
      return instance.exports;
    },
    print: text => output(text), printErr: text => output('[Error] ' + text) });
  const db = new sqlite.oo1.DB(':memory:');
  let rows = 0;
  let columns = '';
  const encode = value => JSON.stringify(value, (_, item) => typeof item === 'bigint' ? item.toString() :
    item instanceof Uint8Array ? { blob: Array.from(item) } : item);
  try {
    output('[System] SQLite ' + sqlite.capi.sqlite3_libversion() + ' · 本次使用新的内存数据库。');
    const execute = sql => db.exec({ sql, rowMode: 'array', callback(row, statement) {
      rows++;
      if (rows > 200) return;
      const names = encode(statement.getColumnNames());
      if (names !== columns) { columns = names; output('[Columns] ' + names); }
      output(encode(row));
    } });
    // OO1 exec only delivers the first result set. SQLite's own completeness
    // checker recognizes quoted semicolons, comments and trigger bodies, so
    // each complete statement can deliver its rows without re-executing SQL.
    let start = 0;
    for (let end = request.code.indexOf(';'); end >= 0; end = request.code.indexOf(';', end + 1)) {
      const sql = request.code.slice(start, end + 1);
      if (sqlite.capi.sqlite3_complete(sql)) { execute(sql); start = end + 1; }
    }
    if (request.code.slice(start).trim()) execute(request.code.slice(start));
    if (rows > 200) output('[System] 查询结果仅显示前 200 行。');
    output('[System] SQL 执行完成 · 返回 ' + rows + ' 行 · 累计变更 ' + db.changes(true) + ' 行。');
    return 0;
  } finally { db.close(); }
}
async function runPlugin(request) {
  const invocation = request.plugin;
  const capabilities = new Set(invocation.capabilities);
  const files = new Set(invocation.files);
  const artifacts = [];
  let artifactBytes = 0;
  const artifactNames = new Set();
  const assetUrl = (path) => {
    if (typeof path !== 'string' || !files.has(path)) throw new Error('插件未声明此资源：' + path);
    return invocation.assetBase + path;
  };
  const need = capability => {
    if (!capabilities.has(capability)) throw new Error('插件未声明能力：' + capability);
  };
  const capturedConsole = {};
  for (const level of ['log', 'info', 'debug', 'warn', 'error']) {
    capturedConsole[level] = (...values) => output((level === 'error' ? '[Error] ' : '[Log] ') + values.map(format).join(' '));
  }
  self.console = capturedConsole;
  const sdk = Object.freeze({
    apiVersion: 1,
    log: (...values) => output(values.map(format).join(' ')),
    assetUrl,
    importScript(path) {
      if (!path.endsWith('.js')) throw new Error('脚本资源需要 .js 后缀');
      importScripts(assetUrl(path));
    },
    async readBytes(path) {
      const response = await fetch(assetUrl(path));
      if (!response.ok) throw new Error('插件资源读取失败：' + path);
      return new Uint8Array(await response.arrayBuffer());
    },
    async readText(path) {
      const response = await fetch(assetUrl(path));
      if (!response.ok) throw new Error('插件资源读取失败：' + path);
      return response.text();
    },
    getSettings() {
      return invocation.settings ? structuredClone(invocation.settings) : {};
    },
    getActiveDocument() {
      need('documents.read');
      return invocation.document ? structuredClone(invocation.document) : null;
    },
    replaceDocument(document, text) {
      need('documents.write');
      return { uri: document.uri, expectedVersion: document.version, start: 0, end: document.text.length, text };
    },
    emitArtifact(name, contents, mime = 'application/octet-stream') {
      need('artifacts');
      if (typeof name !== 'string' || !/^[A-Za-z0-9_.-]+$/.test(name) ||
          name === '.' || name === '..' || name.length > 240 || name.endsWith('.') ||
          artifactNames.has(name.toLowerCase()) || artifacts.length >= 8) throw new Error('无效或重复的产物名称');
      const bytes = contents instanceof Uint8Array ? contents : new Uint8Array(contents);
      if (bytes.byteLength > 8 * 1024 * 1024 || artifactBytes + bytes.byteLength > 16 * 1024 * 1024) {
        throw new Error('单个产物最多 8 MiB，每次最多 16 MiB');
      }
      artifactBytes += bytes.byteLength;
      artifactNames.add(name.toLowerCase());
      let binary = '';
      for (let i = 0; i < bytes.length; i += 8192) binary += String.fromCharCode(...bytes.subarray(i, i + 8192));
      artifacts.push({ name, mime, data: btoa(binary) });
    }
  });
  importScripts(assetUrl(invocation.main));
  const extension = self.origoPlugin;
  const context = { code: request.code, fileName: request.fileName, language: request.language,
    stdin: request.stdin, args: request.args };
  let result;
  if (invocation.action === 'command') {
    need('commands');
    const handler = extension?.commands?.[invocation.handler];
    if (typeof handler !== 'function') throw new Error('插件没有实现此命令：' + invocation.handler);
    result = await handler(context, sdk);
  } else {
    need('runners');
    const handler = extension?.runners?.[invocation.handler]?.[invocation.action];
    if (typeof handler !== 'function') throw new Error('插件没有实现此运行或编译操作');
    result = await handler(context, sdk);
  }
  if (result?.edit) need('documents.write');
  if (result?.exitCode !== undefined && !Number.isInteger(result.exitCode)) {
    throw new Error('插件返回的 exitCode 必须为整数');
  }
  send({ type: 'result', result: { edit: result?.edit, artifacts } });
  return Number.isInteger(result?.exitCode) ? result.exitCode : 0;
}

self.onmessage = async ({ data: request }) => {
  try {
    let exitCode;
    if (request.plugin) exitCode = await runPlugin(request);
    else if (request.language === 'python') exitCode = await runPython(request);
    else if (request.language === 'lua') exitCode = await runLua(request);
    else if (request.language === 'sql') exitCode = await runSQL(request);
    else if (['javascript', 'typescript'].includes(request.language)) exitCode = await runJavaScript(request);
    else throw new Error('此语言尚未接入本地运行器。');
    send({ type: 'done', exitCode });
  } catch (error) {
    output('[Error] ' + (error.stack || error.message || String(error)));
    send({ type: 'done', exitCode: 1 });
  }
};
