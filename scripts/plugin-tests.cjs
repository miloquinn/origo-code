// Verify the imported-package boundary and execute the actual worker/plugin code.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const crypto = require('node:crypto');
const zlib = require('node:zlib');
const vm = require('node:vm');
const Module = require('node:module');
const { execFileSync } = require('node:child_process');
const compiler = process.env.ORIGO_TYPESCRIPT || path.join(process.env.DEVECO_HOME,
  'sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript');
const ts = require(compiler);
const originalResolve = Module._resolveFilename;
Module._resolveFilename = function (request, parent, ...rest) {
  if (request.startsWith('.') && parent) {
    const candidate = path.resolve(path.dirname(parent.filename), request + '.ets');
    if (fs.existsSync(candidate)) return candidate;
  }
  return originalResolve.call(this, request, parent, ...rest);
};
require.extensions['.ets'] = (module, filename) => module._compile(ts.transpileModule(fs.readFileSync(filename, 'utf8'), {
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 }, fileName: filename
}).outputText, filename);

const workspace = path.resolve(__dirname, '..');
const source = path.join(workspace, 'entry/src/main/ets');
const { parsePluginManifest, resolvePluginSettings } = require(path.join(source, 'core/plugins/PluginProtocol.ets'));
const { inspectPluginArchive } = require(path.join(source, 'core/plugins/PluginArchive.ets'));
const { parsePluginCatalog, compareVersions } = require(path.join(source, 'core/plugins/PluginCatalog.ets'));
const helloPackage = path.join(workspace, 'build/plugins/community.hello-1.0.0.origo-plugin');
const cPackage = path.join(workspace, 'build/plugins/community.c-wasm-1.1.0.origo-plugin');
const arrayBuffer = bytes => bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
function packageManifest(bytes) {
  const start = 30 + bytes.readUInt16LE(26) + bytes.readUInt16LE(28);
  const data = bytes.subarray(start, start + bytes.readUInt32LE(18));
  return parsePluginManifest(zlib.inflateRawSync(data).toString('utf8'));
}

let renameFailure = false;
let unzipCount = 0;
const fakeIo = {
  OpenMode: { READ_ONLY: fs.constants.O_RDONLY, WRITE_ONLY: fs.constants.O_WRONLY,
    CREATE: fs.constants.O_CREAT, TRUNC: fs.constants.O_TRUNC },
  accessSync: fs.existsSync,
  mkdirSync: (p, recursive) => fs.mkdirSync(p, { recursive: !!recursive }),
  readTextSync: p => fs.readFileSync(p, 'utf8'),
  listFileSync: p => fs.readdirSync(p),
  openSync: (p, flags) => ({ fd: fs.openSync(p, flags) }),
  closeSync: f => fs.closeSync(typeof f === 'number' ? f : f.fd),
  statSync: p => typeof p === 'number' ? fs.fstatSync(p) : fs.statSync(p),
  readSync: (fd, data, options = {}) => fs.readSync(fd, Buffer.from(data), 0, data.byteLength, options.offset ?? null),
  writeSync: (fd, data) => fs.writeSync(fd, typeof data === 'string' ? data : Buffer.from(data)),
  fsyncSync: fs.fsyncSync,
  copyFile: async (fd, target) => fs.writeFileSync(target, fs.readFileSync(fd)),
  renameSync: (a, b) => {
    if (renameFailure && b.endsWith('/registry.json')) throw new Error('SIMULATED_REGISTRY_FAILURE');
    fs.renameSync(a, b);
  },
  unlinkSync: fs.unlinkSync,
  rmdirSync: p => fs.rmSync(p, { recursive: true }),
};
const pythonBin = process.env.ORIGO_PYTHON || (process.platform === 'win32' ? 'python' : 'python3');
const originalLoad = Module._load;
Module._load = function(request, ...rest) {
  if (request === '@kit.CoreFileKit') return { fileIo: fakeIo };
  if (request === '@ohos.zlib') return { default: { decompressFile: async (input, output) => {
    unzipCount++;
    execFileSync(pythonBin, ['-c', 'import sys,zipfile;zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])', input, output]);
  }} };
  if (request === '@kit.CryptoArchitectureKit') return { cryptoFramework: { createMd: () => {
    const hash = crypto.createHash('sha256');
    return { update: async ({data}) => hash.update(data), digest: async () => ({ data: Uint8Array.from(hash.digest()) }) };
  }} };
  if (request === '@kit.ArkTS') return { util: { Base64Helper: class { decodeSync(data) { return Uint8Array.from(Buffer.from(data, 'base64')); } } } };
  return originalLoad.call(this, request, ...rest);
};
const { PluginStore } = require(path.join(source, 'services/PluginStore.ets'));
const { PluginArtifactsService } = require(path.join(source, 'services/PluginArtifactsService.ets'));
const { ExtensionHost } = require(path.join(source, 'core/extensions/ExtensionHost.ets'));
const { ImportedExtension } = require(path.join(source, 'core/plugins/ImportedExtension.ets'));
const { DocumentStore } = require(path.join(source, 'core/document/DocumentStore.ets'));
const { LanguageService } = require(path.join(source, 'core/languages/LanguageService.ets'));
const tests = [];
const test = (name, body) => tests.push({ name, body });
const temporary = fs.mkdtempSync(path.join(os.tmpdir(), 'origo-plugins-'));
const context = { filesDir: path.join(temporary, 'files'), cacheDir: path.join(temporary, 'cache') };
fs.mkdirSync(context.filesDir); fs.mkdirSync(context.cacheDir);
const store = new PluginStore();
store.init(context);
let hello;
let c;

