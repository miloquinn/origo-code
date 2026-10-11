export interface CodeToken { type: string; start: number; end: number; value: string; }

export interface BlockDelimiter { open: string; close: string; token: string; }
export interface LanguageDefinition {
  id: string;
  extensions: string[];
  keywords: string[];
  lineComment?: string;
  blocks?: BlockDelimiter[];
}

export interface TokenizedLine {
  text: string;
  tokens: CodeToken[];
  incomingState: string;
  outgoingState: string;
}

export interface LanguageProvider {
  readonly id: string;
  tokenizeLine(text: string, previousState: string): TokenizedLine;
}

export class GrammarLanguageProvider implements LanguageProvider {
  readonly id: string;
  private definition: LanguageDefinition;
  private keywords: Set<string>;

  constructor(definition: LanguageDefinition) {
    if (!definition.id.trim() || (definition.blocks || []).some((block: BlockDelimiter) =>
      !block.open || !block.close)) { throw new Error('Invalid language definition'); }
    this.id = definition.id;
    this.definition = definition;
    this.keywords = new Set(definition.keywords);
  }

  tokenizeLine(text: string, previousState: string): TokenizedLine {
    if (this.id === 'text') {
      return { text, incomingState: '', outgoingState: '', tokens: [
        { type: 'text', start: 0, end: text.length, value: text }
      ] };
    }
    const tokens: CodeToken[] = [];
    const blocks = this.definition.blocks || [];
    let state = previousState;
    let position = 0;
    while (position < text.length) {
      const start = position;
      let type = 'text';
      if (state) {
        const block = blocks.find((item: BlockDelimiter) => item.close === state);
        const close = this.findClose(text, state, position, block?.token === 'string');
        type = block?.token || 'comment';
        position = close < 0 ? text.length : close + state.length;
        if (close >= 0) { state = ''; }
      } else if (this.definition.lineComment && text.startsWith(this.definition.lineComment, position) &&
        !blocks.some((item: BlockDelimiter) => text.startsWith(item.open, position))) {
        type = 'comment';
        position = text.length;
      } else {
        const block = blocks.find((item: BlockDelimiter) => text.startsWith(item.open, position));
        if (block) {
          type = block.token;
          const close = this.findClose(text, block.close, position + block.open.length, block.token === 'string');
          position = close < 0 ? text.length : close + block.close.length;
          if (close < 0) { state = block.close; }
        } else if (text[position] === '"' || text[position] === "'") {
          type = 'string';
          const quote = text[position++];
          while (position < text.length) {
            if (text[position] === '\\') { position = Math.min(text.length, position + 2); }
            else if (text[position++] === quote) { break; }
          }
        } else if (/\d/.test(text[position])) {
          type = 'number';
          position++;
          while (position < text.length && /[\w.]/.test(text[position])) { position++; }
        } else if (/[a-zA-Z_$]/.test(text[position])) {
          position++;
          while (position < text.length && /[a-zA-Z0-9_$]/.test(text[position])) { position++; }
          const word = text.substring(start, position);
          let lookAhead = position;
          while (lookAhead < text.length && /\s/.test(text[lookAhead])) { lookAhead++; }
          type = this.keywords.has(this.id === 'sql' ? word.toLowerCase() : word) ? 'keyword' :
            (/^[A-Z]/.test(word) ? 'type' : (text[lookAhead] === '(' ? 'function' : 'text'));
        } else {
          type = '+-*/=<>!&|?:%'.includes(text[position]) ? 'operator' : 'text';
          position++;
        }
      }
      const value = text.substring(start, position);
      const previous = tokens[tokens.length - 1];
      if (previous && previous.type === type && previous.end === start) {
        previous.end = position;
        previous.value += value;
      } else { tokens.push({ type, start, end: position, value }); }
    }
    return { text, tokens, incomingState: previousState, outgoingState: state };
  }

  private findClose(text: string, delimiter: string, start: number, escaped: boolean): number {
    let position = text.indexOf(delimiter, start);
    while (escaped && position >= 0) {
      let slashes = 0;
      for (let before = position - 1; before >= 0 && text[before] === '\\'; before--) { slashes++; }
      if (slashes % 2 === 0) { return position; }
      position = text.indexOf(delimiter, position + delimiter.length);
    }
    return position;
  }
}
