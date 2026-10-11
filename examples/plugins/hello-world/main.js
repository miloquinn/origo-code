self.origoPlugin = {
  commands: {
    'community.hello.append'(context, api) {
      const document = api.getActiveDocument();
      if (!document) throw new Error('请先打开文档');
      return { edit: api.replaceDocument(document, document.text + '\n// ORIGO_PLUGIN_OK') };
    }
  }
};
