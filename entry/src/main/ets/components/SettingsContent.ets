/**
 * 设置页面
 * 包含字体大小调整、语言切换、版本信息、反馈入口
 */
import { router } from '@kit.ArkUI';
import { bundleManager, common, Want } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { ThemeService, Theme } from '../services/ThemeService';
import { NativeUIService, NativeFullViewport } from '../services/NativeUIService';
import { NATIVE_MINI_TITLE_HEIGHT, nativeTitleTopInset, nativeBottomInset } from './NativePage';
import { neutralPillBackground } from './NativeUIPrimitives';
import {
  GITHUB_REPO_URL,
  GITHUB_REPO_LABEL,
  GITHUB_ISSUES_URL,
  OFFICIAL_SITE_URL,
  OFFICIAL_SITE_LABEL,
  PRIVACY_POLICY_URL,
  USER_TERMS_URL,
  SUPPORT_EMAIL,
  openExternalUrl
} from '../common/AppLinks';
import { DEVELOPER_APPS, DeveloperAppItem, openDeveloperAppInStore } from '../common/DeveloperApps';
import { RatingPromptManager } from '../services/RatingPromptManager';
import pasteboard from '@ohos.pasteboard';

interface DialogResult {
  index: number;
}

@Component
export struct SettingsContent {
  @Prop @Watch('refreshSettings') active: boolean = true;
  @Prop bottomInset: number = 0;
  scroller: Scroller = new Scroller();
  @StorageProp('topRectHeight') topRectHeight: number = 0;
  @StorageProp('bottomRectHeight') bottomRectHeight: number = 0;
  onEditorPreferencesChange: () => void = () => {};

  @State currentTheme: Theme = ThemeService.getInstance().getCurrentTheme();
  @State fontSize: number = 14;
  @State lineHeight: number = 22;
  @State showLineNumbers: boolean = true;
  @State wordWrap: boolean = false;
  @State themes: Theme[] = [];
  @State selectedThemeId: string = ThemeService.getInstance().getSelectedThemeId();

  private context: common.UIAbilityContext | null = null;
  private themeService: ThemeService = ThemeService.getInstance();
  private removeThemeListener?: () => void;

  @State appVersion: string = '—';
  @State buildNumber: string = '—';
  private readonly repositoryUrl: string = GITHUB_REPO_URL;

  aboutToAppear() {
    this.context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.removeThemeListener?.();
    this.removeThemeListener = this.themeService.onThemeChange((theme: Theme) => {
      this.currentTheme = theme;
      this.selectedThemeId = this.themeService.getSelectedThemeId();
    });
    this.themes = this.themeService.getAllThemes();
    this.selectedThemeId = this.themeService.getSelectedThemeId();
    this.refreshSettings();
    this.loadAppVersion();
  }

