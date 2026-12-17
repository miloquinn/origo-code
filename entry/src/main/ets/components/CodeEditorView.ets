import measure from '@ohos.measure';
import { TextDocument } from '../core/document/TextDocument';
import { DocumentStore, DocumentSession } from '../core/document/DocumentStore';
import { NativeUIService } from '../services/NativeUIService';
import { computeAutoIndent, computeAutoPair, offsetToLineColumn } from '../services/EditorEditingHelper';

export interface SearchMatchSpan {
  start: number;
  end: number;
}

export class EditorControllerBridge {
  private insertHandler?: (text: string, caretDelta: number) => void;
  private jumpHandler?: (offset: number, length: number) => void;
  private undoHandler?: () => boolean;
  private redoHandler?: () => boolean;

  attach(
    insertHandler: (text: string, caretDelta: number) => void,
    jumpHandler: (offset: number, length: number) => void,
    undoHandler: () => boolean,
    redoHandler: () => boolean
  ): void {
    this.insertHandler = insertHandler;
    this.jumpHandler = jumpHandler;
    this.undoHandler = undoHandler;
    this.redoHandler = redoHandler;
  }

  detach(): void {
    this.insertHandler = undefined;
    this.jumpHandler = undefined;
    this.undoHandler = undefined;
    this.redoHandler = undefined;
  }

  insertText(text: string, caretDelta: number = 0): void {
    this.insertHandler?.(text, caretDelta);
  }

  jumpToOffset(offset: number, length: number = 0): void {
    this.jumpHandler?.(offset, length);
  }

  undo(): boolean {
    return this.undoHandler ? this.undoHandler() : false;
  }

  redo(): boolean {
    return this.redoHandler ? this.redoHandler() : false;
  }
}

@Component
export struct CodeEditorView {
  scroller: Scroller = new Scroller();
  bridge?: EditorControllerBridge;
  @Prop @Watch('syncExternalContent') content: string = '';
  @Prop @Watch('syncExternalContent') documentId: string = 'untitled';
  @Prop @Watch('refreshStyles') language: string = 'text';
  @Prop @Watch('refreshStyles') fontSize: number = 14;
  @Prop @Watch('refreshStyles') lineHeight: number = 22;
  @Prop showLineNumbers: boolean = true;
  @Prop @Watch('refreshLayoutMetrics') wordWrap: boolean = false;
  @Prop autoIndent: boolean = true;
  @Prop autoPair: boolean = true;
  @Prop bottomInset: number = 0;
  @Prop @Watch('refreshSearchHighlights') searchMatches: SearchMatchSpan[] = [];
  @Prop @Watch('refreshSearchHighlights') activeSearchIndex: number = -1;
  @Prop @Watch('refreshStyles') textColor: string = '#E6E6E6';
  @Prop bgColor: string = '#0D0D0D';
  @Prop lineNumberColor: string = '#858585';
  @Prop caretColor: string = '#0A59F7';
  @Prop @Watch('refreshStyles') keywordColor: string = '#569CD6';
  @Prop @Watch('refreshStyles') stringColor: string = '#CE9178';
  @Prop @Watch('refreshStyles') commentColor: string = '#6A9955';
  @Prop @Watch('refreshStyles') numberColor: string = '#B5CEA8';
  @Prop @Watch('refreshStyles') functionColor: string = '#DCDCAA';
  @Prop @Watch('refreshStyles') operatorColor: string = '#D4D4D4';
  @Prop @Watch('refreshStyles') typeColor: string = '#4EC9B0';
  @State lineNumbers: string = '1';
  @State lineNumberWidth: number = 48;
  @State textWidth: number = 0;
  @State viewportWidth: number = 0;
  @State viewportHeight: number = 0;
  @State documentHeight: number = 0;
  private controller: RichEditorController = new RichEditorController();
  private document: TextDocument = new TextDocument('untitled', 'text');
  private session?: DocumentSession;
  private appliedVersion: number = 0;
  private appliedGeneration: number = 0;
  private renderedText: string = '';
  private lineWidths: Map<string, number> = new Map();
  private ready: boolean = false;
  private replacing: boolean = false;
  private highlightTimer: number = -1;
  private pendingJump?: SearchMatchSpan;
  onChange?: (value: string) => void;
  onCursorChange?: (line: number, column: number) => void;

  aboutToAppear(): void {
    this.bridge?.attach(
      (text: string, caretDelta: number) => this.insertAtCaret(text, caretDelta),
      (offset: number, length: number) => this.jumpToOffset(offset, length),
      () => this.performUndo(),
      () => this.performRedo()
    );
  }

