import { router } from '@kit.ArkUI';
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { NativePage, nativeTitleTopInset, nativeBottomInset } from '../components/NativePage';
import { NativeFullViewport } from '../services/NativeUIService';
import { Theme, ThemeService } from '../services/ThemeService';

@Entry
@Component
struct Index {
  @State starting: boolean = false;
  @State currentTheme: Theme = ThemeService.getInstance().getCurrentTheme();
  @StorageProp('topRectHeight') topRectHeight: number = 0;
  @StorageProp('bottomRectHeight') bottomRectHeight: number = 0;
  private removeThemeListener?: () => void;

  aboutToAppear(): void {
    this.removeThemeListener?.();
    this.removeThemeListener = ThemeService.getInstance().onThemeChange((theme: Theme) => {
      this.currentTheme = theme;
    });
  }

  aboutToDisappear(): void {
    this.removeThemeListener?.();
    this.removeThemeListener = undefined;
  }

  private async startEditing(): Promise<void> {
    if (this.starting) { return; }
    this.starting = true;
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const store = await preferences.getPreferences(context, 'user_settings');
      await store.put('welcome_shown', true);
      await store.flush();
      await router.replaceUrl({ url: 'pages/CodeEditor' });
    } finally {
      this.starting = false;
    }
  }

  @Builder
  welcomeContent() {
    Column({ space: 24 }) {
      Blank()
      Image($r('app.media.app_logo')).width(88).height(88).borderRadius(22)
      Column({ space: 8 }) {
        Text('元代码').fontSize(36).fontWeight(FontWeight.Bold)
          .fontColor(this.currentTheme.colors.text)
        Text('从一行代码开始').fontSize(18).fontColor(this.currentTheme.colors.textSecondary)
      }
      Column({ space: 16 }) {
        this.feature('编写', '原生编辑、实时高亮与多文件标签')
        this.feature('管理', '打开工作区，随时查找和保存文件')
        this.feature('运行', '配置输入与参数，随时查看结果')
      }.width('100%').constraintSize({ maxWidth: 440 }).padding(20).borderRadius(20)
        .backgroundColor(this.currentTheme.colors.surface)
        .border({ width: 0.5, color: this.currentTheme.colors.border })
      Blank()
      Button(this.starting ? '正在打开…' : '开始编写').height(48).width('100%')
        .backgroundColor(this.currentTheme.colors.primary).fontColor('#FFFFFF')
        .constraintSize({ maxWidth: 440 }).enabled(!this.starting).onClick(() => this.startEditing())
      Text('origo-code · 鸿蒙原生开源代码编辑器').fontSize(12).fontColor(this.currentTheme.colors.textSecondary)
    }.width('100%').attributeModifier(new NativeFullViewport()).padding({
      left: 24,
      right: 24,
      top: 16 + nativeTitleTopInset(this.getUIContext(), this.topRectHeight),
      bottom: 24 + nativeBottomInset(this.getUIContext(), this.bottomRectHeight)
    })
      .backgroundColor(this.currentTheme.colors.background)
  }

  @Builder
  feature(title: string, description: string) {
    Row({ space: 16 }) {
      Text(title).fontSize(15).fontWeight(FontWeight.Medium).width(40)
        .fontColor(this.currentTheme.colors.primary)
      Text(description).fontSize(14).layoutWeight(1)
        .fontColor(this.currentTheme.colors.textSecondary)
    }.width('100%')
  }

  build() {
    Stack() {
      NativePage({ title: '欢迎', showBack: false, theme: this.currentTheme, content: () => { this.welcomeContent(); } })
    }.width('100%').height('100%')
  }
}
