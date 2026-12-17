/**
 * 工作区搜索面板
 * 支持跨文件文本检索并快速打开结果
 */
import { Theme, ThemeService, withAlpha } from '../services/ThemeService';
import { WorkspaceSearchResult } from '../models/WorkspaceSearchModel';

@Component
export struct WorkspaceSearchPanel {
  @Prop theme: Theme = ThemeService.getInstance().getCurrentTheme();
  @Prop query: string = '';
  @Prop results: WorkspaceSearchResult[] = [];
  @Prop isSearching: boolean = false;

  onQueryChange?: (value: string) => void;
  onSearch?: () => void;
  onResultClick?: (result: WorkspaceSearchResult) => void;
  onClose?: () => void;

  build() {
    Column() {
      Column({ space: 10 }) {
      Row() {
        Text('项目搜索')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.colors.text)
        Blank()
        Text(`${this.results.length} 条`)
          .fontSize(11)
          .fontColor(this.theme.colors.textSecondary)
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .backgroundColor(this.theme.editor.background)
          .borderRadius(999)
        Button('关闭')
          .height(28)
          .padding({ left: 8, right: 8 })
          .fontSize(11)
          .fontColor(this.theme.colors.textSecondary)
          .backgroundColor(this.theme.editor.background)
          .borderRadius(8)
          .border({ width: 1, color: withAlpha(this.theme.colors.border, 'A0') })
          .onClick(() => {
            this.onClose?.();
          })
      }
      .width('100%')

      Row({ space: 8 }) {
        TextInput({ placeholder: '输入关键词搜索内容；输入 >关键词 仅搜文件名', text: this.query })
          .layoutWeight(1)
          .height(40)
          .fontSize(13)
          .fontColor(this.theme.colors.text)
          .placeholderColor(this.theme.colors.textSecondary)
          .backgroundColor(this.theme.editor.background)
          .borderRadius(10)
          .border({ width: 1, color: this.theme.colors.border })
          .padding({ left: 10, right: 10 })
          .onChange((value: string) => {
            this.onQueryChange?.(value);
          })
          .onSubmit(() => {
            this.onSearch?.();
          })

        Button(this.isSearching ? '搜索中' : '搜索')
          .height(40)
          .padding({ left: 12, right: 12 })
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(Color.White)
          .backgroundColor(this.theme.colors.primary)
          .borderRadius(10)
          .enabled(!this.isSearching)
          .onClick(() => {
            this.onSearch?.();
          })
      }
      .width('100%')

      if (this.results.length === 0 && !this.isSearching) {
        Text('暂无结果，可输入关键字后搜索')
          .fontSize(12)
          .fontColor(this.theme.colors.textSecondary)
          .opacity(0.8)
          .width('100%')
          .padding({ left: 4, right: 4, top: 8, bottom: 8 })
      } else if (this.isSearching) {
        Row({ space: 8 }) {
          LoadingProgress()
            .width(16)
            .height(16)
            .color(this.theme.colors.primary)
          Text('正在扫描文件...')
            .fontSize(12)
            .fontColor(this.theme.colors.textSecondary)
        }
        .width('100%')
        .padding({ top: 8, bottom: 8 })
      } else {
        Scroll() {
          Column({ space: 6 }) {
            ForEach(this.results, (item: WorkspaceSearchResult, index: number) => {
              this.buildResultItem(item)
            }, (item: WorkspaceSearchResult, index: number) => `${item.filePath}_${item.line}_${item.column}_${index}`)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({ right: 2 })
        }
        .width('100%')
        .constraintSize({ maxHeight: 190 })
        .scrollBar(BarState.Auto)
      }
    }
    .width('100%')
    .padding(12)
    .backgroundColor(this.theme.colors.surface)
    .border({ width: 1, color: withAlpha(this.theme.colors.border, 'CC') })
    .borderRadius(14)
    .shadow({
      radius: 10,
      color: 'rgba(0,0,0,0.08)',
      offsetX: 0,
      offsetY: 3
    })
    .transition(TransitionEffect.OPACITY.animation({ duration: 220, curve: Curve.EaseInOut })
      .combine(TransitionEffect.translate({ y: -8 })))
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 6, bottom: 6 })
  }

  @Builder
  private buildResultItem(item: WorkspaceSearchResult) {
    Column({ space: 4 }) {
      Row({ space: 8 }) {
        Text(item.fileName)
          .fontSize(12.5)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme.colors.text)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Text(`行 ${item.line}, 列 ${item.column}`)
          .fontSize(10.5)
          .fontColor(this.theme.colors.textSecondary)
      }
      .width('100%')

      Text(item.snippet)
        .fontSize(11.5)
        .fontFamily('monospace')
        .fontColor(this.theme.colors.textSecondary)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
    }
    .width('100%')
    .padding({ left: 10, right: 10, top: 8, bottom: 8 })
    .backgroundColor(this.theme.editor.background)
    .borderRadius(10)
    .border({ width: 1, color: withAlpha(this.theme.colors.border, '88') })
    .onClick(() => {
      this.onResultClick?.(item);
    })
  }
}
