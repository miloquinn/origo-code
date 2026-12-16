/**
 * 最近项目页
 * 展示最近打开的文件列表（离线）
 */
import { NativeScrollPage } from '../components/NativePage';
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

  /** 应用沙箱内的文件只显示相对工作区的位置，不暴露系统内部路径 */
  private displayPath(path: string): string {
    const marker = '/files/codes/';
    const index = path.indexOf(marker);
    return index >= 0 ? `应用内工作区/${path.substring(index + marker.length)}` : path;
  }

  private formatTime(timestamp: number): string {
    try {
      const date = new Date(timestamp);
      const pad = (value: number): string => value.toString().padStart(2, '0');
      return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())} ${pad(date.getHours())}:${pad(date.getMinutes())}`;
    } catch (e) {
      return '';
    }
  }

  build() {
    Stack() {
      NativeScrollPage({ title: $r('app.string.recent_projects_title'), theme: this.currentTheme,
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
          .width('100%').padding({ top: 48, bottom: 48 }).textAlign(TextAlign.Center)
      } else {
        Column({ space: 8 }) {
          ForEach(this.recentFiles, (file: RecentFile) => {
            Column({ space: 6 }) {
              Text(file.name).fontSize(16).fontColor(this.currentTheme.colors.text)
              Text(this.displayPath(file.path)).fontSize(12).fontColor(this.currentTheme.colors.textSecondary)
              Text(this.formatTime(file.lastOpened)).fontSize(11).fontColor(this.currentTheme.colors.textSecondary)
            }.width('100%').padding(16).alignItems(HorizontalAlign.Start)
              .backgroundColor(this.currentTheme.colors.surface).borderRadius(16)
              .onClick(() => this.openRecentFile(file))
          }, (file: RecentFile) => file.path)
        }.width('100%')
      }
    }.width('100%')
  }
}
