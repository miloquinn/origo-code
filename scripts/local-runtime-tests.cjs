// Exercise packaged engines in real, disposable workers, including blocked VMs.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const { Worker, isMainThread, parentPort } = require('node:worker_threads');
const root = path.resolve(__dirname, '../entry/src/main/resources/rawfile/runtime');
const origin = 'https://origo-runtime.invalid/';

if (!isMainThread) {
  const receipts = JSON.parse(fs.readFileSync(path.join(root, 'vendor/manifest.json'), 'utf8'));
  function local(url) {
    const target = new URL(url, origin + 'worker.js');
    const relative = target.pathname.slice(1);
    if (target.origin + '/' !== origin || target.search || target.hash ||
        !relative.startsWith('vendor/') || !receipts[relative.slice(7)]) {
      throw new Error('Asset outside packaged runtime: ' + url);
    }
    return path.join(root, relative);
  }
  const scope = vm.createContext({ TextEncoder, TextDecoder, URL, Blob, Response,
    DecompressionStream, ReadableStream, TransformStream,
    crypto: require('node:crypto').webcrypto, structuredClone, performance,
    setTimeout, clearTimeout, btoa, atob, console,
    location: { href: origin + 'worker.js' },
    postMessage: value => parentPort.postMessage(value),
    fetch: async url => new Response(fs.readFileSync(local(String(url))), {
      headers: { 'Content-Type': String(url).endsWith('.wasm') ? 'application/wasm' : 'application/javascript' }
    }) });
  scope.self = scope;
  scope.importScripts = (...urls) => urls.forEach(url =>
    vm.runInContext(fs.readFileSync(local(url), 'utf8'), scope, { filename: String(url) }));
  vm.runInContext(fs.readFileSync(path.join(root, 'worker.js'), 'utf8'), scope);
  parentPort.on('message', data => scope.onmessage({ data }));
} else {
  class BrowserWorker {
    constructor() {
      this.thread = new Worker(__filename);
      this.thread.on('message', data => this.onmessage?.({ data }));
      this.thread.on('error', error => this.onerror?.({ message: error.message }));
    }
    postMessage(data) { this.thread.postMessage(data); }
    terminate() { this.thread.terminate(); }
  }
  const scope = vm.createContext({ Worker: BrowserWorker, setTimeout, clearTimeout });
  vm.runInContext(fs.readFileSync(path.join(root, 'runner.js'), 'utf8'), scope);
  const runtime = scope.origoRuntime;
  let id = 0;
  const pause = ms => new Promise(resolve => setTimeout(resolve, ms));
  async function run(language, code, options = {}) {
    const request = { id: ++id, language, code, fileName: 'sample.' + language,
      stdin: '', args: [], timeoutMs: 15000, ...options };
    assert.equal(runtime.start(request), true);
    const output = [];
    let cancelled = false;
    const start = Date.now();
    for (;;) {
      await pause(20);
      const state = runtime.poll(request.id);
      output.push(...state.logs);
      if (state.done) return { ...state, output, text: output.join('\n') };
      if (options.stopAfterOutput && output.some(line => line.includes(options.stopAfterOutput)) && !cancelled) {
        assert.equal(runtime.start({ ...request, id: request.id + 100 }), false);
        runtime.cancel(request.id + 100); // A stale cancellation cannot stop this run.
        assert.equal(runtime.poll(request.id).done, false);
        runtime.cancel(request.id);
        cancelled = true;
      }
      if (Date.now() - start > request.timeoutMs + 3000) throw new Error('Parent did not enforce deadline');
    }
  }
  const tests = [];
  const test = (name, body) => tests.push({ name, body });
  function success(result) { assert.equal(result.exitCode, 0, result.text); }
  test('JavaScript and TypeScript still execute offline', async () => {
    for (const language of ['javascript', 'typescript']) {
      const result = await run(language, "console.log('SCRIPT_OK', 6 * 7)");
      success(result); assert.match(result.text, /SCRIPT_OK 42/);
    }
  });
  test('Lua standard libraries, Unicode stdin, arguments and buffered stdout', async () => {
    const result = await run('lua',
      'local n = io.read("*n"); io.read("*l"); local line = io.stdin:read("*l"); ' +
      'print("LUA_OK", math.floor(n * 2), line, arg[0], arg[1]); io.write("BUFFERED_OK")',
      { stdin: '21\n元代码\n', args: ['本地'], fileName: 'main.lua' });
    success(result); assert.match(result.text, /LUA_OK\s+42\s+元代码\s+main.lua\s+本地/);
    assert.match(result.text, /BUFFERED_OK/);
  });
  test('Lua syntax/runtime errors include filename and produce failure exit', async () => {
    for (const source of ['local = 1', 'error("LUA_ERROR")']) {
      const result = await run('lua', source, { fileName: 'fault.lua' });
      assert.equal(result.exitCode, 1, result.text); assert.match(result.text, /fault.lua/);
    }
  });
  test('Lua os.exit preserves program exit status', async () => {
    for (const code of [0, 7]) {
      const result = await run('lua', `print("BEFORE_EXIT"); os.exit(${code})`);
      assert.equal(result.exitCode, code, result.text); assert.match(result.text, /BEFORE_EXIT/);
    }
  });
  test('Lua globals and virtual files cannot leak to the next run', async () => {
    success(await run('lua', 'previous = 42; local f=assert(io.open("/tmp/test", "w")); f:write("secret"); f:close()'));
    const result = await run('lua', 'print(previous == nil, io.open("/tmp/test") == nil, js == nil)');
    success(result); assert.match(result.text, /true\s+true\s+true/);
  });
  test('SQLite executes DDL, transactions, joins and Unicode results', async () => {
    const result = await run('sql',
      "BEGIN; CREATE TABLE a(id INTEGER PRIMARY KEY, name TEXT); " +
      "INSERT INTO a VALUES(1, '元代码'), (2, '离线'); COMMIT; " +
      "SELECT a.name, count(*) AS n FROM a JOIN a b ON a.id=b.id GROUP BY a.name ORDER BY a.id; " +
      "SELECT sqlite_version() AS version, X'0102' AS bytes, 9223372036854775807 AS big;");
    success(result); assert.match(result.text, /元代码/); assert.match(result.text, /离线/);
    assert.match(result.text, /3\.54\.0/); assert.match(result.text, /9223372036854775807/);
    assert.match(result.text, /累计变更 2 行/);
  });
  test('SQL errors fail and each execution starts with an empty database', async () => {
    success(await run('sql', 'CREATE TABLE private_data(value); INSERT INTO private_data VALUES(42);'));
    const result = await run('sql', 'SELECT * FROM private_data;');
    assert.equal(result.exitCode, 1, result.text); assert.match(result.text, /no such table/);
    assert.equal((await run('sql', 'SELECT FROM;')).exitCode, 1);
  });
  test('SQLite parses quoted semicolons, comments and complete trigger bodies', async () => {
    const result = await run('sql', "CREATE TABLE a(n); CREATE TABLE b(n); " +
      "CREATE TRIGGER copy AFTER INSERT ON a BEGIN INSERT INTO b VALUES(new.n); INSERT INTO b VALUES(new.n+1); END; " +
      "INSERT INTO a VALUES(41); SELECT ';中文;' AS text; -- ; comment\n" +
      "SELECT sum(n) AS total FROM b; /* ; */ SELECT 6*7 AS answer");
    success(result); assert.match(result.text, /;中文;/); assert.match(result.text, /\[83\]/);
    assert.match(result.text, /\[42\]/);
  });
  test('SQL results limit displayed rows while finishing the query', async () => {
    const result = await run('sql', 'WITH RECURSIVE x(n) AS (VALUES(1) UNION ALL SELECT n+1 FROM x WHERE n<250) SELECT n FROM x;');
    success(result); assert.match(result.text, /返回 250 行/); assert.match(result.text, /前 200 行/);
    assert.equal(result.output.filter(line => /^\[\d+\]$/.test(line)).length, 200);
  });
  test('manual stop terminates a blocked Lua VM and preserves exit 130', async () => {
    const result = await run('lua', 'print("LUA_BLOCKED"); while true do end', { stopAfterOutput: 'LUA_BLOCKED' });
    assert.equal(result.exitCode, 130, result.text); assert.match(result.text, /已停止运行/);
  });
  test('timeout terminates a blocked SQL VM and preserves exit 124', async () => {
    const result = await run('sql', 'WITH RECURSIVE x(n) AS (VALUES(1) UNION ALL SELECT n+1 FROM x) SELECT sum(n) FROM x;', { timeoutMs: 2000 });
    assert.equal(result.exitCode, 124, result.text); assert.match(result.text, /执行超时/);
  });
  test('fresh workers run successfully after both cancellation and timeout', async () => {
    success(await run('lua', 'print("RECOVERED_LUA")'));
    const result = await run('sql', "SELECT 'RECOVERED_SQL';");
    success(result); assert.match(result.text, /RECOVERED_SQL/);
  });
  (async () => {
    for (const { name, body } of tests) { await body(); console.log('PASS:', name); }
    console.log(tests.length + ' local runtime checks passed.');
  })().catch(error => { runtime.cancel(id); console.error(error); process.exitCode = 1; });
}
