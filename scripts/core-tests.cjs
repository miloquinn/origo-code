// Exercise the UI-free ArkTS core with the TypeScript compiler shipped by DevEco.
// Run: . ./env.ps1; node scripts/core-tests.cjs
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const Module = require('node:module');
const { performance } = require('node:perf_hooks');
const compilerPath = process.env.ORIGO_TYPESCRIPT || (process.env.DEVECO_HOME && path.join(
  process.env.DEVECO_HOME, 'sdk/default/openharmony/ets/build-tools/ets-loader/node_modules/typescript'));
if (!compilerPath) throw new Error('Dot-source env.ps1 or set ORIGO_TYPESCRIPT to a TypeScript installation.');
const ts = require(compilerPath);
const originalResolve = Module._resolveFilename;
Module._resolveFilename = function (request, parent, ...rest) {
  if (request.startsWith('.') && parent) {
    const candidate = path.resolve(path.dirname(parent.filename), request + '.ets');
    if (fs.existsSync(candidate)) return candidate;
  }
  return originalResolve.call(this, request, parent, ...rest);
};
require.extensions['.ets'] = (module, filename) => {
  const result = ts.transpileModule(fs.readFileSync(filename, 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 }, fileName: filename
  });
  module._compile(result.outputText, filename);
};
const root = path.resolve(__dirname, '../entry/src/main/ets');
const { TextDocument } = require(path.join(root, 'core/document/TextDocument.ets'));
const { DocumentHistory } = require(path.join(root, 'core/document/DocumentHistory.ets'));
const { DocumentStore } = require(path.join(root, 'core/document/DocumentStore.ets'));
const { computeAutoIndent, computeAutoPair, offsetToLineColumn, lineColumnToOffset } = require(path.join(root, 'services/EditorEditingHelper.ets'));
const { HighlightSession } = require(path.join(root, 'core/languages/HighlightSession.ets'));
const { GrammarLanguageProvider } = require(path.join(root, 'core/languages/LanguageDefinition.ets'));
const { LanguageService } = require(path.join(root, 'core/languages/LanguageService.ets'));
const { LanguageRegistryService } = require(path.join(root, 'services/LanguageRegistryService.ets'));
const { ExtensionHost } = require(path.join(root, 'core/extensions/ExtensionHost.ets'));
const { TextToolsExtension } = require(path.join(root, 'extensions/TextToolsExtension.ets'));
const language = LanguageService.getInstance();
const store = DocumentStore.getInstance();
const tests = [];
const test = (name, body) => tests.push({ name, body });
let seed = 39141;
function random(max) { seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0; return seed % max; }
function assertDocument(document, expected) {
  assert.equal(document.getText(), expected);
  const lines = expected.split('\n');
  assert.equal(document.getLineCount(), lines.length);
  let offset = 0;
  lines.forEach((line, index) => {
    assert.equal(document.getLine(index), line);
    assert.equal(document.getLineOffset(index), offset);
    assert.equal(document.lineAt(offset), index);
    offset += line.length + 1;
  });
}