test('SDK packages pass manifest validation and ZIP preflight', () => {
  for (const file of [helloPackage, cPackage]) {
    const bytes = fs.readFileSync(file);
    const entries = inspectPluginArchive(arrayBuffer(bytes));
    const manifest = packageManifest(bytes);
    assert.equal(entries.length, manifest.files.length + 1);
  }
});
test('reject incompatible APIs, undeclared capabilities and unsafe manifest paths', () => {
  const original = packageManifest(fs.readFileSync(helloPackage));
  for (const mutate of [
    m => m.apiVersion = 2,
    m => m.runtime = 'native',
    m => m.capabilities = ['network'],
    m => m.capabilities = ['documents.write'],
    m => m.contributes.commands[0].id = 'someone.else.command',
    m => m.main = '../main.js',
    m => m.files[0].bytes = 65 * 1024 * 1024,
    m => m.files.push({...m.files[0], path:m.files[0].path.toUpperCase()})
  ]) {
    const manifest = structuredClone(original); mutate(manifest);
    assert.throws(() => parsePluginManifest(JSON.stringify(manifest)));
  }
  for (const source of ['null', '{}', '[]', '{"formatVersion":1}']) assert.throws(() => parsePluginManifest(source));
});
test('reject traversal, links, encrypted ZIPs, mismatched local headers and oversized files', () => {
  const bytes = fs.readFileSync(helloPackage);
  const central = bytes.readUInt32LE(bytes.length - 6);
  for (const mutate of [
    b => { b.write('..', 30); b.write('..', central + 46); },
    b => b.writeUInt32LE(0xa0000000, central + 38),
    b => b.writeUInt16LE(1, central + 8),
    b => b.writeUInt16LE(0x0800, 6),
    b => b.writeUInt32LE(0x10000000, central + 24),
    b => b.writeUInt16LE(1, central + 30),
    b => b.writeUInt32LE(1, central + 42)
  ]) {
    const copy = Buffer.from(bytes); mutate(copy);
    assert.throws(() => inspectPluginArchive(arrayBuffer(copy)));
  }
});
test('invalid archives fail before extraction', async () => {
  const file = path.join(temporary, 'invalid.zip');
  fs.writeFileSync(file, 'not a zip');
  const before = unzipCount;
  await assert.rejects(store.prepare(file));
  assert.equal(unzipCount, before);
});
test('install is explicit, reopens after restart, and supports disable/enable', async () => {
  const candidate = await store.prepare(helloPackage);
  assert.equal(store.list().length, 0);
  store.install(structuredClone(candidate)); hello = store.list()[0];
  assert(hello.enabled);
  store.setEnabled(hello.manifest.id, false);
  const restarted = new PluginStore(); restarted.init(context);
  assert.equal(restarted.list()[0].enabled, false);
  store.setEnabled(hello.manifest.id, true);
  assert.throws(() => store.install(candidate), /失效/);
});
test('failed replacement preserves installed version and registry', async () => {
  const candidate = await store.prepare(helloPackage);
  const before = fs.readFileSync(path.join(context.filesDir, 'plugins/registry.json'), 'utf8');
  renameFailure = true;
  assert.throws(() => store.install(candidate), /SIMULATED_REGISTRY_FAILURE/);
  renameFailure = false;
  assert.equal(fs.readFileSync(path.join(context.filesDir, 'plugins/registry.json'), 'utf8'), before);
  assert.equal(store.list()[0].revision, hello.revision);
  assert(fs.existsSync(path.join(context.filesDir, 'plugins', hello.manifest.id, hello.revision, hello.manifest.main)));
  store.discard(candidate);
});
test('tampered package assets fail hash validation without replacing installed plugin', async () => {
  const p = path.join(temporary, 'tampered.origo-plugin');
  execFileSync(pythonBin, ['-c',
    "import sys,zipfile; z=zipfile.ZipFile(sys.argv[1]); o=zipfile.ZipFile(sys.argv[2],'w',zipfile.ZIP_DEFLATED); [o.writestr(n,z.read(n)+(b' ' if n=='main.js' else b'')) for n in z.namelist()]; o.close()",
    helloPackage,p]);
  await assert.rejects(store.prepare(p), /校验失败/);
  assert.equal(store.list()[0].revision, hello.revision);
});
test('C runner installation, resource leases and state mutation constraints', async () => {
  const candidate = await store.prepare(cPackage); store.install(candidate);
  c = store.list().find(p => p.manifest.id === 'community.c-wasm');
  assert.equal(store.findRunner('c','build').plugin.manifest.id, c.manifest.id);
  const prefix = store.beginResources(c);
  assert.equal(store.openResource('plugins/other.plugin/r0/main.js'), undefined);
  assert.equal(store.openResource(prefix + '../registry.json'), undefined);
  assert.equal(store.openResource(prefix + 'manifest.json'), undefined);
  assert.equal(typeof store.openResource(prefix + c.manifest.main), 'number');
  assert.throws(() => store.setEnabled(c.manifest.id, false), /运行结束/);
  store.endResources();
  assert.equal(store.openResource(prefix + c.manifest.main), undefined);
  store.setEnabled(c.manifest.id, false); assert.equal(store.findRunner('c'), undefined);
  store.setEnabled(c.manifest.id, true);
});
test('contributions disappear on deactivation and stale document edits are refused', async () => {
  const docs = DocumentStore.getInstance();
  const session = docs.open('plugin-test:doc','text','hello');
  const host = new ExtensionHost({getActiveDocument:()=>session.document.snapshot(), onDocumentChanged:()=>{}});
  let captured;
  host.activate(new ImportedExtension(hello.manifest, async (_, context) => { captured=context; }));
  await host.commands.execute('community.hello.append');
  const snapshot = captured.getActiveDocument();
  session.document.applyEdit({start:0,end:session.document.getText().length,text:'newer user typing'});
  assert.throws(()=>captured.applyEdit(snapshot.uri,snapshot.version,{start:0,end:5,text:'oops'}), /version/);
  host.deactivate(hello.manifest.id);
  assert.equal(host.commands.list().length,0);
  assert.throws(()=>captured.getActiveDocument(), /deactivated/);
  const prior = LanguageService.getInstance().getProvider('c');
  host.activate(new ImportedExtension(c.manifest, async()=>{}));
  assert.notEqual(LanguageService.getInstance().getProvider('c'),prior);
  host.deactivate(c.manifest.id);
  assert.equal(LanguageService.getInstance().getProvider('c'),prior);
});

