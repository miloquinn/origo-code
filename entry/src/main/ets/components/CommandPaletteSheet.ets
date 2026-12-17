import { Theme } from '../services/ThemeService';
import { nativeBottomInset } from './NativePage';

export interface PaletteCommand {
  id: string;
  title: string;
  category: string;
  shortcut?: string;
  action: () => void;
}

@Component
export struct CommandPaletteSheet {
  @Prop theme: Theme;
  @Prop commands: PaletteCommand[] = [];
  onSelect: (command: PaletteCommand) => void = () => {};
  @StorageProp('bottomRectHeight') bottomRectHeight: number = 0;
  @State private query: string = '';

  private filteredCommands(): PaletteCommand[] {
    const q = this.query.trim().toLowerCase();
    if (!q) {
      return this.commands;
    }
    return this.commands.filter((cmd: PaletteCommand) =>
      cmd.title.toLowerCase().includes(q) ||
      cmd.category.toLowerCase().includes(q) ||
      cmd.id.toLowerCase().includes(q)
    );
  }

  build() {
    Column({ space: 12 }) {
      Search({ value: this.query, placeholder: '输入命令名称或分类过滤…' })
        .id('command-palette-search')
        .height(42)
        .fontColor(this.theme.colors.text)
        .placeholderColor(this.theme.colors.textSecondary)
        .backgroundColor(this.theme.colors.surface)
        .onChange((value: string) => { this.query = value; })

      if (this.filteredCommands().length === 0) {
        Text('没有匹配的命令')
          .fontSize(14)
          .fontColor(this.theme.colors.textSecondary)
          .padding({ top: 20, bottom: 20 })
      } else {
        List({ space: 8 }) {
          ForEach(this.filteredCommands(), (cmd: PaletteCommand) => {
            ListItem() {
              Row({ space: 10 }) {
                Column({ space: 2 }) {
                  Text(cmd.title)
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.theme.colors.text)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(cmd.category)
                    .fontSize(12)
                    .fontColor(this.theme.colors.textSecondary)
                }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                if (cmd.shortcut) {
                  Text(cmd.shortcut)
                    .fontSize(12)
                    .fontColor(this.theme.colors.textSecondary)
                }
              }
              .width('100%')
              .padding({ left: 14, right: 14, top: 11, bottom: 11 })
              .backgroundColor(this.theme.colors.surface)
              .borderRadius(10)
              .onClick(() => this.onSelect(cmd))
            }.id('palette-cmd-' + cmd.id)
          }, (cmd: PaletteCommand) => cmd.id + ':' + cmd.title)
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Auto)
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 20, right: 20, top: 6, bottom: 20 + nativeBottomInset(this.getUIContext(), this.bottomRectHeight) })
  }
}
