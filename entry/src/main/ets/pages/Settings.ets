import { NativePage } from '../components/NativePage';
import { SettingsContent } from '../components/SettingsContent';
import { Theme, ThemeService } from '../services/ThemeService';

@Entry
@Component
struct Settings {
  @State currentTheme: Theme = ThemeService.getInstance().getCurrentTheme();
  @State active: boolean = true;
  private removeThemeListener?: () => void;
  private settingsScroller: Scroller = new Scroller();

  pageTransition() {
    PageTransitionEnter({ duration: 240, curve: Curve.EaseOut })
      .slide(SlideEffect.Right)
    PageTransitionExit({ duration: 240, curve: Curve.EaseIn })
      .slide(SlideEffect.Right)
  }

  aboutToAppear(): void {
    this.currentTheme = ThemeService.getInstance().getCurrentTheme();
    this.removeThemeListener?.();
    this.removeThemeListener = ThemeService.getInstance().onThemeChange((theme: Theme) => {
      this.currentTheme = theme;
    });
  }

  aboutToDisappear(): void {
    this.removeThemeListener?.();
    this.removeThemeListener = undefined;
  }

  @Builder
  settingsContent() {
    SettingsContent({ active: this.active, scroller: this.settingsScroller })
  }

  onPageShow(): void { this.active = true; }
  onPageHide(): void { this.active = false; }

  build() {
    Stack() {
      NativePage({ title: $r('app.string.settings_title'), theme: this.currentTheme,
        scrollControllers: () => [this.settingsScroller],
        content: () => { this.settingsContent(); } })
    }.width('100%').height('100%')
  }
}
