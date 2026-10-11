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
    else if (['javascript', 'typescript'].includes(request.language)) exitCode = await runJavaScript(request);
    else throw new Error('此语言尚未接入本地运行器。');
    send({ type: 'done', exitCode });
  } catch (error) {
    output('[Error] ' + (error.stack || error.message || String(error)));
    send({ type: 'done', exitCode: 1 });
  }
};
