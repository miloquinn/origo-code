/**
 * 最近项目页
 * 展示最近打开的文件列表（离线）
 */
import { NativePage } from '../components/NativePage';
import { router } from '@kit.ArkUI';
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { ThemeService, Theme } from '../services/ThemeService';

interface RecentFile {
  name: string;
  path: string;
  lastOpened: number;
}

@Entry
@Component
struct RecentProjects {
  pageTransition() {
    PageTransitionEnter({ duration: 240, curve: Curve.EaseOut })
      .slide(SlideEffect.Right)
    PageTransitionExit({ duration: 240, curve: Curve.EaseIn })
      .slide(SlideEffect.Right)
  }
  @State currentTheme: Theme = ThemeService.getInstance().getCurrentTheme();
  @State recentFiles: RecentFile[] = [];
  @StorageProp('topRectHeight') topRectHeight: number = 0;
  @StorageProp('bottomRectHeight') bottomRectHeight: number = 0;

  private context: common.UIAbilityContext | null = null;
  private themeService: ThemeService = ThemeService.getInstance();
  private removeThemeListener?: () => void;

  aboutToAppear() {
    this.context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.removeThemeListener?.();
    this.removeThemeListener = this.themeService.onThemeChange((theme: Theme) => {
      this.currentTheme = theme;
    });
    this.loadRecentFiles();
  }

  aboutToDisappear() {
    this.removeThemeListener?.();
    this.removeThemeListener = undefined;
  }

  private loadRecentFiles() {
    try {
      if (!this.context) return;
      const store = preferences.getPreferencesSync(this.context, { name: 'recent' });
      const raw = store.getSync('recentFiles', '') as string;
      this.recentFiles = raw ? (JSON.parse(raw) as RecentFile[]) : [];
    } catch (e) {
      console.error('加载最近项目失败:', JSON.stringify(e));
      this.recentFiles = [];
    }
  }

  private clearRecentFiles() {
    try {
      if (!this.context) return;
      const store = preferences.getPreferencesSync(this.context, { name: 'recent' });
      store.putSync('recentFiles', '[]');
      store.flush();
      this.recentFiles = [];
    } catch (e) {
      console.error('清空最近项目失败:', JSON.stringify(e));
    }
  }

  private openRecentFile(file: RecentFile) {
    try {
      if (!this.context) return;
      const store = preferences.getPreferencesSync(this.context, { name: 'recent' });
      store.putSync('pendingOpenFilePath', file.path);
      store.flush();
      router.pushUrl({ url: 'pages/CodeEditor' });
    } catch (e) {
      console.error('打开最近文件失败:', JSON.stringify(e));
    }
  }

  private goBack() {
    try {
      router.back();
    } catch (e) {
      console.error('router.back error:', JSON.stringify(e));
    }
  }

  private formatTime(timestamp: number): string {
    try {
      const date = new Date(timestamp);
      return `${date.toLocaleDateString()} ${date.toLocaleTimeString()}`;
    } catch (e) {
      return '';
    }
  }

  build() {
    Stack() {
      NativePage({ title: $r('app.string.recent_projects_title'), theme: this.currentTheme,
        content: () => { this.recentContent(); } })
    }.width('100%').height('100%')
  }

  @Builder
  recentContent() {
    Column({ space: 12 }) {
      Row() {
        Text(`${this.recentFiles.length} 个文件`).fontSize(13).fontColor(this.currentTheme.colors.textSecondary)
        Blank()
        Button($r('app.string.recent_projects_clear')).enabled(this.recentFiles.length > 0)
          .onClick(() => this.clearRecentFiles())
      }.width('100%')
      if (this.recentFiles.length === 0) {
        Text($r('app.string.recent_projects_empty')).fontSize(15).fontColor(this.currentTheme.colors.textSecondary)
          .layoutWeight(1).width('100%').textAlign(TextAlign.Center)
      } else {
        List({ space: 8 }) {
          ForEach(this.recentFiles, (file: RecentFile) => {
            ListItem() {
              Column({ space: 6 }) {
                Text(file.name).fontSize(16).fontColor(this.currentTheme.colors.text)
                Text(file.path).fontSize(12).fontColor(this.currentTheme.colors.textSecondary)
                Text(this.formatTime(file.lastOpened)).fontSize(11).fontColor(this.currentTheme.colors.textSecondary)
              }.width('100%').padding(16).alignItems(HorizontalAlign.Start)
                .backgroundColor(this.currentTheme.colors.surface).borderRadius(16)
            }.onClick(() => this.openRecentFile(file))
          }, (file: RecentFile) => file.path)
        }.layoutWeight(1).width('100%').scrollBar(BarState.Auto)
      }
    }.width('100%').height('100%').padding(16)
  }
}