  private async loadAppVersion(): Promise<void> {
    try {
      const info = await bundleManager.getBundleInfoForSelf(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
      this.appVersion = info.versionName;
      this.buildNumber = info.versionCode.toString();
    } catch (error) {
      console.error('读取应用版本失败:', JSON.stringify(error));
    }
  }

  aboutToDisappear() {
    this.removeThemeListener?.();
    this.removeThemeListener = undefined;
  }

  private refreshSettings(): void {
    if (!this.active) { return; }
    this.currentTheme = this.themeService.getCurrentTheme();
    this.selectedThemeId = this.themeService.getSelectedThemeId();
    this.loadEditorPrefs();
  }

  private async loadEditorPrefs() {
    try {
      if (!this.context) return;
      const store = preferences.getPreferencesSync(this.context, { name: 'settings' });
      this.fontSize = Math.max(10, Math.min(24, Math.round(store.getSync('fontSize', 14) as number)));
      const storedLineHeight = store.getSync('lineHeight', this.fontSize + 8) as number;
      this.lineHeight = Math.max(16, this.fontSize + 4, Math.min(36, Math.round(storedLineHeight)));
      this.showLineNumbers = store.getSync('showLineNumbers', true) as boolean;
      this.wordWrap = store.getSync('wordWrap', false) as boolean;
    } catch (e) {
      console.error('加载编辑器设置失败:', JSON.stringify(e));
    }
  }

  private async saveFontSize(size: number) {
    try {
      if (!this.context) return;
      const store = preferences.getPreferencesSync(this.context, { name: 'settings' });
      this.fontSize = size;
      this.lineHeight = Math.max(this.fontSize + 4, this.lineHeight);
      store.putSync('fontSize', size);
      store.putSync('lineHeight', this.lineHeight);
      this.onEditorPreferencesChange();
      await store.flush();
    } catch (e) {
      console.error('保存字体大小失败:', JSON.stringify(e));
    }
  }

  private async saveLineHeight(height: number) {
    try {
      if (!this.context) return;
      const store = preferences.getPreferencesSync(this.context, { name: 'settings' });
      this.lineHeight = Math.max(this.fontSize + 4, height);
      store.putSync('lineHeight', this.lineHeight);
      this.onEditorPreferencesChange();
      await store.flush();
    } catch (e) {
      console.error('保存行高失败:', JSON.stringify(e));
    }
  }

  private async saveShowLineNumbers(isOn: boolean) {
    try {
      if (!this.context) return;
      const store = preferences.getPreferencesSync(this.context, { name: 'settings' });
      this.showLineNumbers = isOn;
      store.putSync('showLineNumbers', isOn);
      this.onEditorPreferencesChange();
      await store.flush();
    } catch (e) {
      console.error('保存行号设置失败:', JSON.stringify(e));
    }
  }

  private async saveWordWrap(isOn: boolean) {
    try {
      if (!this.context) return;
      const store = preferences.getPreferencesSync(this.context, { name: 'settings' });
      this.wordWrap = isOn;
      store.putSync('wordWrap', isOn);
      this.onEditorPreferencesChange();
      await store.flush();
    } catch (e) {
      console.error('保存自动换行设置失败:', JSON.stringify(e));
    }
  }

  private selectTheme(themeId: string) {
    const switched = this.themeService.switchTheme(themeId);
    if (switched) {
      this.themeService.saveThemePreference(themeId);
    }
  }

  private themeOptions(): SelectOption[] {
    const options: SelectOption[] = [{ value: '跟随系统' }];
    this.themes.forEach((theme: Theme) => options.push({ value: theme.name }));
    return options;
  }

  private openFeedback() {
    try {
      if (!this.context) return;
      const want: Want = {
        action: 'ohos.want.action.sendToData',
        uri: `mailto:${SUPPORT_EMAIL}?subject=元代码反馈&body=请描述您的问题或建议：`
      };
      this.context.startAbility(want).catch(() => {
        this.showFeedbackDialog();
      });
    } catch (e) {
      this.showFeedbackDialog();
    }
  }

  private showFeedbackDialog() {
    this.getUIContext().getPromptAction().showDialog({
      title: '反馈方式',
      message: `请发送邮件至：${SUPPORT_EMAIL}`,
      buttons: [
        { text: '复制邮箱', color: this.currentTheme.colors.primary },
        { text: '确定', color: this.currentTheme.colors.textSecondary }
      ]
    }).then((result: DialogResult) => {
      if (result.index === 0) {
        this.copyText(SUPPORT_EMAIL, '邮箱已复制');
      }
    }).catch((err: Error) => {
      console.error('showFeedbackDialog error:', err.message);
    });
  }

  build() {
    WithTheme({ colorMode: this.currentTheme.id === 'light' || this.currentTheme.id === 'harmony-light' ?
      ThemeColorMode.LIGHT : ThemeColorMode.DARK }) {
      Column() {
        this.settingsContent()
      }.width('100%').height('100%').backgroundColor(this.currentTheme.colors.background)
    }
  }

  @Builder
  settingsContent() {
    List({ space: 20, scroller: this.scroller }) {
      ListItem() { this.buildThemeSection() }
      ListItem() { this.buildEditorSection() }
      ListItem() { this.buildNavigationSection() }
      ListItem() { this.buildLanguageSection() }
      ListItem() { this.buildRateBannerSection() }
      ListItem() { this.buildDeveloperAppsSection() }
      ListItem() { this.buildAboutSection() }
      ListItem() { this.buildFeedbackSection() }
    }
    .width('100%').constraintSize({ maxWidth: 760 })
    .attributeModifier(new NativeFullViewport())
    .padding({ left: 16, right: 16 }).scrollBar(BarState.Auto)
    // The expanded viewport begins at the window's top; keep the first item below the title at rest.
    .contentStartOffset(16 + nativeTitleTopInset(this.getUIContext(), this.topRectHeight))
    .contentEndOffset(16 + this.bottomInset + nativeBottomInset(this.getUIContext(), this.bottomRectHeight))
    .backgroundColor(this.currentTheme.colors.background)
    .onAppear(() => {
      // Navigation binds the scroller before the leading inset is laid out.
      // Align after the first layout so the theme picker starts below the title.
      setTimeout(() => { this.scroller.scrollEdge(Edge.Top); }, 50);
    })
  }

  @Builder
  buildEditorSection() {
    Column() {
      Text($r('app.string.settings_editor')).fontSize(13).fontColor(this.currentTheme.colors.textSecondary)
        .width('100%').padding({ left: 4, bottom: 8 })

      Column() {
        Row() {
          Text($r('app.string.settings_font_size')).fontSize(16).fontColor(this.currentTheme.colors.text)
          Blank()
          Text(`${this.fontSize} vp`).fontSize(14).fontColor(this.currentTheme.colors.textSecondary)
        }
        .width('100%').padding({ left: 12, right: 12, top: 12, bottom: 8 })

        Row({ space: 12 }) {
          Text('A').fontSize(12).fontColor(this.currentTheme.colors.textSecondary)
          Slider({ value: this.fontSize, min: 10, max: 24, step: 1 })
            .layoutWeight(1)
            .blockColor(this.currentTheme.colors.primary)
            .trackColor(this.currentTheme.colors.border)
            .selectedColor(this.currentTheme.colors.primary)
            .accessibilityText('代码字号')
            .onChange((value: number, mode: SliderChangeMode) => {
              this.fontSize = value;
              this.lineHeight = Math.max(value + 4, this.lineHeight);
              if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) { this.saveFontSize(value); }
            })
          Text('A').fontSize(20).fontColor(this.currentTheme.colors.textSecondary)
        }
        .width('100%').padding({ left: 12, right: 12, bottom: 12 })

        Row() {
          Text($r('app.string.settings_line_height')).fontSize(16).fontColor(this.currentTheme.colors.text)
          Blank()
          Text(`${this.lineHeight} vp`).fontSize(14).fontColor(this.currentTheme.colors.textSecondary)
        }
        .width('100%').padding({ left: 12, right: 12, top: 4, bottom: 8 })

        Row({ space: 12 }) {
          Text('紧凑').fontSize(12).fontColor(this.currentTheme.colors.textSecondary)
          Slider({ value: this.lineHeight, min: Math.max(16, this.fontSize + 4), max: 36, step: 1 })
            .layoutWeight(1)
            .blockColor(this.currentTheme.colors.primary)
            .trackColor(this.currentTheme.colors.border)
            .selectedColor(this.currentTheme.colors.primary)
            .accessibilityText('代码行高')
            .onChange((value: number, mode: SliderChangeMode) => {
              this.lineHeight = value;
              if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) { this.saveLineHeight(value); }
            })
          Text('宽松').fontSize(12).fontColor(this.currentTheme.colors.textSecondary)
        }
        .width('100%').padding({ left: 12, right: 12, bottom: 12 })

        Divider().strokeWidth(0.5).color(this.currentTheme.colors.border).margin({ left: 12, right: 12 })

        Row() {
          Text($r('app.string.settings_line_numbers')).fontSize(16).fontColor(this.currentTheme.colors.text)
          Blank()
          Toggle({ type: ToggleType.Switch, isOn: this.showLineNumbers })
            .selectedColor(this.currentTheme.colors.primary)
            .accessibilityText('显示行号')
            .onChange((isOn: boolean) => { this.saveShowLineNumbers(isOn); })
        }
        .width('100%').padding({ left: 12, right: 12, top: 10, bottom: 10 })

        Divider().strokeWidth(0.5).color(this.currentTheme.colors.border).margin({ left: 12, right: 12 })

        Row() {
          Text('自动换行').fontSize(16).fontColor(this.currentTheme.colors.text)
          Blank()
          Toggle({ type: ToggleType.Switch, isOn: this.wordWrap })
            .selectedColor(this.currentTheme.colors.primary)
            .accessibilityText('自动换行')
            .onChange((isOn: boolean) => { this.saveWordWrap(isOn); })
        }
        .width('100%').padding({ left: 12, right: 12, top: 10, bottom: 12 })

        Column() { this.editorPreview() }
          .width('100%').padding({ left: 12, right: 12, bottom: 12 })
      }
      .width('100%').backgroundColor(this.currentTheme.colors.surface).borderRadius(16).padding(4)
    }
    .width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  editorPreview() {
    Row({ space: 12 }) {
      if (this.showLineNumbers) {
        Text('1\n2\n3').fontFamily('monospace').fontSize(this.fontSize).lineHeight(this.lineHeight)
          .fontColor(this.currentTheme.editor.lineNumber).align(Alignment.Top)
      }
      Column() {
        Text() {
          Span('const ').fontColor(this.currentTheme.syntax.keyword)
          Span('message').fontColor(this.currentTheme.editor.text)
          Span(' = ').fontColor(this.currentTheme.syntax.operator)
          Span("'元代码';").fontColor(this.currentTheme.syntax.string)
        }.fontFamily('monospace').fontSize(this.fontSize).lineHeight(this.lineHeight)
          .height(this.lineHeight).width('100%').maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text('// 预览字号、行高和主题').fontColor(this.currentTheme.syntax.comment)
          .fontFamily('monospace').fontSize(this.fontSize).lineHeight(this.lineHeight)
          .height(this.lineHeight).width('100%').maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text() {
          Span('console.log').fontColor(this.currentTheme.syntax.function)
          Span('(message);').fontColor(this.currentTheme.editor.text)
        }.fontFamily('monospace').fontSize(this.fontSize).lineHeight(this.lineHeight)
          .height(this.lineHeight).width('100%').maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
    }.width('100%').padding(12).alignItems(VerticalAlign.Top)
      .backgroundColor(this.currentTheme.editor.background).borderRadius(8)
      .accessibilityText('代码显示预览')
  }

  @Builder
  buildThemeSection() {
    Column({ space: 8 }) {
      Text($r('app.string.settings_theme')).fontSize(13).fontColor(this.currentTheme.colors.textSecondary)
        .width('100%').padding({ left: 4 })
      Row({ space: 12 }) {
        Column({ space: 4 }) {
          Text('界面主题').fontSize(16).fontColor(this.currentTheme.colors.text)
          Text(this.selectedThemeId === 'system' ? `跟随系统 · 当前${this.currentTheme.name}` : '编辑器与界面的配色')
            .fontSize(12).fontColor(this.currentTheme.colors.textSecondary)
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        Select(this.themeOptions())
          .selected(this.selectedThemeId === 'system' ? 0 :
            this.themes.findIndex((theme: Theme) => theme.id === this.selectedThemeId) + 1)
          .value(this.selectedThemeId === 'system' ? '跟随系统' : this.currentTheme.name)
          .fontColor(this.currentTheme.colors.primary)
          .onSelect((index: number) => this.selectTheme(index === 0 ? 'system' : this.themes[index - 1].id))
      }.width('100%').padding(16).borderRadius(16).backgroundColor(this.currentTheme.colors.surface)
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  buildLanguageSection() {
    Column() {
      Text($r('app.string.settings_language')).fontSize(13).fontColor(this.currentTheme.colors.textSecondary)
        .width('100%').padding({ left: 4, bottom: 8 })

      Column() {
        Row() {
          Column({ space: 4 }) {
            Text($r('app.string.settings_language')).fontSize(16).fontColor(this.currentTheme.colors.text)
            Text('请在系统设置中切换语言\nPlease change language in system settings')
              .fontSize(12)
              .fontColor(this.currentTheme.colors.textSecondary)
              .opacity(0.7)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .width('100%').padding({ left: 12, right: 12, top: 12, bottom: 12 })
      }
      .width('100%').backgroundColor(this.currentTheme.colors.surface).borderRadius(16).padding(4)
    }
    .width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  buildNavigationSection() {
    Column() {
      Text('快捷入口')
        .fontSize(13)
        .fontColor(this.currentTheme.colors.textSecondary)
        .width('100%')
        .padding({ left: 4, bottom: 8 })

      Column() {
        this.navigationItem('插件管理', 'pages/Plugins')
        Divider().strokeWidth(0.5).color(this.currentTheme.colors.border).margin({ left: 16, right: 16 })
        this.navigationItem($r('app.string.recent_projects_title'), 'pages/RecentProjects')
        Divider().strokeWidth(0.5).color(this.currentTheme.colors.border).margin({ left: 16, right: 16 })
        this.navigationItem($r('app.string.templates_title'), 'pages/Templates')
        Divider().strokeWidth(0.5).color(this.currentTheme.colors.border).margin({ left: 16, right: 16 })
        this.navigationItem($r('app.string.help_title'), 'pages/Help')
        Divider().strokeWidth(0.5).color(this.currentTheme.colors.border).margin({ left: 16, right: 16 })
        this.navigationItem($r('app.string.learning_title'), 'pages/Learning')
        Divider().strokeWidth(0.5).color(this.currentTheme.colors.border).margin({ left: 16, right: 16 })
        this.navigationItem($r('app.string.changelog_title'), 'pages/Changelog')
      }
      .width('100%')
      .backgroundColor(this.currentTheme.colors.surface)
      .borderRadius(16)
      .clip(true)
      .padding({ top: 4, bottom: 4 })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  navigationItem(label: ResourceStr, url: string) {
    Row() {
      Text(label).fontSize(16).fontColor(this.currentTheme.colors.text).layoutWeight(1)
      SymbolGlyph($r('sys.symbol.chevron_right')).fontSize(16).fontColor([this.currentTheme.colors.textSecondary])
    }
    .width('100%').height(52).padding({ left: 16, right: 16 })
    .onClick(() => { router.pushUrl({ url: url }); })
  }

  @Builder
  buildRateBannerSection() {
    Row({ space: 12 }) {
      Column({ space: 3 }) {
        Text('喜欢「元代码」吗？')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.currentTheme.colors.text)
        Text('你的五星好评是我持续开源维护的动力')
          .fontSize(12.5)
          .fontColor(this.currentTheme.colors.textSecondary)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Button('去好评')
        .height(34)
        .padding({ left: 16, right: 16 })
        .borderRadius(17)
        .backgroundColor(this.currentTheme.colors.primary)
        .fontColor('#FFFFFF')
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .onClick(() => {
          RatingPromptManager.shared.openManually();
        })
    }
    .width('100%')
    .padding({ left: 16, right: 14, top: 14, bottom: 14 })
    .borderRadius(16)
    .linearGradient({
      angle: 135,
      colors: [
        ['#22F5A623', 0.0],
        ['#144F46E5', 1.0]
      ]
    })
    .border({ width: 0.5, color: '#33F5A623' })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  buildDeveloperAppsSection() {
    Column() {
      Text('开发者的更多鸿蒙作品')
        .fontSize(13)
        .fontColor(this.currentTheme.colors.textSecondary)
        .width('100%')
        .padding({ left: 4, bottom: 8 })

      Column() {
        ForEach(DEVELOPER_APPS, (app: DeveloperAppItem, idx: number) => {
          Column() {
            if (idx > 0) {
              Divider().color(this.currentTheme.colors.border).margin({ left: 12, right: 12 })
            }
            Row({ space: 12 }) {
              Image(app.icon)
                .width(44)
                .height(44)
                .borderRadius(11)
                .objectFit(ImageFit.Cover)

              Column({ space: 2 }) {
                Text(app.name)
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.currentTheme.colors.text)
                Text(app.desc)
                  .fontSize(12.5)
                  .fontColor(this.currentTheme.colors.textSecondary)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Text('查看')
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.currentTheme.colors.primary)
                .padding({ left: 14, right: 14, top: 6, bottom: 6 })
                .borderRadius(15)
                .backgroundColor(neutralPillBackground(this.currentTheme))
            }
            .width('100%')
            .padding({ left: 12, right: 12, top: 12, bottom: 12 })
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              openDeveloperAppInStore(this.context, this.getUIContext(), app);
            })
          }
        }, (app: DeveloperAppItem) => app.bundleName)
      }
      .width('100%')
      .backgroundColor(this.currentTheme.colors.surface)
      .borderRadius(16)
      .padding(4)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  buildAboutSection() {
    Column() {
      Text($r('app.string.settings_about')).fontSize(13).fontColor(this.currentTheme.colors.textSecondary)
        .width('100%').padding({ left: 4, bottom: 8 })

      Column() {
        Row({ space: 14 }) {
          Image($r('app.media.startIcon'))
            .width(52)
            .height(52)
            .borderRadius(13)
            .objectFit(ImageFit.Cover)
          Column({ space: 4 }) {
            Text('元代码').fontSize(17).fontWeight(FontWeight.Bold).fontColor(this.currentTheme.colors.text)
            Text(`版本 ${this.appVersion} (${this.buildNumber})`)
              .fontSize(13).fontColor(this.currentTheme.colors.textSecondary)
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 12, bottom: 12 })
        .alignItems(VerticalAlign.Center)

        Divider().color(this.currentTheme.colors.border).margin({ left: 12, right: 12 })
        this.buildItem($r('app.string.settings_developer'), '谢旺涛', false)
        Divider().color(this.currentTheme.colors.border).margin({ left: 12, right: 12 })
        this.buildItem('运营', '张思怡', false)
        Divider().color(this.currentTheme.colors.border).margin({ left: 12, right: 12 })
        this.buildLinkItem('官方网站', OFFICIAL_SITE_LABEL, () => {
          this.openLinkOrCopy(OFFICIAL_SITE_URL);
        })
        Divider().color(this.currentTheme.colors.border).margin({ left: 12, right: 12 })
        this.buildLinkItem('隐私政策', '查看', () => {
          this.openLinkOrCopy(PRIVACY_POLICY_URL);
        })
        Divider().color(this.currentTheme.colors.border).margin({ left: 12, right: 12 })
        this.buildLinkItem('用户协议', '查看', () => {
          this.openLinkOrCopy(USER_TERMS_URL);
        })
        Divider().color(this.currentTheme.colors.border).margin({ left: 12, right: 12 })
        this.buildLinkItem('开源仓库', GITHUB_REPO_LABEL, () => {
          this.showOpenSourceDialog();
        })

      }
      .width('100%').backgroundColor(this.currentTheme.colors.surface).borderRadius(16).padding(4)
    }
    .width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  buildFeedbackSection() {
    Column() {
      Text($r('app.string.settings_feedback')).fontSize(13).fontColor(this.currentTheme.colors.textSecondary)
        .width('100%').padding({ left: 4, bottom: 8 })

      Column() {
        this.buildLinkItem($r('app.string.settings_feedback_title'), $r('app.string.settings_feedback_action'), () => {
          this.openFeedback();
        })

        Divider().color(this.currentTheme.colors.border).margin({ left: 12, right: 12 })

        this.buildLinkItem('GitHub Issues', '提交反馈', () => {
          this.openLinkOrCopy(GITHUB_ISSUES_URL);
        })

        Divider().color(this.currentTheme.colors.border).margin({ left: 12, right: 12 })

        this.buildLinkItem($r('app.string.settings_rate'), $r('app.string.settings_rate_action'), () => {
          RatingPromptManager.shared.openManually();
        })
      }
      .width('100%').backgroundColor(this.currentTheme.colors.surface).borderRadius(16).padding(4)
    }
    .width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  buildItem(label: ResourceStr, value: ResourceStr | string, showArrow: boolean) {
    Row({ space: 8 }) {
      Text(label).fontSize(16).fontColor(this.currentTheme.colors.text)
      Blank()
      Text(value).fontSize(14).fontColor(this.currentTheme.colors.textSecondary)
      if (showArrow) {
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(16)
          .fontColor([this.currentTheme.colors.textSecondary])
      }
    }.width('100%').height(52).padding({ left: 12, right: 12 })
  }

  @Builder
  buildLinkItem(label: ResourceStr | string, value: ResourceStr | string, onClick?: () => void) {
    Row({ space: 12 }) {
      Text(label)
        .fontSize(16)
        .fontColor(this.currentTheme.colors.text)
      Row({ space: 4 }) {
        Text(value)
          .fontSize(14)
          .fontColor(this.currentTheme.colors.textSecondary)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .textAlign(TextAlign.End)
          .flexShrink(1)
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(16)
          .fontColor([this.currentTheme.colors.textSecondary])
      }
      .layoutWeight(1)
      .justifyContent(FlexAlign.End)
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(52)
    .padding({ left: 12, right: 12 })
    .onClick(() => {
      if (onClick) {
        onClick();
      }
    })
  }

  private async openLinkOrCopy(url: string): Promise<void> {
    const opened = await openExternalUrl(this.context, url);
    if (!opened) {
      this.copyText(url);
    }
  }

  private showOpenSourceDialog(): void {
    this.getUIContext().getPromptAction().showDialog({
      title: '开源仓库 · origo-code',
      message: `GitHub 开源地址：\n${this.repositoryUrl}`,
      buttons: [
        { text: '在浏览器打开', color: this.currentTheme.colors.primary },
        { text: '复制链接', color: this.currentTheme.colors.primary },
        { text: '关闭', color: this.currentTheme.colors.textSecondary }
      ]
    }).then((result: DialogResult) => {
      if (result.index === 0) {
        this.openLinkOrCopy(this.repositoryUrl);
      } else if (result.index === 1) {
        this.copyRepositoryUrl();
      }
    }).catch((err: Error) => {
      console.error('showDialog error:', err.message);
    });
  }

  private copyRepositoryUrl(): void {
    this.copyText(this.repositoryUrl);
  }

  private copyText(value: string, successMessage: string = '链接已复制'): void {
    try {
      const pasteboardInstance = pasteboard.getSystemPasteboard();
      const pasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, value);
      pasteboardInstance.setData(pasteData).then(() => {
        this.getUIContext().getPromptAction().showToast({ message: successMessage });
      }).catch((err: Error) => {
        console.error('copy link error:', err.message);
        this.getUIContext().getPromptAction().showToast({ message: '复制失败' });
      });
    } catch (e) {
      console.error('copy link error:', JSON.stringify(e));
      this.getUIContext().getPromptAction().showToast({ message: '复制失败' });
    }
  }
}
