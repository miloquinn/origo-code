import measure from '@ohos.measure';
import { TextDocument } from '../core/document/TextDocument';
import { DocumentStore, DocumentSession } from '../core/document/DocumentStore';

@Component
export struct CodeEditorView {
  scroller: Scroller = new Scroller();
  @Prop @Watch('syncExternalContent') content: string = '';
  @Prop @Watch('syncExternalContent') documentId: string = 'untitled';
  @Prop @Watch('refreshStyles') language: string = 'text';
  @Prop @Watch('refreshStyles') fontSize: number = 14;
  @Prop @Watch('refreshStyles') lineHeight: number = 22;
  @Prop showLineNumbers: boolean = true;
  @Prop bottomInset: number = 0;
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
  onChange?: (value: string) => void;

  aboutToDisappear(): void { if (this.highlightTimer >= 0) { clearTimeout(this.highlightTimer); } }

  private typingStyle(): RichEditorTextStyle {
    return { fontColor: this.textColor, fontSize: this.fontSize, fontFamily: 'monospace',
      lineHeight: this.lineHeight, fontFeature: '"liga" 0' };
  }

  private syncExternalContent(): void {
    if (!this.ready) { return; }
    if (this.renderedText === this.content && this.document.uri === this.documentId) { return; }
    const caret = this.document.uri === this.documentId ? this.controller.getCaretOffset() : 0;
    this.replacing = true;
    this.session = DocumentStore.getInstance().open(this.documentId, this.language, this.content);
    this.document = this.session.document;
    this.renderedText = this.content;
    this.controller.deleteSpans();
    if (this.content) { this.controller.addTextSpan(this.content, { style: this.typingStyle() }); }
    this.controller.setTypingStyle(this.typingStyle());
    this.controller.setCaretOffset(Math.min(caret, this.content.length));
    this.replacing = false;
    this.appliedVersion = 0;
    this.updateMetrics();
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
    this.textWidth = width + 48;
    this.documentHeight = this.document.getLineCount() * this.lineHeight + 32;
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
    this.renderedText = this.document.getText();
    this.updateMetrics();
    this.onChange?.(this.document.getText());
    if (this.highlightTimer >= 0) { clearTimeout(this.highlightTimer); }
    this.highlightTimer = setTimeout((): void => { this.applyHighlight(); }, 80);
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
    if (start >= end) { return; }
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
    this.controller.setTypingStyle(this.typingStyle());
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
          Text(this.lineNumbers).width(48).fontFamily('monospace').fontSize(this.fontSize)
            .lineHeight(this.lineHeight).fontColor(this.lineNumberColor).textAlign(TextAlign.End)
            .padding({ top: 12, right: 10 }).hitTestBehavior(HitTestMode.None)
        }
        Scroll() {
          RichEditor({ controller: this.controller })
            .id('native-code-editor').width(Math.max(this.viewportWidth, this.textWidth))
            .height(Math.max(this.viewportHeight - this.bottomInset, this.documentHeight))
            .backgroundColor(this.bgColor).caretColor(this.caretColor)
            .placeholder('在这里编写代码…', { font: { size: this.fontSize, family: 'monospace' }, fontColor: this.lineNumberColor })
            .padding({ left: 8, right: 24, top: 12, bottom: 12 })
            .onReady(() => { this.ready = true; this.syncExternalContent(); this.refreshStyles(); })
            .onWillChange((change: RichEditorChangeValue): boolean => {
              return change.replacedImageSpans.length === 0 && change.replacedSymbolSpans.length === 0;
            })
            .onDidChange((before: TextRange, after: TextRange) => { this.changed(before, after); })
        }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Auto).layoutWeight(1)
          .onAreaChange((_old: Area, area: Area) => { this.viewportWidth = Number(area.width); })
      }.width('100%').alignItems(VerticalAlign.Top).padding({ bottom: this.bottomInset })
    }.width('100%').height('100%').scrollBar(BarState.Auto).backgroundColor(this.bgColor)
      .onAreaChange((_old: Area, area: Area) => { this.viewportHeight = Number(area.height); })
  }
}