async function runWorker(directory, manifest, action, handler, code='', extra={}) {
  const messages=[];
  const base='https://origo-runtime.invalid/plugins/' + manifest.id + '/rtest/';
  const fileUrl = url => {
    assert(String(url).startsWith(base),'outside plugin asset origin');
    const relative=String(url).slice(base.length);
    assert(manifest.files.some(f=>f.path===relative),'undeclared plugin asset');
    return path.join(directory,relative);
  };
  const scope=vm.createContext({
    TextEncoder, TextDecoder, URL, Blob, Response, DecompressionStream, ReadableStream, TransformStream,
    crypto:crypto.webcrypto, structuredClone, performance, setTimeout, clearTimeout,
    btoa:data=>Buffer.from(data,'binary').toString('base64'),
    atob:data=>Buffer.from(data,'base64').toString('binary'),
    postMessage: message => messages.push(structuredClone(message)),
    fetch: async url => new Response(fs.readFileSync(fileUrl(url))),
    console
  });
  scope.self=scope;
  scope.importScripts=url=>vm.runInContext(fs.readFileSync(fileUrl(url),'utf8'),scope,{filename:String(url)});
  vm.runInContext(fs.readFileSync(path.join(workspace,'entry/src/main/resources/rawfile/runtime/worker.js'),'utf8'),scope);
  await scope.onmessage({data:{code,fileName:'main.c',language:'c',stdin:'',args:[],
    plugin:{assetBase:base,main:manifest.main,action,handler,capabilities:manifest.capabilities,
      files:manifest.files.map(f=>f.path),settings:extra.pluginSettings||{},
      document:{uri:'plugin-test:doc',version:7,languageId:'text',text:code}},
    ...extra}});
  return messages;
}
test('actual Worker SDK executes a local plugin command and returns versioned edit',async()=>{
  const messages=await runWorker(path.join(workspace,'examples/plugins/hello-world'),hello.manifest,
    'command','community.hello.append','hello');
  const done=messages.find(m=>m.type==='done'); assert.equal(done.exitCode,0);
  const edit=messages.find(m=>m.type==='result').result.edit;
  assert.equal(edit.expectedVersion,7); assert.equal(edit.text,'hello\n// ORIGO_PLUGIN_OK');
});
let wasmArtifact;
test('actual C plugin compiles to WASI Preview 1 artifact using only local assets',async()=>{
  const messages=await runWorker(path.join(workspace,'build/plugins/c-wasm'),c.manifest,
    'build','community.c-wasm.c','#include <stdio.h>\nint main(void){printf("C_BUILD_OK 42\\n");return 0;}');
  assert.equal(messages.find(m=>m.type==='done').exitCode,0,JSON.stringify(messages.filter(m=>m.type==='output')));
  const artifact=messages.find(m=>m.type==='result').result.artifacts[0];
  const bytes=Buffer.from(artifact.data,'base64');
  assert.equal(bytes.subarray(0,4).toString('hex'),'0061736d');
  const mod=await WebAssembly.compile(bytes);
  assert(WebAssembly.Module.imports(mod).every(i=>i.module==='wasi_snapshot_preview1'));
  wasmArtifact=artifact;
});
test('artifact storage refuses traversal and preserves prior files on invalid results',()=>{
  const service=new PluginArtifactsService(); service.init(context);
  const installed=service.accept(c.manifest,[wasmArtifact]);
  assert.equal(installed[0].name,'main.wasm');
  assert(fs.existsSync(installed[0].path));
  assert.throws(()=>service.accept(c.manifest,[{...wasmArtifact,name:'../bad.wasm'}]));
  assert.throws(()=>service.accept(hello.manifest,[wasmArtifact]), /未声明/);
  assert.deepEqual(service.list(),installed);
});
test('actual C plugin runs standard input, arguments and non-zero program exits',async()=>{
  const messages=await runWorker(path.join(workspace,'build/plugins/c-wasm'),c.manifest,
    'run','community.c-wasm.c',
    '#include <stdio.h>\nint main(int argc,char**argv){int n;scanf("%d",&n);printf("C_RUN_OK %d %s\\n",n*2,argv[1]);return 7;}',
    {stdin:'21\n',args:['local']});
  assert.equal(messages.find(m=>m.type==='done').exitCode,7,JSON.stringify(messages.filter(m=>m.type==='output')));
  assert(messages.some(m=>m.type==='output'&&m.text.includes('C_RUN_OK 42 local')));
});
test('actual C plugin reports compile diagnostics without generating an artifact',async()=>{
  const messages=await runWorker(path.join(workspace,'build/plugins/c-wasm'),c.manifest,
    'build','community.c-wasm.c','int main(void){ missing_name; }');
  assert.equal(messages.find(m=>m.type==='done').exitCode,1);
  assert(messages.some(m=>m.type==='output'&&m.text.includes('missing_name')));
  assert.equal(messages.find(m=>m.type==='result').result.artifacts.length,0);
});
test('actual C++20 plugin executes standard-library containers, input and arguments',async()=>{
  assert.equal(store.findRunner('cpp', 'run').runner.id, 'community.c-wasm.cpp');
  const messages=await runWorker(path.join(workspace,'build/plugins/c-wasm'),c.manifest,
    'run','community.c-wasm.cpp',
    '#include <iostream>\n#include <vector>\n#include <numeric>\n#include <ranges>\n' +
    'int main(int argc,char**argv){int n;std::cin>>n;std::vector<int> v{n, n};' +
    'std::cout<<"CPP_RUN_OK "<<std::accumulate(v.begin(),v.end(),0)<<" "<<argv[1]<<std::endl;return 3;}',
    {language:'cpp',fileName:'main.cpp',stdin:'21\n',args:['local']});
  assert.equal(messages.find(m=>m.type==='done').exitCode,3,JSON.stringify(messages.filter(m=>m.type==='output')));
  assert(messages.some(m=>m.type==='output'&&m.text.includes('CPP_RUN_OK 42 local')));
});
test('C++ build produces a valid WASI artifact and diagnostics refuse a broken build',async()=>{
  const build=await runWorker(path.join(workspace,'build/plugins/c-wasm'),c.manifest,
    'build','community.c-wasm.cpp','#include <iostream>\nint main(){std::cout<<"CPP_BUILD_OK";}',
    {language:'cpp',fileName:'example.cc'});
  assert.equal(build.find(m=>m.type==='done').exitCode,0,JSON.stringify(build.filter(m=>m.type==='output')));
  const artifact=build.find(m=>m.type==='result').result.artifacts[0];
  assert.equal(artifact.name,'example.wasm');
  const mod=await WebAssembly.compile(Buffer.from(artifact.data,'base64'));
  assert(WebAssembly.Module.imports(mod).every(i=>i.module==='wasi_snapshot_preview1'));
  const failed=await runWorker(path.join(workspace,'build/plugins/c-wasm'),c.manifest,
    'build','community.c-wasm.cpp','int main(){missing_cpp;}',{language:'cpp',fileName:'main.cpp'});
  assert.equal(failed.find(m=>m.type==='done').exitCode,1);
  assert.equal(failed.find(m=>m.type==='result').result.artifacts.length,0);
});
test('uninstall removes registrations from store while leaving other plugins intact',()=>{
  store.uninstall(hello.manifest.id);
  assert(!store.list().some(p=>p.manifest.id===hello.manifest.id));
  assert.equal(store.findRunner('c').plugin.manifest.id,c.manifest.id);
});
test('online catalog parser validates metadata, hashes, HTTPS URLs and versions', () => {
  const catalogPath = path.join(workspace, 'plugins/catalog.json');
  const catalog = parsePluginCatalog(fs.readFileSync(catalogPath, 'utf8'));
  assert.equal(catalog.formatVersion, 1);
  assert(catalog.plugins.some(p => p.id === 'origo.json-tools'));
  assert(catalog.plugins.some(p => p.id === 'origo.code-stats'));
  assert(catalog.plugins.some(p => p.id === 'community.c-wasm'));
  assert.equal(compareVersions('1.2.0', '1.1.9'), 1);
  assert.equal(compareVersions('1.0.0', '1.0.0'), 0);
  assert.equal(compareVersions('1.0.0-beta', '1.0.0'), -1);
  assert.throws(() => parsePluginCatalog(JSON.stringify({
    formatVersion: 1,
    plugins: [{
      id: 'bad.http', name: 'Bad', publisher: 'Test', version: '1.0.0', description: 'x',
      apiVersion: 1, bytes: 100, sha256: 'a'.repeat(64), downloadUrls: ['http://example.com/a.origo-plugin'],
      capabilities: ['commands'], languages: []
    }]
  })), /HTTPS/);
  assert.throws(() => parsePluginCatalog(JSON.stringify({
    formatVersion: 1,
    plugins: [{
      id: 'bad.hash', name: 'Bad', publisher: 'Test', version: '1.0.0', description: 'x',
      apiVersion: 1, bytes: 100, sha256: 'not-a-hash', downloadUrls: ['https://example.com/a.origo-plugin'],
      capabilities: ['commands'], languages: []
    }]
  })), /哈希/);
});
test('official json-tools and code-stats plugins package, install and execute in Worker', async () => {
  const jsonPkg = path.join(workspace, 'build/plugins/origo.json-tools-1.1.0.origo-plugin');
  const statsPkg = path.join(workspace, 'build/plugins/origo.code-stats-1.0.0.origo-plugin');
  const jsonCand = await store.prepare(jsonPkg);
  store.install(jsonCand);
  const statsCand = await store.prepare(statsPkg);
  store.install(statsCand);
  const jsonPlugin = store.list().find(p => p.manifest.id === 'origo.json-tools');
  const statsPlugin = store.list().find(p => p.manifest.id === 'origo.code-stats');

  // Default settings (2 spaces, sortKeys=false)
  const defaults = store.getPluginSettings('origo.json-tools');
  assert.equal(defaults.indent, '2');
  assert.equal(defaults.sortKeys, false);

  const formatMessages = await runWorker(path.join(workspace, 'examples/plugins/json-tools'), jsonPlugin.manifest,
    'command', 'origo.json-tools.format', '{"b":1,"a":[2,3]}',
    { pluginSettings: defaults });
  assert.equal(formatMessages.find(m => m.type === 'done').exitCode, 0);
  assert.equal(formatMessages.find(m => m.type === 'result').result.edit.text, '{\n  "b": 1,\n  "a": [\n    2,\n    3\n  ]\n}\n');

  // Persist custom settings in data.json and apply inside Worker
  const saved = store.savePluginSettings('origo.json-tools', { indent: '4', sortKeys: true });
  assert.equal(saved.indent, '4');
  assert.equal(saved.sortKeys, true);
  assert.equal(store.getPluginSettings('origo.json-tools').indent, '4');

  const customMessages = await runWorker(path.join(workspace, 'examples/plugins/json-tools'), jsonPlugin.manifest,
    'command', 'origo.json-tools.format', '{"b":1,"a":[2,3]}',
    { pluginSettings: store.getPluginSettings('origo.json-tools') });
  assert.equal(customMessages.find(m => m.type === 'done').exitCode, 0);
  assert.equal(customMessages.find(m => m.type === 'result').result.edit.text, '{\n    "a": [\n        2,\n        3\n    ],\n    "b": 1\n}\n');

  const statsMessages = await runWorker(path.join(workspace, 'examples/plugins/code-stats'), statsPlugin.manifest,
    'command', 'origo.code-stats.analyze', 'const x = 1;\n// TODO: check\n');
  assert.equal(statsMessages.find(m => m.type === 'done').exitCode, 0);
  assert(statsMessages.some(m => m.type === 'output' && m.text.includes('待办标记 (TODO/FIXME/XXX): 1')));
});