  aboutToDisappear(): void {
    if (this.highlightTimer >= 0) { clearTimeout(this.highlightTimer); }
    this.bridge?.detach();
  }

  private typingStyle(): RichEditorTextStyle {
    return { fontColor: this.textColor, fontSize: this.fontSize, fontFamily: 'monospace',
      lineHeight: this.lineHeight, fontFeature: '"liga" 0' };
  }

  private emitCursor(offset: number): void {
    if (!this.onCursorChange) { return; }
    const pos = offsetToLineColumn(this.document.getText(), offset);
    this.onCursorChange(pos.line, pos.column);
  }

  private replaceEditorBuffer(nextText: string, caretOffset: number): void {
    this.replacing = true;
    try {
      this.renderedText = nextText;
      this.controller.deleteSpans();
      if (nextText) { this.controller.addTextSpan(nextText, { style: this.typingStyle() }); }
      this.controller.setTypingStyle(this.typingStyle());
      const clampedCaret = Math.max(0, Math.min(nextText.length, caretOffset));
      this.controller.setCaretOffset(clampedCaret);
      this.emitCursor(clampedCaret);
    } finally {
      this.replacing = false;
    }
  }

  private syncExternalContent(): void {
    if (!this.ready) { return; }
    if (this.renderedText === this.content && this.document.uri === this.documentId) { return; }
    const sameDocument = this.document.uri === this.documentId;
    const caret = sameDocument ? this.controller.getCaretOffset() : 0;
    this.session = DocumentStore.getInstance().open(this.documentId, this.language, this.content);
    this.document = this.session.document;
    if (sameDocument) {
      this.session.history.record(this.content, Math.min(caret, this.content.length));
    }
    this.replaceEditorBuffer(this.content, Math.min(caret, this.content.length));
    this.appliedVersion = 0;
    this.updateMetrics();
    this.applyHighlight(true);
    if (this.pendingJump) {
      const target = this.pendingJump;
      this.pendingJump = undefined;
      this.jumpToOffset(target.start, target.end - target.start);
    }
  }

  private refreshLayoutMetrics(): void {
    if (!this.ready) { return; }
    this.updateMetrics();
  }

  private refreshSearchHighlights(): void {
    if (!this.ready) { return; }
    this.applyHighlight(true);
  }

  private refreshStyles(): void {
    if (!this.ready) { return; }
    this.lineWidths.clear();
    this.session = DocumentStore.getInstance().open(this.documentId, this.language, this.content);
    this.document = this.session.document;
    this.controller.setTypingStyle(this.typingStyle());
    this.updateMetrics();
    this.applyHighlight(true);
  }

  private updateMetrics(): void {
    const numbers: string[] = [];
    const activeWidths: Map<string, number> = new Map();
    let width = 0;
    for (let line = 0; line < this.document.getLineCount(); line++) {
      numbers.push(`${line + 1}`);
      const text = this.document.getLine(line);
      let measured = this.lineWidths.get(text);
      if (measured === undefined) {
        measured = this.getUIContext().px2vp(measure.measureText({ textContent: text.replace(/\t/g, '        '),
          fontSize: this.fontSize, fontFamily: 'monospace' }));
      }
      activeWidths.set(text, measured);
      width = Math.max(width, measured);
    }
    this.lineWidths = activeWidths;
    this.lineNumbers = numbers.join('\n');
    const digits = Math.max(2, String(Math.max(1, this.document.getLineCount())).length);
    this.lineNumberWidth = Math.ceil(Math.max(48, digits * this.fontSize * 0.68 + 16));
    this.textWidth = width + 48;
    this.documentHeight = this.document.getLineCount() * this.lineHeight + 32;
  }

  private insertAtCaret(text: string, caretDelta: number = 0): void {
    if (!this.ready || !text) { return; }
    const currentText = this.document.getText();
    let caret = currentText.length;
    try {
      caret = Math.max(0, Math.min(currentText.length, this.controller.getCaretOffset()));
    } catch (_) {}
    this.replacing = true;
    try {
      this.controller.addTextSpan(text, { offset: caret, style: this.typingStyle() });
      this.document.applyEdit({ start: caret, end: caret, text });
      this.renderedText = this.document.getText();
      const targetCaret = Math.max(0, Math.min(this.renderedText.length, caret + text.length + caretDelta));
      this.controller.setCaretOffset(targetCaret);
      this.session?.history.record(this.renderedText, targetCaret);
      this.updateMetrics();
      this.emitCursor(targetCaret);
      this.onChange?.(this.renderedText);
      this.scheduleHighlight();
    } finally {
      this.replacing = false;
    }
  }

