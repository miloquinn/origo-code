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
      version: '4.2.0',
      date: '2026-12-09',
      highlight: '在线插件市场与核心编辑升级',
      items: [
        '新增在线插件市场，支持从 GitHub 开源目录获取、校验 SHA-256 并一键安装或升级插件',
        '内置 JSON 工具与代码统计官方插件包，C/C++ 工具链插件支持在线一键获取',
        '编辑器支持查找高亮与点击跳转定位、状态栏实时行列号、自动缩进、自动括号配对与自动换行',
        '支持跨标签与格式化后的文档撤销/重做历史，以及未保存草稿会话持久化恢复',
        '移动端新增常用编码符号快捷工具条，支持一键撤销、重做与常用符号输入',
        '工作区支持多级目录展开、新建文件夹及长按目录操作，支持系统传入文件打开',
        '恢复 Markdown 实时排版预览（宽屏分栏 / 手机弹出预览）',
        '设置与帮助页集成开源仓库地址（github.com/miloquinn/origo-code）与反馈入口'
      ]
    },
    {
      version: '4.1.0',
      date: '2026-10-11',
      highlight: '原生鸿蒙工作区',
      items: [
        '采用原生鸿蒙导航、菜单和沉浸光感悬浮导航栏',
        '页面背景延伸至底部手势区，适配深浅色和跟随系统',
        '统一使用实时语法高亮编辑器，收起键盘即可阅读',
        'JavaScript、TypeScript 与 Python 改为本地离线运行，移除远程执行服务',
        '支持运行参数、标准输入、手动停止与超时停止，每次运行使用独立的临时环境',
        '新增内置 Lua 5.4 和 SQLite 离线运行、文件识别、高亮及示例模板',
        '手机与宽屏采用自适应工作区布局，侧栏与控制台可独立收起',
        '新增文件标签关闭按钮，未保存内容可保存、不保存或取消关闭',
        '优化设置页滚动、搜索提示和文件列表显示',
        '建立扩展命令与语言服务接口，内置文本处理扩展',
        '新增本地插件导入、权限预览、启停、替换安装和卸载，开放插件 API v1',
        '插件可提供本地运行器和编译产物；C / C++ 示例支持标准库、编译运行与 WebAssembly 导出'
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
