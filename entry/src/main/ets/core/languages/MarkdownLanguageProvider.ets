import { CodeToken, LanguageProvider, TokenizedLine } from './LanguageDefinition';

// Source highlighting only. Markdown rendering is a separate preview-provider concern.
export class MarkdownLanguageProvider implements LanguageProvider {
  readonly id: string = 'markdown';

  tokenizeLine(text: string, previousState: string): TokenizedLine {
    const fence = text.match(/^\s{0,3}(`{3,}|~{3,})/);
    if (previousState) {
      const closes = fence && fence[1][0] === previousState[0] && fence[1].length >= previousState.length &&
        text.substring(fence[0].length).trim() === '';
      return this.wholeLine(text, 'string', previousState, closes ? '' : previousState);
    }
    if (fence) { return this.wholeLine(text, 'string', '', fence[1]); }
    if (/^\s{0,3}#{1,6}\s/.test(text)) { return this.wholeLine(text, 'keyword', '', ''); }
    if (/^\s*>/.test(text)) { return this.wholeLine(text, 'comment', '', ''); }
    const tokens: CodeToken[] = [];
    const pattern = /(`+)([^`]*?)\1|\*\*[^*]+\*\*|__[^_]+__|!?\[[^\]]*\]\([^)]*\)/g;
    let position = 0;
    let match: RegExpExecArray | null;
    while ((match = pattern.exec(text)) !== null) {
      if (match.index > position) {
        tokens.push({ type: 'text', start: position, end: match.index, value: text.substring(position, match.index) });
      }
      position = match.index + match[0].length;
      tokens.push({ type: match[0].startsWith('`') ? 'string' : 'keyword', start: match.index,
        end: position, value: match[0] });
    }
    if (position < text.length) {
      tokens.push({ type: 'text', start: position, end: text.length, value: text.substring(position) });
    }
    return { text, tokens, incomingState: '', outgoingState: '' };
  }

  private wholeLine(text: string, type: string, incomingState: string, outgoingState: string): TokenizedLine {
    return { text, incomingState, outgoingState,
      tokens: text.length > 0 ? [{ type, start: 0, end: text.length, value: text }] : [] };
  }
}
