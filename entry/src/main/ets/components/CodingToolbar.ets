import { Theme } from '../services/ThemeService';

interface CodingKey {
  label: string;
  insert: string;
  caretDelta: number;
}

const CODING_KEYS: CodingKey[] = [
  { label: 'Tab', insert: '  ', caretDelta: 0 },
  { label: '{ }', insert: '{}', caretDelta: -1 },
  { label: '( )', insert: '()', caretDelta: -1 },
  { label: '[ ]', insert: '[]', caretDelta: -1 },
  { label: ';', insert: ';', caretDelta: 0 },
  { label: '=', insert: '=', caretDelta: 0 },
  { label: '"', insert: '""', caretDelta: -1 },
  { label: "'", insert: "''", caretDelta: -1 },
  { label: '/', insert: '/', caretDelta: 0 },
  { label: '< >', insert: '<>', caretDelta: -1 },
  { label: ':', insert: ':', caretDelta: 0 }
];

@Component
export struct CodingToolbar {
  @Prop theme: Theme;
  onUndo: () => void = () => {};
  onRedo: () => void = () => {};
  onInsertSnippet: (text: string, caretDelta: number) => void = () => {};

  build() {
    Scroll() {
      Row({ space: 6 }) {
        Button('撤销')
          .height(28)
          .fontSize(12)
          .fontColor(this.theme.colors.text)
          .backgroundColor(this.theme.colors.surface)
          .border({ width: 1, color: this.theme.colors.border })
          .borderRadius(8)
          .padding({ left: 10, right: 10 })
          .onClick(() => this.onUndo())
        Button('重做')
          .height(28)
          .fontSize(12)
          .fontColor(this.theme.colors.text)
          .backgroundColor(this.theme.colors.surface)
          .border({ width: 1, color: this.theme.colors.border })
          .borderRadius(8)
          .padding({ left: 10, right: 10 })
          .onClick(() => this.onRedo())
        ForEach(CODING_KEYS, (item: CodingKey) => {
          Button(item.label)
            .height(28)
            .fontSize(12)
            .fontFamily('monospace')
            .fontColor(this.theme.colors.text)
            .backgroundColor(this.theme.colors.surface)
            .border({ width: 1, color: this.theme.colors.border })
            .borderRadius(8)
            .padding({ left: 10, right: 10 })
            .onClick(() => this.onInsertSnippet(item.insert, item.caretDelta))
        }, (item: CodingKey) => item.label)
      }
      .padding({ left: 12, right: 12, top: 4, bottom: 4 })
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
    .height(36)
    .backgroundColor(this.theme.editor.background)
  }
}
