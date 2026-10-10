export interface DocumentEdit {
  start: number;
  end: number;
  text: string;
}

export interface DocumentSnapshot {
  uri: string;
  languageId: string;
  version: number;
  text: string;
}

// Offsets are UTF-16, the same indexing used by ArkUI and JavaScript strings.
// This model has no UI, file-system or execution dependencies.
export class TextDocument {
  readonly uri: string;
  languageId: string;
  version: number = 1;
  private text: string;
  private lines: string[];
  private offsets: number[] = [];

  constructor(uri: string, languageId: string, text: string = '') {
    this.uri = uri;
    this.languageId = languageId;
    this.text = text;
    this.lines = text.split('\n');
    this.reindex(0);
  }

  getText(): string { return this.text; }
  getLineCount(): number { return this.lines.length; }
  getLine(index: number): string { return this.lines[index] || ''; }
  getLineOffset(index: number): number { return this.offsets[index] ?? this.text.length; }

  lineAt(offset: number): number {
    const target = Math.max(0, Math.min(this.text.length, offset));
    let low = 0;
    let high = this.offsets.length - 1;
    while (low < high) {
      const middle = Math.ceil((low + high) / 2);
      if (this.offsets[middle] <= target) { low = middle; } else { high = middle - 1; }
    }
    return low;
  }

  applyEdit(edit: DocumentEdit, expectedVersion: number = this.version): void {
    if (expectedVersion !== this.version) { throw new Error('Document version conflict'); }
    if (!Number.isInteger(edit.start) || !Number.isInteger(edit.end) || edit.start < 0 ||
      edit.end < edit.start || edit.end > this.text.length) { throw new Error('Invalid document range'); }
    const first = this.lineAt(edit.start);
    const last = this.lineAt(edit.end);
    const replacement = this.lines[first].substring(0, edit.start - this.offsets[first]) + edit.text +
      this.lines[last].substring(edit.end - this.offsets[last]);
    this.lines = this.lines.slice(0, first).concat(replacement.split('\n'), this.lines.slice(last + 1));
    this.text = this.text.substring(0, edit.start) + edit.text + this.text.substring(edit.end);
    this.version++;
    this.reindex(first);
  }

  snapshot(): DocumentSnapshot {
    return { uri: this.uri, languageId: this.languageId, version: this.version, text: this.text };
  }

  private reindex(first: number): void {
    let offset = first === 0 ? 0 : this.offsets[first - 1] + this.lines[first - 1].length + 1;
    this.offsets.length = this.lines.length;
    for (let line = first; line < this.lines.length; line++) {
      this.offsets[line] = offset;
      offset += this.lines[line].length + 1;
    }
  }
}