  private jumpToOffset(offset: number, length: number = 0): void {
    if (!this.ready) {
      this.pendingJump = { start: offset, end: offset + Math.max(0, length) };
      return;
    }
    const textLength = this.document.getText().length;
    const clampedStart = Math.max(0, Math.min(textLength, offset));
    const clampedEnd = Math.max(clampedStart, Math.min(textLength, clampedStart + Math.max(0, length)));
    const pos = offsetToLineColumn(this.document.getText(), clampedStart);
    const targetY = Math.max(0, (pos.line - 3) * this.lineHeight);
    try {
      this.scroller.scrollTo({ xOffset: 0, yOffset: targetY, animation: { duration: 180, curve: Curve.EaseOut } });
    } catch (_) {}
    try {
      if (clampedEnd > clampedStart) {
        this.controller.setSelection(clampedStart, clampedEnd);
      } else {
        this.controller.setCaretOffset(clampedStart);
      }
    } catch (_) {}
    this.emitCursor(clampedStart);
  }

  private performUndo(): boolean {
    if (!this.ready || !this.session) { return false; }
    const state = this.session.history.undo();
    if (!state) { return false; }
    this.applyHistoryState(state.text, state.caret);
    return true;
  }

  private performRedo(): boolean {
    if (!this.ready || !this.session) { return false; }
    const state = this.session.history.redo();
    if (!state) { return false; }
    this.applyHistoryState(state.text, state.caret);
    return true;
  }

  private applyHistoryState(nextText: string, caret: number): void {
    const current = this.document.getText();
    if (current !== nextText) {
      this.document.applyEdit({ start: 0, end: current.length, text: nextText });
    }
    this.replaceEditorBuffer(nextText, caret);
    this.appliedVersion = 0;
    this.updateMetrics();
    this.onChange?.(nextText);
    this.applyHighlight(true);
  }

  private scheduleHighlight(): void {
    if (this.highlightTimer >= 0) { clearTimeout(this.highlightTimer); }
    this.highlightTimer = setTimeout((): void => { this.applyHighlight(); }, 80);
  }

  private changed(before: TextRange, after: TextRange): void {
    if (this.replacing) { return; }
    const start = before.start ?? 0;
    const end = before.end ?? this.document.getText().length;
    const inserted = this.controller.getSpans({ start: after.start ?? start, end: after.end ?? start })
      .map((span: RichEditorImageSpanResult | RichEditorTextSpanResult): string => {
        const text = span as RichEditorTextSpanResult;
        return text.value.substring(text.offsetInSpan[0], text.offsetInSpan[1]);
      }).join('');
    this.document.applyEdit({ start, end, text: inserted });

    let caretAfter = start + inserted.length;
    let coalesceKey = inserted.length === 1 && inserted !== '\n' ? 'typing' : '';

    // Apply auto-indent only for single interactive newline edits (never multi-char pastes / test inputs).
    if (before.start === before.end && inserted === '\n' && this.autoIndent) {
      const indent = computeAutoIndent(this.document.getText(), start);
      if (indent.length > 0) {
        this.replacing = true;
        try {
          const insertPos = start + 1;
          this.controller.addTextSpan(indent, { offset: insertPos, style: this.typingStyle() });
          this.document.applyEdit({ start: insertPos, end: insertPos, text: indent });
          caretAfter = insertPos + indent.length;
          this.controller.setCaretOffset(caretAfter);
          coalesceKey = '';
        } finally {
          this.replacing = false;
        }
      }
    } else if (before.start === before.end && inserted.length === 1 && this.autoPair) {
      const pair = computeAutoPair(this.document.getText(), start, inserted);
      if (pair) {
        this.replacing = true;
        try {
          const closePos = start + 1;
          this.controller.addTextSpan(pair.closing, { offset: closePos, style: this.typingStyle() });
          this.document.applyEdit({ start: closePos, end: closePos, text: pair.closing });
          caretAfter = closePos;
          this.controller.setCaretOffset(caretAfter);
          coalesceKey = '';
        } finally {
          this.replacing = false;
        }
      }
    }

    this.renderedText = this.document.getText();
    this.session?.history.record(this.renderedText, caretAfter, coalesceKey);
    this.updateMetrics();
    this.emitCursor(caretAfter);
    this.onChange?.(this.renderedText);
    this.scheduleHighlight();
  }

