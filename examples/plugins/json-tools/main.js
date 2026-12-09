function parseOrReport(document, api) {
  try {
    return JSON.parse(document.text);
  } catch (error) {
    api.log('[JSON Error] ' + (error && error.message ? error.message : String(error)));
    return undefined;
  }
}

self.origoPlugin = {
  commands: {
    'origo.json-tools.format': (_context, api) => {
      const document = api.getActiveDocument();
      if (!document) { return { exitCode: 1 }; }
      const parsed = parseOrReport(document, api);
      if (parsed === undefined) { return { exitCode: 1 }; }
      const formatted = JSON.stringify(parsed, null, 2) + '\n';
      api.log('JSON 已格式化');
      return { edit: api.replaceDocument(document, formatted) };
    },
    'origo.json-tools.minify': (_context, api) => {
      const document = api.getActiveDocument();
      if (!document) { return { exitCode: 1 }; }
      const parsed = parseOrReport(document, api);
      if (parsed === undefined) { return { exitCode: 1 }; }
      const minified = JSON.stringify(parsed);
      api.log('JSON 已压缩');
      return { edit: api.replaceDocument(document, minified) };
    },
    'origo.json-tools.validate': (_context, api) => {
      const document = api.getActiveDocument();
      if (!document) { return { exitCode: 1 }; }
      const parsed = parseOrReport(document, api);
      if (parsed === undefined) { return { exitCode: 1 }; }
      const kind = Array.isArray(parsed) ? `数组 (${parsed.length} 项)` :
        (parsed && typeof parsed === 'object' ? `对象 (${Object.keys(parsed).length} 个键)` : typeof parsed);
      api.log(`JSON 校验通过：${kind}`);
      return { exitCode: 0 };
    }
  }
};
