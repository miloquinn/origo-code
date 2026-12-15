/**
 * 帮助与快捷键页 - 液态玻璃设计
 * 离线说明与快捷键列表
 */
import { NativeScrollPage } from '../components/NativePage';
import { router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import pasteboard from '@ohos.pasteboard';
import { ThemeService, Theme } from '../services/ThemeService';
import {
  GITHUB_REPO_URL,
  GITHUB_REPO_LABEL,
  OFFICIAL_SITE_URL,
  OFFICIAL_SITE_LABEL,
  SUPPORT_EMAIL,
  openExternalUrl
} from '../common/AppLinks';

@Entry
@Component
struct Help {
  @State currentTheme: Theme = ThemeService.getInstance().getCurrentTheme();
  @StorageProp('topRectHeight') topRectHeight: number = 0;
  @StorageProp('bottomRectHeight') bottomRectHeight: number = 0;

  private removeThemeListener?: () => void;
  private themeService: ThemeService = ThemeService.getInstance();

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
      NativeScrollPage({ title: $r('app.string.help_title'), theme: this.currentTheme, content: () => { this.pageContent(); } })
    }.width('100%').height('100%')
  }

  @Builder
  pageContent() {
    Column({ space: 16 }) {
      this.buildQuickStart()
      this.buildShortcuts()
      this.buildGestures()
      this.buildTips()
      this.buildOpenSource()
    }.width('100%')
  }

  @Builder
  buildSectionTitle(title: ResourceStr) {
    Text(title)
      .fontSize(13)
      .fontColor(this.currentTheme.colors.textSecondary)
      .width('100%')
      .padding({ left: 4, bottom: 8 })
  }

  @Builder
  buildQuickStart() {
    Column() {
      this.buildSectionTitle($r('app.string.help_quick_start'))
      Column({ space: 8 }) {
        this.buildBullet($r('app.string.help_quick_start_1'))
        this.buildBullet($r('app.string.help_quick_start_2'))
        this.buildBullet($r('app.string.help_quick_start_3'))
      }
      .width('100%')
      .padding(12)
      .backgroundColor(this.currentTheme.colors.surface)
      .borderRadius(16)
      .border({ width: 1, color: `${this.currentTheme.colors.border}60` })
      .shadow({
        radius: 16,
        color: `${this.currentTheme.colors.primary}15`,
        offsetX: 0,
        offsetY: 4
      })
    }
    .width('100%')
  }

  @Builder
  buildShortcuts() {
    Column() {
      this.buildSectionTitle($r('app.string.help_shortcuts'))
      Column({ space: 8 }) {
        // 设备限制提示 - 液态玻璃
        Row({ space: 8 }) {
          Text('⚠️')
            .fontSize(14)
          Text('快捷键仅支持电脑端或连接外接键盘的平板设备')
            .fontSize(12)
            .fontColor(this.currentTheme.colors.textSecondary)
            .layoutWeight(1)
        }
        .width('100%')
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .backgroundColor(`${this.currentTheme.colors.primary}25`)
        .borderRadius(10)
        .border({ width: 1, color: `${this.currentTheme.colors.primary}40` })

        this.buildKeyRow('Ctrl + S', $r('app.string.help_shortcut_save'))
        this.buildKeyRow('Ctrl + F', $r('app.string.help_shortcut_search'))
        this.buildKeyRow('Ctrl + Alt + L', $r('app.string.help_shortcut_format'))
      }
      .width('100%')
      .padding(12)
      .backgroundColor(this.currentTheme.colors.surface)
      .borderRadius(16)
      .border({ width: 1, color: `${this.currentTheme.colors.border}60` })
      .shadow({
        radius: 16,
        color: `${this.currentTheme.colors.primary}15`,
        offsetX: 0,
        offsetY: 4
      })
    }
    .width('100%')
  }

  @Builder
  buildGestures() {
    Column() {
      this.buildSectionTitle($r('app.string.help_gestures'))
      Column({ space: 8 }) {
        this.buildBullet('点击底部文件页签管理文件，长按文件可重命名或删除')
        this.buildBullet('点击代码即可编辑，实时显示语法高亮；收起键盘即可阅读')
        this.buildBullet('点击当前文件标签右侧的 × 可关闭，或长按标签选择关闭；未保存时会提示确认')
        this.buildBullet('JavaScript、TypeScript、Python、Lua 与 SQL 可离线运行；运行配置提供参数、标准输入和超时，运行中可点击停止')
        this.buildBullet('更多 → 插件管理可本地导入 .origo-plugin 包；安装后可使用插件提供的命令、语言和编译功能，也可停用或卸载')
        this.buildBullet('C / C++ 示例插件支持单文件本地编译、运行和 WebAssembly；选择构建 / 打包生成文件，再从导出编译产物保存')
        this.buildBullet('Lua 支持标准库、io.read 和 arg；SQL 使用 SQLite，每次运行新的内存数据库，查询最多显示 200 行')
        this.buildBullet('Python 仅支持内置标准库，TypeScript 不提供 Node.js 模块；运行文件为临时文件，其他语言仍可编辑和保存')
      }
      .width('100%')
      .padding(12)
      .backgroundColor(this.currentTheme.colors.surface)
      .borderRadius(16)
      .border({ width: 1, color: `${this.currentTheme.colors.border}60` })
      .shadow({
        radius: 16,
        color: `${this.currentTheme.colors.primary}15`,
        offsetX: 0,
        offsetY: 4
      })
    }
    .width('100%')
  }

  @Builder
  buildTips() {
    Column() {
      this.buildSectionTitle($r('app.string.help_tips'))
      Column({ space: 8 }) {
        this.buildBullet($r('app.string.help_tip_1'))
        this.buildBullet($r('app.string.help_tip_2'))
        this.buildBullet($r('app.string.help_tip_3'))
      }
      .width('100%')
      .padding(12)
      .backgroundColor(this.currentTheme.colors.surface)
      .borderRadius(16)
      .border({ width: 1, color: `${this.currentTheme.colors.border}60` })
      .shadow({
        radius: 16,
        color: `${this.currentTheme.colors.primary}15`,
        offsetX: 0,
        offsetY: 4
      })
    }
    .width('100%')
  }

  @Builder
  buildOpenSource() {
    Column() {
      this.buildSectionTitle('官网与开源')
      Column({ space: 10 }) {
        Text(`origo-code（元代码）基于 MIT 协议开源，欢迎访问官网 ${OFFICIAL_SITE_LABEL}、浏览源码或通过 ${SUPPORT_EMAIL} 联系反馈。`)
          .fontSize(13)
          .fontColor(this.currentTheme.colors.textSecondary)
          .width('100%')
        Text(GITHUB_REPO_LABEL)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.currentTheme.colors.primary)
          .width('100%')
        Row({ space: 10 }) {
          Button('访问官网')
            .height(36)
            .fontSize(13)
            .onClick(() => {
              const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
              openExternalUrl(ctx, OFFICIAL_SITE_URL).then((ok: boolean) => {
                if (!ok) { this.copyTextUrl(OFFICIAL_SITE_URL, '官网地址已复制'); }
              });
            })
          Button('开源仓库')
            .height(36)
            .fontSize(13)
            .fontColor(this.currentTheme.colors.text)
            .backgroundColor(this.currentTheme.colors.background)
            .onClick(() => {
              const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
              openExternalUrl(ctx, GITHUB_REPO_URL).then((ok: boolean) => {
                if (!ok) { this.copyRepoUrl(); }
              });
            })
          Button('复制链接')
            .height(36)
            .fontSize(13)
            .fontColor(this.currentTheme.colors.text)
            .backgroundColor(this.currentTheme.colors.background)
            .onClick(() => { this.copyRepoUrl(); })
        }.width('100%')
      }
      .width('100%')
      .padding(14)
      .backgroundColor(this.currentTheme.colors.surface)
      .borderRadius(16)
      .border({ width: 1, color: `${this.currentTheme.colors.border}60` })
    }
    .width('100%')
  }

  private copyRepoUrl(): void {
    this.copyTextUrl(GITHUB_REPO_URL, 'GitHub 地址已复制');
  }

  private copyTextUrl(url: string, toastText: string): void {
    try {
      const pasteboardInstance = pasteboard.getSystemPasteboard();
      const pasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, url);
      pasteboardInstance.setData(pasteData).then(() => {
        this.getUIContext().getPromptAction().showToast({ message: toastText });
      }).catch(() => {});
    } catch (_) {}
  }

  @Builder
  buildBullet(text: ResourceStr) {
    Row({ space: 8 }) {
      Text('•')
        .fontSize(14)
        .fontColor(this.currentTheme.colors.primary)
      Text(text)
        .fontSize(14)
        .fontColor(this.currentTheme.colors.text)
        .layoutWeight(1)
    }
    .width('100%')
  }

  @Builder
  buildKeyRow(keyText: string, desc: ResourceStr) {
    Row({ space: 12 }) {
      Text(keyText)
        .fontSize(12)
        .fontColor(this.currentTheme.colors.text)
        .padding({ left: 8, right: 8, top: 4, bottom: 4 })
        .backgroundColor(this.currentTheme.editor.background)
        .borderRadius(8)
        .border({ width: 1, color: this.currentTheme.colors.border })
      Text(desc)
        .fontSize(13)
        .fontColor(this.currentTheme.colors.textSecondary)
        .layoutWeight(1)
    }
    .width('100%')
  }
}
