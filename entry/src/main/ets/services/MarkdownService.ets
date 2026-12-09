/**
 * Markdown 服务
 * 提供 Markdown 文件识别、安全 HTML 渲染与大纲提取
 */

export interface OutlineItem {
  level: number;
  text: string;
  line: number;
}

export interface MarkdownStats {
  words: number;
  characters: number;
  lines: number;
  headings: number;
}

export class MarkdownService {
  private static instance: MarkdownService | null = null;

  private constructor() {}

  public static getInstance(): MarkdownService {
    if (!MarkdownService.instance) {
      MarkdownService.instance = new MarkdownService();
    }
    return MarkdownService.instance;
  }

  public isMarkdownFile(fileName: string): boolean {
    const ext = fileName.split('.').pop()?.toLowerCase() || '';
    return ext === 'md' || ext === 'markdown';
  }

  private escapeHtml(raw: string): string {
    return raw
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }

  private sanitizeUrl(url: string): string {
    const trimmed = url.trim();
    if (/^(https?:\/\/|mailto:|#)/i.test(trimmed)) {
      return this.escapeHtml(trimmed);
    }
    return '#';
  }

  private renderInline(text: string): string {
    const codeTokens: string[] = [];
    let out = text.replace(/`([^`]+)`/g, (_m: string, code: string) => {
      const idx = codeTokens.length;
      codeTokens.push(`<code>${this.escapeHtml(code)}</code>`);
      return `\u0000CODE${idx}\u0000`;
    });

    out = this.escapeHtml(out);
    out = out.replace(/!\[([^\]]*)\]\(([^)]+)\)/g, (_m: string, alt: string, url: string) =>
      `<img src="${this.sanitizeUrl(url)}" alt="${alt}" />`);
    out = out.replace(/\[([^\]]+)\]\(([^)]+)\)/g, (_m: string, label: string, url: string) =>
      `<a href="${this.sanitizeUrl(url)}">${label}</a>`);
    out = out.replace(/~~([^~]+)~~/g, '<del>$1</del>');
    out = out.replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>');
    out = out.replace(/__([^_]+)__/g, '<strong>$1</strong>');
    out = out.replace(/\*([^*]+)\*/g, '<em>$1</em>');
    out = out.replace(/_([^_]+)_/g, '<em>$1</em>');

    out = out.replace(/\u0000CODE(\d+)\u0000/g, (_m: string, idx: string) => codeTokens[Number(idx)] || '');
    return out;
  }

  public convertToHtml(markdown: string): string {
    const lines = (markdown || '').replace(/\r\n/g, '\n').split('\n');
    const blocks: string[] = [];
    let i = 0;

    while (i < lines.length) {
      const line = lines[i];

      // Fenced code block
      const fenceMatch = line.match(/^```([A-Za-z0-9_+-]*)\s*$/);
      if (fenceMatch) {
        const codeLines: string[] = [];
        i++;
        while (i < lines.length && !/^```\s*$/.test(lines[i])) {
          codeLines.push(this.escapeHtml(lines[i]));
          i++;
        }
        i++;
        blocks.push(`<pre><code>${codeLines.join('\n')}</code></pre>`);
        continue;
      }

      if (!line.trim()) {
        i++;
        continue;
      }

      if (/^(\*{3,}|-{3,}|_{3,})\s*$/.test(line.trim())) {
        blocks.push('<hr />');
        i++;
        continue;
      }

      const headingMatch = line.match(/^(#{1,6})\s+(.+)$/);
      if (headingMatch) {
        const level = headingMatch[1].length;
        blocks.push(`<h${level}>${this.renderInline(headingMatch[2])}</h${level}>`);
        i++;
        continue;
      }

      // GFM table
      if (line.includes('|') && i + 1 < lines.length && /^\s*\|?(\s*:?-+:?\s*\|)+\s*:?-+:?\s*\|?\s*$/.test(lines[i + 1])) {
        const headers = this.splitTableRow(line);
        i += 2;
        const rows: string[][] = [];
        while (i < lines.length && lines[i].includes('|') && lines[i].trim().length > 0) {
          rows.push(this.splitTableRow(lines[i]));
          i++;
        }
        const ths = headers.map((cell: string) => `<th>${this.renderInline(cell)}</th>`).join('');
        const trs = rows.map((row: string[]) =>
          `<tr>${row.map((cell: string) => `<td>${this.renderInline(cell)}</td>`).join('')}</tr>`).join('');
        blocks.push(`<table><thead><tr>${ths}</tr></thead><tbody>${trs}</tbody></table>`);
        continue;
      }

      if (/^>\s?/.test(line)) {
        const quoteLines: string[] = [];
        while (i < lines.length && /^>\s?/.test(lines[i])) {
          quoteLines.push(this.renderInline(lines[i].replace(/^>\s?/, '')));
          i++;
        }
        blocks.push(`<blockquote>${quoteLines.join('<br />')}</blockquote>`);
        continue;
      }

      if (/^\s*[-*+]\s+/.test(line)) {
        const items: string[] = [];
        while (i < lines.length && /^\s*[-*+]\s+/.test(lines[i])) {
          items.push(`<li>${this.renderInline(lines[i].replace(/^\s*[-*+]\s+/, ''))}</li>`);
          i++;
        }
        blocks.push(`<ul>${items.join('')}</ul>`);
        continue;
      }

      if (/^\s*\d+\.\s+/.test(line)) {
        const items: string[] = [];
        while (i < lines.length && /^\s*\d+\.\s+/.test(lines[i])) {
          items.push(`<li>${this.renderInline(lines[i].replace(/^\s*\d+\.\s+/, ''))}</li>`);
          i++;
        }
        blocks.push(`<ol>${items.join('')}</ol>`);
        continue;
      }

      const paraLines: string[] = [];
      while (i < lines.length && lines[i].trim() !== '' &&
        !/^(#{1,6}\s|```|>|\s*[-*+]\s|\s*\d+\.\s|(\*{3,}|-{3,}|_{3,})\s*$)/.test(lines[i])) {
        paraLines.push(this.renderInline(lines[i]));
        i++;
      }
      blocks.push(`<p>${paraLines.join('<br />')}</p>`);
    }

    return blocks.join('\n');
  }

  private splitTableRow(row: string): string[] {
    let trimmed = row.trim();
    if (trimmed.startsWith('|')) { trimmed = trimmed.substring(1); }
    if (trimmed.endsWith('|')) { trimmed = trimmed.substring(0, trimmed.length - 1); }
    return trimmed.split('|').map((cell: string) => cell.trim());
  }

  public extractOutline(markdown: string): Array<OutlineItem> {
    const outline: Array<OutlineItem> = [];
    const lines = markdown.split('\n');

    lines.forEach((line, index) => {
      const match = line.match(/^(#{1,6})\s+(.+)$/);
      if (match) {
        const item: OutlineItem = {
          level: match[1].length,
          text: match[2],
          line: index + 1
        };
        outline.push(item);
      }
    });

    return outline;
  }

  public getStats(markdown: string): MarkdownStats {
    const lines = markdown.split('\n');
    const words = markdown.split(/\s+/).filter(word => word.length > 0).length;
    const characters = markdown.length;
    const headings = markdown.match(/^#{1,6}\s+/gm)?.length || 0;

    return {
      words,
      characters,
      lines: lines.length,
      headings
    };
  }
}
