/**
 * Markdown 预览组件
 */
import { MarkdownService } from '../services/MarkdownService';
import { ThemeService, Theme } from '../services/ThemeService';
import webview from '@ohos.web.webview';

@Component
export struct MarkdownPreview {
  @Prop @Watch('updatePreview') markdown: string = '';
  @Prop @Watch('updatePreview') theme: Theme = ThemeService.getInstance().getCurrentTheme();
  @State private html: string = '';

  private markdownService: MarkdownService = MarkdownService.getInstance();
  private webController: webview.WebviewController = new webview.WebviewController();
  private controllerReady: boolean = false;

  aboutToAppear(): void {
    this.updatePreview();
  }

  private updatePreview(): void {
    const contentHtml = this.markdownService.convertToHtml(this.markdown);
    this.html = this.wrapHtml(contentHtml);
    if (this.controllerReady) {
      try {
        this.webController.loadData(this.html, 'text/html', 'UTF-8');
      } catch (_) {}
    }
  }

  private wrapHtml(content: string): string {
    return `<!DOCTYPE html>
<html>
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <style>
    * { margin: 0; padding: 0; box-sizing: border-box; }
    body {
      font-family: -apple-system, BlinkMacSystemFont, "HarmonyOS Sans", sans-serif;
      font-size: 15px;
      line-height: 1.65;
      color: ${this.theme.colors.text};
      background-color: ${this.theme.colors.background};
      padding: 20px;
      word-break: break-word;
    }
    h1, h2, h3, h4, h5, h6 {
      margin-top: 20px;
      margin-bottom: 12px;
      font-weight: 600;
      line-height: 1.3;
      color: ${this.theme.colors.text};
    }
    h1 { font-size: 1.75em; border-bottom: 1px solid ${this.theme.colors.border}; padding-bottom: 0.3em; }
    h2 { font-size: 1.4em; border-bottom: 1px solid ${this.theme.colors.border}; padding-bottom: 0.25em; }
    h3 { font-size: 1.15em; }
    p { margin-bottom: 14px; }
    hr { border: none; border-top: 1px solid ${this.theme.colors.border}; margin: 18px 0; }
    a { color: ${this.theme.colors.primary}; text-decoration: none; }
    code {
      padding: 2px 6px;
      font-size: 88%;
      background-color: ${this.theme.colors.surface};
      border-radius: 4px;
      font-family: monospace;
    }
    pre {
      padding: 14px;
      overflow-x: auto;
      font-size: 13px;
      line-height: 1.5;
      background-color: ${this.theme.editor.background};
      border-radius: 8px;
      margin-bottom: 16px;
    }
    pre code { padding: 0; background-color: transparent; color: ${this.theme.editor.text}; }
    ul, ol { padding-left: 1.6em; margin-bottom: 14px; }
    li { margin-bottom: 4px; }
    blockquote {
      padding: 4px 12px;
      color: ${this.theme.colors.textSecondary};
      border-left: 3px solid ${this.theme.colors.primary};
      margin-bottom: 14px;
    }
    img { max-width: 100%; height: auto; border-radius: 6px; }
    table { border-collapse: collapse; width: 100%; margin-bottom: 16px; }
    table th, table td { padding: 8px 10px; border: 1px solid ${this.theme.colors.border}; text-align: left; }
    table th { background-color: ${this.theme.colors.surface}; font-weight: 600; }
  </style>
</head>
<body>${content}</body>
</html>`;
  }

  build() {
    Column() {
      Web({ src: '', controller: this.webController })
        .javaScriptAccess(false)
        .domStorageAccess(false)
        .fileAccess(false)
        .width('100%')
        .height('100%')
        .backgroundColor(this.theme.colors.background)
        .onControllerAttached(() => {
          this.controllerReady = true;
          this.webController.loadData(this.html, 'text/html', 'UTF-8');
        })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.theme.colors.background)
  }
}