  private applyHighlight(force: boolean = false): void {
    if (!this.ready || !this.session) { return; }
    const snapshot = this.session.ensureHighlight();
    if (!force && snapshot.generation === this.appliedGeneration) { return; }
    const firstLine = force || this.appliedVersion !== snapshot.fromVersion ? 0 : snapshot.update.firstLine;
    const endLine = force || this.appliedVersion !== snapshot.fromVersion ? this.document.getLineCount() : snapshot.update.endLine;
    this.appliedVersion = snapshot.version;
    this.appliedGeneration = snapshot.generation;
    const start = this.document.getLineOffset(firstLine);
    const end = this.document.getLineOffset(endLine);
    if (start < end) {
      // Styling ranges leaves document text, selection and native undo history untouched.
      this.controller.updateSpanStyle({ start, end, textStyle: this.typingStyle() });
      for (let line = firstLine; line < endLine; line++) {
        const offset = this.document.getLineOffset(line);
        this.session.highlight.getLine(line).tokens.forEach((token) => {
          if (token.type !== 'text' && token.end > token.start) {
            this.controller.updateSpanStyle({ start: offset + token.start, end: offset + token.end,
              textStyle: { fontColor: this.tokenColor(token.type) } });
          }
        });
      }
    }
    this.paintSearchMatches();
    this.controller.setTypingStyle(this.typingStyle());
  }

  private paintSearchMatches(): void {
    if (!this.searchMatches || this.searchMatches.length === 0) { return; }
    const textLength = this.document.getText().length;
    const canBg = NativeUIService.hasTextBackgroundStyle();
    const limit = Math.min(this.searchMatches.length, 200);
    for (let i = 0; i < limit; i++) {
      const span = this.searchMatches[i];
      if (span.start < 0 || span.end <= span.start || span.end > textLength) { continue; }
      const isActive = i === this.activeSearchIndex;
      if (canBg) {
        this.controller.updateSpanStyle({
          start: span.start,
          end: span.end,
          textStyle: {
            textBackgroundStyle: {
              color: isActive ? '#80FF9F0A' : '#38FFD60A',
              radius: 4
            }
          }
        });
      } else {
        this.controller.updateSpanStyle({
          start: span.start,
          end: span.end,
          textStyle: { fontColor: isActive ? '#FF9F0A' : this.caretColor }
        });
      }
    }
  }

  private tokenColor(type: string): string {
    switch (type) {
      case 'keyword': return this.keywordColor;
      case 'string': return this.stringColor;
      case 'comment': return this.commentColor;
      case 'number': return this.numberColor;
      case 'function': return this.functionColor;
      case 'operator': return this.operatorColor;
      case 'type': return this.typeColor;
      default: return this.textColor;
    }
  }

  build() {
    Scroll(this.scroller) {
      Row() {
        if (this.showLineNumbers) {
          Text(this.lineNumbers).width(this.lineNumberWidth).fontFamily('monospace').fontSize(this.fontSize)
            .lineHeight(this.lineHeight).fontColor(this.lineNumberColor).textAlign(TextAlign.End)
            .padding({ top: 12, right: 10 }).hitTestBehavior(HitTestMode.None)
        }
        Scroll() {
          RichEditor({ controller: this.controller })
            .id('native-code-editor')
            .width(this.wordWrap ? Math.max(120, this.viewportWidth) : Math.max(this.viewportWidth, this.textWidth))
            .constraintSize({ minHeight: Math.max(this.viewportHeight - this.bottomInset, this.documentHeight) })
            .height(this.wordWrap ? undefined : Math.max(this.viewportHeight - this.bottomInset, this.documentHeight))
            .backgroundColor(this.bgColor).caretColor(this.caretColor)
            .placeholder('在这里编写代码…', { font: { size: this.fontSize, family: 'monospace' }, fontColor: this.lineNumberColor })
            .padding({ left: 8, right: 24, top: 12, bottom: 12 })
            .onReady(() => { this.ready = true; this.syncExternalContent(); this.refreshStyles(); })
            .onSelectionChange((selection: RichEditorRange) => {
              if (!this.replacing && selection.start !== undefined) {
                this.emitCursor(selection.start);
              }
            })
            .onWillChange((change: RichEditorChangeValue): boolean => {
              return change.replacedImageSpans.length === 0 && change.replacedSymbolSpans.length === 0;
            })
            .onDidChange((before: TextRange, after: TextRange) => { this.changed(before, after); })
        }.scrollable(this.wordWrap ? ScrollDirection.None : ScrollDirection.Horizontal).scrollBar(BarState.Auto).layoutWeight(1)
          .onAreaChange((_old: Area, area: Area) => { this.viewportWidth = Number(area.width); })
      }.width('100%').alignItems(VerticalAlign.Top).padding({ bottom: this.bottomInset })
    }.width('100%').height('100%').scrollBar(BarState.Auto).backgroundColor(this.bgColor)
      .onAreaChange((_old: Area, area: Area) => { this.viewportHeight = Number(area.height); })
  }
}
