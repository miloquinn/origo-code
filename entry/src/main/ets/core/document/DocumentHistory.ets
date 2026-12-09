export interface HistoryState {
  text: string;
  caret: number;
}

interface HistorySnapshot {
  text: string;
  caret: number;
  timestamp: number;
  coalesceKey: string;
}

export class DocumentHistory {
  private readonly maxEntries: number;
  private readonly coalesceMs: number;
  private undoStack: HistorySnapshot[] = [];
  private redoStack: HistorySnapshot[] = [];
  private current: HistorySnapshot;

  constructor(initialText: string, initialCaret: number = 0, maxEntries: number = 100, coalesceMs: number = 600) {
    this.maxEntries = maxEntries;
    this.coalesceMs = coalesceMs;
    this.current = {
      text: initialText,
      caret: Math.max(0, Math.min(initialText.length, initialCaret)),
      timestamp: 0,
      coalesceKey: ''
    };
  }

  record(nextText: string, nextCaret: number, coalesceKey: string = '', now: number = Date.now()): void {
    const clampedCaret = Math.max(0, Math.min(nextText.length, nextCaret));
    if (nextText === this.current.text) {
      this.current = { text: nextText, caret: clampedCaret, timestamp: this.current.timestamp, coalesceKey: this.current.coalesceKey };
      return;
    }

    const canCoalesce = coalesceKey.length > 0 &&
      coalesceKey === this.current.coalesceKey &&
      (now - this.current.timestamp) <= this.coalesceMs &&
      this.undoStack.length > 0;

    if (!canCoalesce) {
      this.undoStack.push(this.current);
      if (this.undoStack.length > this.maxEntries) {
        this.undoStack.shift();
      }
    }

    this.current = { text: nextText, caret: clampedCaret, timestamp: now, coalesceKey };
    this.redoStack = [];
  }

  reset(text: string, caret: number = 0): void {
    this.undoStack = [];
    this.redoStack = [];
    this.current = {
      text,
      caret: Math.max(0, Math.min(text.length, caret)),
      timestamp: 0,
      coalesceKey: ''
    };
  }

  canUndo(): boolean { return this.undoStack.length > 0; }
  canRedo(): boolean { return this.redoStack.length > 0; }

  undo(): HistoryState | undefined {
    const previous = this.undoStack.pop();
    if (!previous) { return undefined; }
    this.redoStack.push(this.current);
    this.current = { text: previous.text, caret: previous.caret, timestamp: 0, coalesceKey: '' };
    return { text: this.current.text, caret: this.current.caret };
  }

  redo(): HistoryState | undefined {
    const next = this.redoStack.pop();
    if (!next) { return undefined; }
    this.undoStack.push(this.current);
    this.current = { text: next.text, caret: next.caret, timestamp: 0, coalesceKey: '' };
    return { text: this.current.text, caret: this.current.caret };
  }

  currentState(): HistoryState {
    return { text: this.current.text, caret: this.current.caret };
  }
}
