/**
 * 更新日志页 - 液态玻璃设计
 * 展示离线版本更新内容
 */
import { NativePage } from '../components/NativePage';
import { router } from '@kit.ArkUI';
import { ThemeService, Theme } from '../services/ThemeService';

interface ReleaseNote {
  version: string;
  date: string;
  items: string[];
  highlight?: string;
}

@Entry
@Component
struct Changelog {
  pageTransition() {
    PageTransitionEnter({ duration: 240, curve: Curve.EaseOut })
      .slide(SlideEffect.Right)
    PageTransitionExit({ duration: 240, curve: Curve.EaseIn })
      .slide(SlideEffect.Right)
  }
  @State currentTheme: Theme = ThemeService.getInstance().getCurrentTheme();
  @StorageProp('topRectHeight') topRectHeight: number = 0;
  @StorageProp('bottomRectHeight') bottomRectHeight: number = 0;

  private removeThemeListener?: () => void;
  private themeService: ThemeService = ThemeService.getInstance();
  private releases: ReleaseNote[] = [
    {
      version: '4.1.0',
      date: '2026-10-10',
      highlight: '原生鸿蒙工作区',
      items: [
        '采用原生鸿蒙导航、菜单和沉浸光感悬浮导航栏',
        '页面背景延伸至底部手势区，适配深浅色和跟随系统',
        '统一使用实时语法高亮编辑器，收起键盘即可阅读',
        '手机与平板采用自适应工作区布局',
        '建立扩展命令与语言服务接口，内置文本处理扩展'
      ]
    },
    {
      version: '4.0.0',
      date: '2025-12-29',
      highlight: '重大版本更新',
      items: [
        '全新响应式布局架构，完美适配移动端与桌面端',
        '新增代码执行服务，支持实时运行代码',
        '优化编辑器性能与交互体验',
        '新增多主题支持，实时切换',
        '文件管理功能全面升级'
      ]
    }
  ];

  aboutToAppear() {
    this.removeThemeListener?.();
    this.removeThemeListener = this.themeService.onThemeChange((theme: Theme) => {
      this.currentTheme = theme;
    });
  }

  aboutToDisappear() {
    this.removeThemeListener?.();
    this.removeThemeListener = undefined;
  }

  private goBack() {
    try {
      router.back();
    } catch (e) {
      console.error('router.back error:', JSON.stringify(e));
    }
  }

  build() {
    Stack() {
      NativePage({ title: $r('app.string.changelog_title'), theme: this.currentTheme, content: () => { this.notesContent(); } })
    }.width('100%').height('100%')
  }

  @Builder
  notesContent() {
    List({ space: 16 }) {
      ForEach(this.releases, (release: ReleaseNote) => {
        ListItem() {
          Column({ space: 12 }) {
            Text(`v${release.version}`).fontSize(20).fontWeight(FontWeight.Medium).fontColor(this.currentTheme.colors.text)
            Text(release.date).fontSize(12).fontColor(this.currentTheme.colors.textSecondary)
            if (release.highlight) {
              Text(release.highlight).fontSize(14).fontColor(this.currentTheme.colors.primary)
            }
            ForEach(release.items, (item: string) => {
              Text(item).fontSize(14).lineHeight(22).fontColor(this.currentTheme.colors.text)
            }, (item: string) => item)
          }.width('100%').padding(20).borderRadius(16).alignItems(HorizontalAlign.Start)
            .backgroundColor(this.currentTheme.colors.surface)
        }
      }, (release: ReleaseNote) => release.version)
    }.width('100%').height('100%').padding(16).scrollBar(BarState.Auto)
  }
}
