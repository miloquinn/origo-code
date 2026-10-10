/**
 * Markdown 预览组件
 * 使用 Web 组件渲染 Markdown HTML，支持主题切换
 */
import { ThemeColors } from '../../models/EditorModels'
import { MarkdownService } from '../../services/MarkdownService'
import { webview } from '@kit.ArkWeb'

@Component
export struct MarkdownPreview {
  @Prop markdown: string = ''
  @Prop colors: ThemeColors
  @Prop isDark: boolean = false

  private markdownService: MarkdownService = MarkdownService.getInstance()
  private webController: webview.WebviewController = new webview.WebviewController()

  aboutToAppear() {
    this.loadMarkdown()
  }

  /**
   * 加载 Markdown 内容
   */
  private loadMarkdown(): void {
    const html = this.generateHtmlPage()
    this.webController.loadData(html, 'text/html', 'UTF-8')
  }

  /**
   * 生成完整的 HTML 页面
   */
  private generateHtmlPage(): string {
    const content = this.markdownService.convertToHtml(this.markdown)
    const css = this.generateCSS()

    return `
<!DOCTYPE html>
<html>
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
  <style>
    ${css}
  </style>
</head>
<body>
  <div class="markdown-body">
    ${content}
  </div>
</body>
</html>
    `
  }

  /**
   * 生成 CSS 样式（支持深色/浅色主题）
   */
  private generateCSS(): string {
    return `
      * {
        margin: 0;
        padding: 0;
        box-sizing: border-box;
      }

      body {
        font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', 'Roboto', 'Helvetica', 'Arial', sans-serif;
        font-size: 16px;
        line-height: 1.6;
        color: ${this.colors.textPrimary};
        background-color: ${this.colors.editorBg};
        padding: 16px;
        overflow-x: hidden;
      }

      .markdown-body {
        max-width: 900px;
        margin: 0 auto;
      }

      /* 标题样式 */
      h1, h2, h3, h4, h5, h6 {
        margin-top: 24px;
        margin-bottom: 16px;
        font-weight: 600;
        line-height: 1.25;
        color: ${this.colors.textPrimary};
      }

      h1 {
        font-size: 2em;
        padding-bottom: 0.3em;
        border-bottom: 1px solid ${this.colors.divider};
      }

      h2 {
        font-size: 1.5em;
        padding-bottom: 0.3em;
        border-bottom: 1px solid ${this.colors.divider};
      }

      h3 {
        font-size: 1.25em;
      }

      h4 {
        font-size: 1em;
      }

      h5 {
        font-size: 0.875em;
      }

      h6 {
        font-size: 0.85em;
        color: ${this.colors.textSecondary};
      }

      /* 段落 */
      p {
        margin-top: 0;
        margin-bottom: 16px;
      }

      /* 链接 */
      a {
        color: ${this.colors.primary};
        text-decoration: none;
      }

      a:hover {
        text-decoration: underline;
      }

      /* 加粗和斜体 */
      strong {
        font-weight: 600;
      }

      em {
        font-style: italic;
      }

      /* 代码块 */
      pre {
        padding: 16px;
        overflow: auto;
        font-size: 85%;
        line-height: 1.45;
        background-color: ${this.isDark ? '#0d1117' : '#f6f8fa'};
        border-radius: 6px;
        margin-bottom: 16px;
      }

      pre code {
        display: inline;
        padding: 0;
        margin: 0;
        overflow: visible;
        line-height: inherit;
        word-wrap: normal;
        background-color: transparent;
        border: 0;
      }

      /* 行内代码 */
      code {
        padding: 0.2em 0.4em;
        margin: 0;
        font-size: 85%;
        font-family: 'Monaco', 'Menlo', 'Consolas', monospace;
        background-color: ${this.isDark ? 'rgba(110,118,129,0.4)' : 'rgba(175,184,193,0.2)'};
        border-radius: 3px;
        color: ${this.colors.syntaxKeyword};
      }

      /* 列表 */
      ul, ol {
        margin-top: 0;
        margin-bottom: 16px;
        padding-left: 2em;
      }

      li {
        margin-top: 0.25em;
      }

      li + li {
        margin-top: 0.25em;
      }

      /* 引用 */
      blockquote {
        margin: 0 0 16px 0;
        padding: 0 1em;
        color: ${this.colors.textSecondary};
        border-left: 0.25em solid ${this.colors.divider};
      }

      blockquote > :first-child {
        margin-top: 0;
      }

      blockquote > :last-child {
        margin-bottom: 0;
      }

      /* 分割线 */
      hr {
        height: 0.25em;
        padding: 0;
        margin: 24px 0;
        background-color: ${this.colors.divider};
        border: 0;
      }

      /* 图片 */
      img {
        max-width: 100%;
        height: auto;
        margin: 16px 0;
        border-radius: 6px;
      }

      /* 表格 */
      table {
        border-spacing: 0;
        border-collapse: collapse;
        width: 100%;
        margin-bottom: 16px;
        overflow: auto;
      }

      table th {
        font-weight: 600;
        padding: 6px 13px;
        border: 1px solid ${this.colors.border};
        background-color: ${this.colors.surfaceVariant};
      }

      table td {
        padding: 6px 13px;
        border: 1px solid ${this.colors.border};
      }

      table tr {
        background-color: ${this.colors.surface};
        border-top: 1px solid ${this.colors.border};
      }

      table tr:nth-child(2n) {
        background-color: ${this.colors.surfaceVariant};
      }

      /* 任务列表 */
      input[type="checkbox"] {
        margin-right: 0.5em;
      }
    `
  }

  build() {
    Column() {
      Web({ src: '', controller: this.webController })
        .width('100%')
        .height('100%')
        .backgroundColor(this.colors.editorBg)
        .domStorageAccess(false)
        .javaScriptAccess(false)
        .onPageBegin(() => {
          this.loadMarkdown()
        })
    }
    .width('100%')
    .height('100%')
  }
}
