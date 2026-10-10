import { ExtensionContext, ExtensionManifest, NativeExtension } from '../core/extensions/ExtensionApi';

// A working native extension and a small contribution example for new maintainers.
export class TextToolsExtension implements NativeExtension {
  readonly manifest: ExtensionManifest = {
    id: 'origo.text-tools', name: '文本工具', version: '1.0.0', apiVersion: 1,
    capabilities: ['documents.read', 'documents.write', 'commands']
  };

  activate(context: ExtensionContext): void {
    context.registerCommand('origo.text-tools.trimTrailingWhitespace', '删除行尾空格', () => {
      const document = context.getActiveDocument();
      if (!document) { return; }
      const text = document.text.replace(/[\t ]+(?=\r?$)/gm, '');
      if (text !== document.text) {
        context.applyEdit(document.uri, document.version, { start: 0, end: document.text.length, text });
      }
    });
    context.registerCommand('origo.text-tools.normalizeLineEndings', '转换为 LF 换行', () => {
      const document = context.getActiveDocument();
      if (!document) { return; }
      const text = document.text.replace(/\r\n?/g, '\n');
      if (text !== document.text) {
        context.applyEdit(document.uri, document.version, { start: 0, end: document.text.length, text });
      }
    });
  }
}
