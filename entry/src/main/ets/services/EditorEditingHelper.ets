export interface LineColumn {
  line: number;
  column: number;
}

export interface AutoPairResult {
  closing: string;
  caretDelta: number;
}

const PAIR_MAP: Map<string, string> = new Map<string, string>([
  ['(', ')'],
  ['[', ']'],
  ['{', '}'],
  ['"', '"'],
  ["'", "'"]
]);

export function offsetToLineColumn(text: string, offset: number): LineColumn {
  const clamped = Math.max(0, Math.min(text.length, offset));
  let line = 1;
  let lineStart = 0;
  for (let i = 0; i < clamped; i++) {
    if (text.charCodeAt(i) === 10) {
      line++;
      lineStart = i + 1;
    }
  }
  return { line, column: clamped - lineStart + 1 };
}

export function lineColumnToOffset(text: string, line: number, column: number): number {
  const targetLine = Math.max(1, line);
  const targetColumn = Math.max(1, column);
  let currentLine = 1;
  let index = 0;
  while (currentLine < targetLine && index < text.length) {
    if (text.charCodeAt(index) === 10) {
      currentLine++;
    }
    index++;
  }
  let lineEnd = text.indexOf('\n', index);
  if (lineEnd < 0) {
    lineEnd = text.length;
  }
  return Math.min(lineEnd, index + targetColumn - 1);
}

/**
 * Computes leading indentation to insert right after an interactive '\n' at `newlineOffset`
 * (where `documentText` already includes the inserted '\n' at `newlineOffset`).
 */
export function computeAutoIndent(documentText: string, newlineOffset: number): string {
  if (newlineOffset < 0 || newlineOffset >= documentText.length || documentText.charAt(newlineOffset) !== '\n') {
    return '';
  }
  const prevLineEnd = newlineOffset;
  const prevNewline = documentText.lastIndexOf('\n', prevLineEnd - 1);
  const prevLineStart = prevNewline >= 0 ? prevNewline + 1 : 0;
  const prevLine = documentText.substring(prevLineStart, prevLineEnd);
  const indentMatch = prevLine.match(/^[ \t]*/);
  const baseIndent = indentMatch ? indentMatch[0] : '';
  const trimmed = prevLine.trimEnd();
  if (!trimmed) {
    return baseIndent;
  }
  const lastChar = trimmed.charAt(trimmed.length - 1);
  if (lastChar === '{' || lastChar === ':' || lastChar === '(' || lastChar === '[') {
    return baseIndent + '  ';
  }
  return baseIndent;
}

/**
 * Returns the closing delimiter if `insertedChar` at `insertOffset` (after insertion, so caret is at `insertOffset + 1`)
 * should auto-close. Avoids pairing quotes/brackets inside identifiers or before non-delimiter text.
 */
export function computeAutoPair(documentText: string, insertOffset: number, insertedChar: string): AutoPairResult | undefined {
  const closing = PAIR_MAP.get(insertedChar);
  if (!closing) {
    return undefined;
  }
  const afterOffset = insertOffset + 1;
  const nextChar = afterOffset < documentText.length ? documentText.charAt(afterOffset) : '';
  if (nextChar && !/[\s)\]},;:]/.test(nextChar)) {
    return undefined;
  }
  if (insertedChar === '"' || insertedChar === "'") {
    const prevChar = insertOffset > 0 ? documentText.charAt(insertOffset - 1) : '';
    if (prevChar && /[A-Za-z0-9_\\]/.test(prevChar)) {
      return undefined;
    }
  }
  return { closing, caretDelta: 0 };
}
