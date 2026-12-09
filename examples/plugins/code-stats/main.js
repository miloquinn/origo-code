self.origoPlugin = {
  commands: {
    'origo.code-stats.analyze': (_context, api) => {
      const document = api.getActiveDocument();
      if (!document) { return { exitCode: 1 }; }
      const text = document.text || '';
      const lines = text.split(/\r?\n/);
      const nonEmptyLines = lines.filter((line) => line.trim().length > 0).length;
      const words = text.trim() ? text.trim().split(/\s+/).length : 0;
      const todos = (text.match(/\b(TODO|FIXME|XXX)\b/g) || []).length;
      api.log(`语言: ${document.languageId}`);
      api.log(`总行数: ${lines.length}（非空行: ${nonEmptyLines}）`);
      api.log(`字符数: ${text.length} · 词数: ${words}`);
      api.log(`待办标记 (TODO/FIXME/XXX): ${todos}`);
      return { exitCode: 0 };
    }
  }
};
