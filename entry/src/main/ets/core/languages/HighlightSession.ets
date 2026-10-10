import { TextDocument } from '../document/TextDocument';
import { LanguageProvider, TokenizedLine } from './LanguageDefinition';

export interface HighlightUpdate { firstLine: number; endLine: number; analyzedLines: number; }

// Re-analyze from the first changed line until lexical state and text converge.
// Unchanged suffix lines keep their tokens, including after line insertions/deletions.
export class HighlightSession {
  private lines: TokenizedLine[] = [];
  private provider: LanguageProvider;
  constructor(provider: LanguageProvider) { this.provider = provider; }

  getLine(index: number): TokenizedLine { return this.lines[index]; }
  resetProvider(provider: LanguageProvider): void { this.provider = provider; this.lines = []; }

  update(document: TextDocument): HighlightUpdate {
    const count = document.getLineCount();
    const old = this.lines;
    let first = 0;
    while (first < count && first < old.length && old[first].text === document.getLine(first)) { first++; }
    if (first === count && first === old.length) { return { firstLine: first, endLine: first, analyzedLines: 0 }; }
    let suffix = 0;
    while (suffix < count - first && suffix < old.length - first &&
      old[old.length - 1 - suffix].text === document.getLine(count - 1 - suffix)) { suffix++; }
    let next = old.slice(0, first);
    let state = first > 0 ? next[first - 1].outgoingState : '';
    let analyzed = 0;
    let end = count;
    for (let line = first; line < count; line++) {
      const oldIndex = old.length - count + line;
      if (line >= count - suffix && oldIndex >= 0 && old[oldIndex].incomingState === state) {
        next = next.concat(old.slice(oldIndex));
        end = line;
        break;
      }
      const result = this.provider.tokenizeLine(document.getLine(line), state);
      next.push(result);
      state = result.outgoingState;
      analyzed++;
    }
    this.lines = next;
    return { firstLine: first, endLine: end, analyzedLines: analyzed };
  }
}
