import { Theme, withAlpha } from '../services/ThemeService';
import { NativePanelMaterial } from '../services/NativeUIService';

@Component
export struct WideWorkspaceRail {
  @Prop theme: Theme;
  @Prop showFiles: boolean = true;
  @Prop showConsole: boolean = false;
  onToggleFiles: () => void = () => {};
  onToggleConsole: () => void = () => {};
  onOpenSettings: () => void = () => {};

  private isExpanded(id: string): boolean {
    return id === 'wide-toggle-files' ? this.showFiles : id === 'wide-toggle-console' && this.showConsole;
  }

  @Builder
  railButton(icon: Resource, label: string, id: string, action: () => void) {
    Button({ type: ButtonType.Normal }) {
      Column({ space: 4 }) {
        Image(icon).width(22).height(22)
          .fillColor(this.isExpanded(id) ? this.theme.colors.primary : this.theme.colors.textSecondary)
        Text(label).fontSize(11)
          .fontColor(this.isExpanded(id) ? this.theme.colors.primary : this.theme.colors.textSecondary)
      }
    }
    .id(id).width(52).height(60).borderRadius(16)
    .backgroundColor(this.isExpanded(id) ? withAlpha(this.theme.colors.primary, '1F') : Color.Transparent)
    .stateEffect(true).hoverEffect(HoverEffect.Auto)
    .accessibilityText(`${label}${this.isExpanded(id) ? '，已展开' : ''}`)
    .onClick(action)
  }

  build() {
    Column({ space: 8 }) {
      this.railButton($r('app.media.nav_files'), '文件', 'wide-toggle-files',
        () => this.onToggleFiles())
      this.railButton($r('app.media.nav_console'), '控制台', 'wide-toggle-console',
        () => this.onToggleConsole())
      Blank()
      this.railButton($r('app.media.nav_settings'), '设置', 'wide-open-settings',
        () => this.onOpenSettings())
    }
    .id('wide-workspace-rail')
    .width(68).height('100%').padding({ top: 8, bottom: 8 })
    .borderRadius(24)
    .attributeModifier(new NativePanelMaterial(this.theme.colors.surface, true, true))
  }
}