test('manifest validates settings schema and resolvePluginSettings ignores invalid values', () => {
  const original = packageManifest(fs.readFileSync(path.join(workspace, 'build/plugins/origo.json-tools-1.1.0.origo-plugin')));
  assert.equal(original.settings.length, 2);
  const resolved = resolvePluginSettings(original, { indent: 'invalid_opt', sortKeys: 'not-bool', unknown: 123 });
  assert.equal(resolved.indent, '2');
  assert.equal(resolved.sortKeys, false);
  for (const mutate of [
    m => m.settings = [{ key: '1bad', title: 'X', type: 'toggle', default: false }],
    m => m.settings = [{ key: 'ok', title: 'X', type: 'select', options: ['a'], default: 'b' }],
    m => m.settings = [{ key: 'dup', title: 'A', type: 'toggle', default: false }, { key: 'dup', title: 'B', type: 'toggle', default: true }]
  ]) {
    const m = structuredClone(original); mutate(m);
    assert.throws(() => parsePluginManifest(JSON.stringify(m)));
  }
});

test('workspace .origo/plugins hot-reload preserves data.json and scaffold CLI produces valid package', async () => {
  const wsDir = path.join(temporary, 'workspace');
  const devDir = path.join(wsDir, '.origo', 'plugins', 'demo.scaffold');
  execFileSync(pythonBin, [
    path.join(workspace, 'scripts/create-plugin.py'),
    'demo.scaffold',
    '--name', '脚手架测试',
    '--author', 'TestAuthor',
    '--out', devDir
  ]);
  const discovered = store.scanWorkspaceDevPlugins(wsDir);
  assert.equal(discovered.length, 1);
  assert.equal(discovered[0].id, 'demo.scaffold');

  const installed = await store.installFromDirectory(devDir);
  assert.equal(installed.manifest.id, 'demo.scaffold');
  store.savePluginSettings('demo.scaffold', { banner: '// CUSTOM_BANNER' });

  // Hot-reload again after modifying main.js without re-packaging
  fs.appendFileSync(path.join(devDir, 'main.js'), '\n// hot-reloaded\n');
  const reloaded = await store.installFromDirectory(devDir);
  assert.notEqual(reloaded.revision, installed.revision);
  assert.equal(store.getPluginSettings('demo.scaffold').banner, '// CUSTOM_BANNER');

  // Package via CLI and validate archive
  const pkgOut = path.join(temporary, 'demo.scaffold-1.0.0.origo-plugin');
  execFileSync(pythonBin, [path.join(workspace, 'scripts/package-plugin.py'), devDir, pkgOut]);
  assert(packageManifest(fs.readFileSync(pkgOut)).files.some(f => f.path === 'main.js'));

  // Validate Obsidian community-plugins.json registry script
  execFileSync(pythonBin, [path.join(workspace, 'scripts/sync-plugin-catalog.py'), '--check']);
});

(async()=>{
  for (const {name,body} of tests) { await body(); console.log('PASS:',name); }
  console.log(tests.length+' plugin checks passed.');
})().catch(error=>{console.error(error);process.exitCode=1;}).finally(()=>{
  const resolved=fs.realpathSync(temporary);
  assert(resolved.startsWith(fs.realpathSync(os.tmpdir())+path.sep));
  fs.rmSync(resolved,{recursive:true});
});