test('UTF-16 edits, CRLF and line indexing survive 500 random replacements', () => {
  let text = '中文🙂\r\nconst n = 42;\n';
  const document = new TextDocument('test:unicode', 'javascript', text);
  const inserts = ['', '\n', '\r\n', '🙂', '元代码', '/*', '*/', '`', 'const z = 0;'];
  for (let index = 0; index < 500; index++) {
    const start = random(text.length + 1);
    const end = start + random(text.length - start + 1);
    const insertion = inserts[random(inserts.length)];
    const version = document.version;
    document.applyEdit({ start, end, text: insertion }, version);
    text = text.slice(0, start) + insertion + text.slice(end);
    assertDocument(document, text);
    assert.equal(document.version, version + 1);
  }
});
test('stale and invalid edits fail without modifying the document', () => {
  const document = new TextDocument('test:ranges', 'text', 'abc');
  for (const edit of [{start:-1,end:0,text:''},{start:2,end:1,text:''},{start:0,end:4,text:''},
    {start:0.5,end:1,text:''}]) assert.throws(() => document.applyEdit(edit), /range/);
  assert.throws(() => document.applyEdit({start:0,end:1,text:'z'}, 0), /version/);
  assertDocument(document, 'abc');
  assert.equal(document.version, 1);
});
test('multiline comments and strings retain state and exact text', () => {
  const provider = language.getProvider('javascript');
  let first = provider.tokenizeLine('const x = /* open', '');
  assert.equal(first.outgoingState, '*/');
  const second = provider.tokenizeLine('continued */ 42;', first.outgoingState);
  assert.equal(second.outgoingState, '');
  assert.equal(second.tokens[0].type, 'comment');
  assert(second.tokens.some(token => token.type === 'number' && token.value === '42'));
  for (const text of ["'unfinished\\", '/* unfinished', '`unfinished', '中文🙂 "a\\\"b"']) {
    const line = provider.tokenizeLine(text, '');
    assert.equal(line.tokens.map(token => token.value).join(''), text);
    line.tokens.forEach(token => assert(token.start >= 0 && token.end <= text.length && token.end > token.start));
  }
  const plain = language.getProvider('text').tokenizeLine('const // 42', '');
  assert.deepEqual(plain.tokens.map(token => token.type), ['text']);
  const escapedTemplate = provider.tokenizeLine('`a\\`b` + 42', '');
  assert.equal(escapedTemplate.outgoingState, '');
  assert.equal(escapedTemplate.tokens[0].value, '`a\\`b`');
});
test('Markdown fences retain state until a matching closing marker', () => {
  const provider = language.getProvider('markdown');
  const first = provider.tokenizeLine('```js','');
  assert.equal(first.outgoingState,'```');
  assert.equal(provider.tokenizeLine('~~~',first.outgoingState).outgoingState,'```');
  assert.equal(provider.tokenizeLine('``` trailing',first.outgoingState).outgoingState,'```');
  assert.equal(provider.tokenizeLine('````',first.outgoingState).outgoingState,'');
  assert.equal(provider.tokenizeLine('# 标题','').tokens[0].type,'keyword');
  const inline = provider.tokenizeLine('元代码 **bold** `code` [link](url)','');
  assert.equal(inline.tokens.map(token => token.value).join(''),inline.text);
});
test('Lua block comments override line comments and retain multiline state', () => {
  assert.equal(LanguageRegistryService.getInstance().getLanguageFromFileName('sample.LUA'), 'lua');
  const provider = language.getProvider('lua');
  const first = provider.tokenizeLine('--[[ long comment', '');
  assert.equal(first.outgoingState, ']]');
  const second = provider.tokenizeLine('end ]] local n = 42', first.outgoingState);
  assert.equal(second.outgoingState, '');
  assert.equal(second.tokens[0].type, 'comment');
  assert(second.tokens.some(token => token.type === 'keyword' && token.value === 'local'));
});
test('SQL language association and keywords support mixed case', () => {
  assert.equal(LanguageRegistryService.getInstance().getPreferredSuffix('SQL'), '.sql');
  const line = language.getProvider('sql').tokenizeLine("SeLeCt name FrOm users WHERE id = 42 -- comment", '');
  assert.deepEqual(line.tokens.filter(token => token.type === 'keyword').map(token => token.value), ['SeLeCt', 'FrOm', 'WHERE']);
  assert.equal(line.tokens.map(token => token.value).join(''), line.text);
});
test('incremental analysis matches a full rebuild after 300 multiline edits', () => {
  const document = new TextDocument('test:incremental', 'javascript', 'const a = 1;\n/* comment\nend */\nconsole.log(a);');
  const session = new HighlightSession(language.getProvider('javascript'));
  session.update(document);
  const inserts = ['', '\n', '/*', '*/', '`', '"abc"', 'const x = 42;', '// comment'];
  for (let index = 0; index < 300; index++) {
    const start = random(document.getText().length + 1);
    const end = start + random(document.getText().length - start + 1);
    document.applyEdit({start, end, text:inserts[random(inserts.length)]});
    session.update(document);
    const full = new HighlightSession(language.getProvider('javascript'));
    full.update(document);
    for (let line = 0; line < document.getLineCount(); line++) assert.deepEqual(session.getLine(line), full.getLine(line));
  }
});
test('an ordinary single-line edit reuses the unchanged lexical suffix', () => {
  const document = new TextDocument('test:convergence', 'javascript', 'const a = 1;\nconst b = 2;\nconsole.log(a, b);');
  const session = new HighlightSession(language.getProvider('javascript'));
  session.update(document);
  const suffix = session.getLine(2);
  document.applyEdit({start:document.getLineOffset(1) + 10,end:document.getLineOffset(1) + 11,text:'3'});
  const update = session.update(document);
  assert.equal(update.analyzedLines, 1);
  assert.equal(session.getLine(2), suffix);
});
test('reopening a document session reuses its cached analysis per version', () => {
  const editor = store.open('test:shared', 'javascript', 'const n = 42;');
  const first = editor.ensureHighlight();
  const reopened = store.open('test:shared', 'javascript', editor.document.getText());
  assert.equal(editor, reopened);
  assert.equal(reopened.ensureHighlight(), first);
  editor.document.applyEdit({start:10,end:12,text:'43'});
  const next = reopened.ensureHighlight();
  assert.equal(next.fromVersion, first.version);
  assert.equal(editor.ensureHighlight(), next);
  assert(next.generation > first.generation);
  store.close('test:shared');
  assert.equal(store.get('test:shared'), undefined);
});
test('provider registration and disposal invalidate existing shared caches', () => {
  const session = store.open('test:provider', 'javascript', 'const n = 42;');
  const before = session.ensureHighlight();
  const provider = new GrammarLanguageProvider({id:'javascript',extensions:[],keywords:['n']});
  const remove = language.registerProvider(provider);
  const after = session.ensureHighlight();
  assert(after.generation > before.generation);
  assert.equal(after.version, before.version);
  assert(session.highlight.getLine(0).tokens.some(token => token.type === 'keyword' && token.value === 'n'));
  remove(); remove();
  assert(session.ensureHighlight().generation > after.generation);
  store.close('test:provider');
});
test('language overrides restore correctly with repeated and out-of-order disposal', () => {
  const registry = LanguageRegistryService.getInstance();
  const original = language.getProvider('javascript');
  const a = new GrammarLanguageProvider({id:'JavaScript',extensions:[],keywords:[]});
  const b = new GrammarLanguageProvider({id:'javascript',extensions:[],keywords:['b']});
  const removeA = language.registerProvider(a);
  const removeB = language.registerProvider(b);
  const removeAgainA = language.registerProvider(a);
  removeA(); removeA();
  assert.equal(language.getProvider('JAVASCRIPT'), a);
  removeAgainA(); assert.equal(language.getProvider('javascript'), b);
  removeB(); assert.equal(language.getProvider('javascript'), original);
  const first = registry.registerExtensions('demo-a', ['.JS','js']);
  const second = registry.registerExtensions('demo-b', ['js']);
  first(); first(); assert.equal(registry.getLanguageFromPath('F:\\x\\file.JS'), 'demo-b');
  second(); assert.equal(registry.getLanguageFromFileName('file.js'), 'javascript');
  const preferred = registry.registerExtensions('TestLanguage',['.demo','.demo2']);
  assert.equal(registry.getPreferredSuffix('testlanguage'),'.demo');
  assert.equal(registry.getLanguageFromFileName('a.demo2'),'testlanguage');
  preferred(); assert.equal(registry.getPreferredSuffix('testlanguage'),'.txt');
  assert.throws(() => language.registerDefinition({id:'invalid',extensions:['invalid'],keywords:[],
    blocks:[{open:'',close:'*/',token:'comment'}]}), /Invalid language/);
  assert.equal(registry.getLanguageFromFileName('a.invalid'),'text');
});
function workspace(uri = 'test:extension', text = 'const a = 1;  \r\n\t') {
  const session = store.open(uri, 'javascript', text);
  let notified;
  const host = new ExtensionHost({getActiveDocument:() => session.document.snapshot(),
    onDocumentChanged:snapshot => { notified = snapshot; }});
  return {host, session, get notified() { return notified; }};
}
test('real text-tools commands edit versioned documents and notify the workspace', async () => {
  const target = workspace();
  target.host.activate(new TextToolsExtension());
  await target.host.commands.execute('origo.text-tools.trimTrailingWhitespace');
  assert.equal(target.session.document.getText(), 'const a = 1;\r\n');
  assert.equal(target.notified.version, target.session.document.version);
  await target.host.commands.execute('origo.text-tools.normalizeLineEndings');
  assert.equal(target.session.document.getText(), 'const a = 1;\n');
  target.host.deactivate('origo.text-tools');
  assert.equal(target.host.commands.list().length, 0);
  await assert.rejects(target.host.commands.execute('origo.text-tools.normalizeLineEndings'), /Unknown command/);
});
test('failed activation rolls back all contributed commands and languages', () => {
  const target = workspace('test:rollback');
  let context;
  const manifest = {id:'test.rollback',name:'Test',version:'1.0.0',apiVersion:1,capabilities:['commands','languages']};
  assert.throws(() => target.host.activate({manifest, activate:api => {
    context = api;
    api.registerCommand('test.rollback.command', 'Test', () => {});
    api.registerLanguage({id:'testlang',extensions:['origotest'],keywords:['demo']});
    throw new Error('activation failed');
  }}), /activation failed/);
  assert.equal(target.host.commands.list().length, 0);
  assert.equal(LanguageRegistryService.getInstance().getLanguageFromFileName('a.origotest'), 'text');
  assert.throws(() => context.registerCommand('test.rollback.other', 'Other', () => {}), /deactivated/);
});
test('capabilities, namespaces and duplicate ids are enforced', () => {
  const target = workspace('test:permissions');
  let context;
  const manifest = {id:'test.commands',name:'Test',version:'1.0.0',apiVersion:1,capabilities:['commands']};
  target.host.activate({manifest,activate:api => { context = api; }});
  assert.throws(() => context.getActiveDocument(), /Undeclared/);
  assert.throws(() => context.registerCommand('other.command','Other',() => {}), /namespace/);
  const remove = context.registerCommand('test.commands.command','Test',() => {});
  assert.throws(() => context.registerCommand('test.commands.command','Test',() => {}), /duplicate/);
  remove(); remove();
  assert.equal(target.host.commands.list().length, 0);
  assert.throws(() => target.host.activate({manifest,activate:() => {}}), /already active/);
  target.host.dispose();
  assert.throws(() => context.registerCommand('test.commands.command','Test',() => {}), /deactivated/);
  assert.throws(() => target.host.activate({manifest:{...manifest,apiVersion:2},activate:() => {}}), /Unsupported/);
});
test('an asynchronous extension edit cannot overwrite newer user typing', async () => {
  const target = workspace('test:async', 'abc');
  let resume;
  const waiting = new Promise(resolve => { resume = resolve; });
  target.host.activate({manifest:{id:'test.async',name:'Test',version:'1.0.0',apiVersion:1,
    capabilities:['commands','documents.read','documents.write']},activate:context => {
      context.registerCommand('test.async.edit','Edit',async () => {
        const snapshot = context.getActiveDocument();
        await waiting;
        context.applyEdit(snapshot.uri,snapshot.version,{start:0,end:3,text:'old'});
      });
    }});
  const execution = target.host.commands.execute('test.async.edit');
  target.session.document.applyEdit({start:3,end:3,text:'new'});
  resume();
  await assert.rejects(execution, /version conflict/);
  assert.equal(target.session.document.getText(),'abcnew');
  target.host.dispose();
});
test('document history coalesces typing, supports cross-tab persistence and undo/redo', () => {
  const history = new DocumentHistory('a', 1, 50, 600);
  history.record('ab', 2, 'typing', 1000);
  history.record('abc', 3, 'typing', 1200);
  history.record('abc\n  ', 6, '', 1300);
  const s1 = history.undo();
  assert.deepEqual(s1, { text: 'abc', caret: 3 });
  const s2 = history.undo();
  assert.deepEqual(s2, { text: 'a', caret: 1 });
  assert.equal(history.undo(), undefined);
  assert.deepEqual(history.redo(), { text: 'abc', caret: 3 });
  const docSession = store.open('tab-history-1', 'javascript', 'x');
  docSession.history.record('xy', 2);
  assert.equal(store.open('tab-history-1', 'javascript', 'xy').history.undo().text, 'x');
  store.close('tab-history-1');
});
test('editing helper computes auto-indent, auto-pair and line/column offsets', () => {
  assert.equal(computeAutoIndent('  if (ok) {\n', 11), '    ');
  assert.equal(computeAutoIndent('    const a = 1;\n', 16), '    ');
  assert.equal(computeAutoPair('call(', 4, '(').closing, ')');
  assert.equal(computeAutoPair('call(x', 4, '('), undefined);
  assert.equal(computeAutoPair("it'", 2, "'"), undefined);
  const pos = offsetToLineColumn('alpha\nbeta\ngamma', 8);
  assert.deepEqual(pos, { line: 2, column: 3 });
  assert.equal(lineColumnToOffset('alpha\nbeta\ngamma', 2, 3), 8);
});

(async () => {
  for (const {name,body} of tests) { await body(); console.log('PASS:', name); }
  for (const count of [10000, 50000]) {
    const text = Array.from({length:count},(_,line) => `const value${line} = ${line};`).join('\n');
    const document = new TextDocument('benchmark:' + count,'javascript',text);
    const session = new HighlightSession(language.getProvider('javascript'));
    let started = performance.now();
    const initial = session.update(document);
    const fullMs = performance.now() - started;
    const offset = document.getLineOffset(Math.floor(count / 2));
    started = performance.now();
    document.applyEdit({start:offset,end:offset,text:' '});
    const update = session.update(document);
    const editMs = performance.now() - started;
    assert.equal(initial.analyzedLines,count);
    assert.equal(update.analyzedLines,1);
    console.log(`BENCH desktop core: ${count} lines; full ${fullMs.toFixed(1)} ms; edit+analysis ${editMs.toFixed(1)} ms; analyzed ${update.analyzedLines} line.`);
  }
  console.log(`${tests.length} core checks passed. These timings exclude ArkUI layout and device rendering.`);
})().catch(error => { console.error(error); process.exitCode = 1; });
