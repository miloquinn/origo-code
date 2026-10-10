/**
 * 底部控制台面板
 * 用于显示代码运行结果和日志
 */
import { ThemeService, Theme } from '../services/ThemeService';

@Component
export struct ConsolePanel {
  @Prop visible: boolean = false;
  @Prop logs: string[] = [];
  @Prop panelHeight: number = 300;
  @Prop isExecuting: boolean = false; // 是否正在执行代码
  @Prop runtimeLanguage: string = '';
  @Prop runtimeMode: string = '';
  @Prop lastDurationMs: number = 0;
  @Prop lastExitCode: number = 0;
  @Prop recentRuns: string[] = [];
  onClearLogs?: () => void;
  onCopyLogs?: () => void;
  onClose?: () => void;

  @State currentTheme: Theme = ThemeService.getInstance().getCurrentTheme();
  private themeService: ThemeService = ThemeService.getInstance();
  private scroller: Scroller = new Scroller();
  private removeThemeListener?: () => void;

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

  build() {
    Column() {
      // 顶部工具栏
      Row({ space: 8 }) {
        Column({ space: 2 }) {
          Text('控制台')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.currentTheme.colors.text)
          Text(this.isExecuting ? '运行中' : 'Execution Console')
            .fontSize(11)
            .fontColor(this.currentTheme.colors.textSecondary)
            .opacity(0.7)
        }

        Blank()

        Row({ space: 6 }) {
          this.buildActionButton('复制', () => {
            this.onCopyLogs?.();
          })
          this.buildActionButton('清空', () => {
            this.onClearLogs?.();
          })
          this.buildActionButton('隐藏', () => {
            this.onClose?.();
          })
        }

        Text(this.getRunStatusText())
          .fontSize(11)
          .fontColor(this.getRunStatusColor())
          .fontWeight(FontWeight.Medium)
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .backgroundColor(`${this.getRunStatusColor()}20`)
          .borderRadius(999)
      }
      .width('100%')
      .height(48)
      .padding({ left: 12, right: 12, top: 2 })
      .backgroundColor(this.currentTheme.colors.surface)
      .border({ width: { bottom: 1 }, color: this.currentTheme.colors.border })
      .hitTestBehavior(HitTestMode.Block)

      // 运行信息栏
      Row({ space: 8 }) {
        this.buildMetaBadge('Lang', this.runtimeLanguage || '-')
        this.buildMetaBadge('Mode', this.runtimeMode || '-')
        this.buildMetaBadge('Exit', `${this.lastExitCode}`)
        this.buildMetaBadge('Time', `${this.lastDurationMs}ms`)
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 4, bottom: 8 })
      .backgroundColor(this.currentTheme.colors.surface)
      .border({ width: { bottom: 1 }, color: `${this.currentTheme.colors.border}80` })

      if (this.recentRuns.length > 0) {
        Column({ space: 6 }) {
          Text('最近运行')
            .fontSize(11)
            .fontColor(this.currentTheme.colors.textSecondary)
            .opacity(0.9)
          ForEach(this.recentRuns.slice(0, 3), (entry: string, index: number) => {
            Text(entry)
              .fontSize(11.5)
              .fontFamily('monospace')
              .fontColor(this.currentTheme.colors.textSecondary)
              .width('100%')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .padding({ left: 8, right: 8, top: 4, bottom: 4 })
              .backgroundColor(this.currentTheme.editor.background)
              .borderRadius(8)
          }, (entry: string, index: number) => `run_${index}`)
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 4, bottom: 8 })
        .backgroundColor(this.currentTheme.colors.surface)
        .border({ width: { bottom: 1 }, color: `${this.currentTheme.colors.border}70` })
      }

      // 日志显示区
      Scroll(this.scroller) {
        Column({ space: 4 }) {
          // 执行中状态
          if (this.isExecuting) {
            Row({ space: 8 }) {
              LoadingProgress()
                .width(18)
                .height(18)
                .color(this.currentTheme.colors.primary)
              Text('正在执行代码，请稍候...')
                .fontSize(13)
                .fontColor(this.currentTheme.colors.textSecondary)
            }
            .width('100%')
            .padding(16)
            .justifyContent(FlexAlign.Center)
          } else if (this.logs.length === 0) {
            Text('点击运行按钮执行代码...')
              .fontSize(13)
              .fontColor(this.currentTheme.colors.textSecondary)
              .margin({ top: 16 })
              .width('100%')
              .textAlign(TextAlign.Center)
              .opacity(0.6)
          } else {
            ForEach(this.logs, (log: string, index: number) => {
              Text(log)
                .fontSize(12.5)
                .fontFamily('monospace')
                .fontColor(this.getLogColor(log))
                .width('100%')
                .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                .backgroundColor(this.getLogBackground(log))
                .borderRadius(8)
                .copyOption(CopyOptions.LocalDevice)
                .border({ width: 1, color: `${this.getLogColor(log)}18` })
            })
          }
        }
        .width('100%')
        .padding({ left: 8, right: 8, top: 8, bottom: 8 })
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.TopStart)
      .backgroundColor(this.currentTheme.editor.background)
    }
    .width('100%')
    .height(this.panelHeight)
    .backgroundColor(this.currentTheme.colors.surface)
    .border({ width: { top: 1 }, color: this.currentTheme.colors.border })
    .borderRadius({ topLeft: 16, topRight: 16 })
    .clip(true)
    .shadow({ radius: 10, color: 'rgba(0,0,0,0.1)', offsetY: -2 })
    .visibility(this.visible ? Visibility.Visible : Visibility.None)
    .opacity(this.visible ? 1 : 0)
    .transition(TransitionEffect.move(TransitionEdge.BOTTOM).animation({ duration: 300 }))
    .hitTestBehavior(HitTestMode.Block)
  }

  @Builder
  private buildActionButton(text: string, onClick: () => void) {
    Button(text)
      .height(26)
      .padding({ left: 8, right: 8 })
      .fontSize(11)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.currentTheme.colors.textSecondary)
      .backgroundColor(this.currentTheme.editor.background)
      .borderRadius(8)
      .border({ width: 1, color: `${this.currentTheme.colors.border}88` })
      .onClick(onClick)
  }

  @Builder
  private buildMetaBadge(label: string, value: string) {
    Row({ space: 4 }) {
      Text(label)
        .fontSize(10)
        .fontColor(this.currentTheme.colors.textSecondary)
      Text(value)
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.currentTheme.colors.text)
    }
    .padding({ left: 8, right: 8, top: 4, bottom: 4 })
    .backgroundColor(this.currentTheme.editor.background)
    .borderRadius(999)
    .border({ width: 1, color: `${this.currentTheme.colors.border}80` })
  }

  private getRunStatusText(): string {
    if (!this.runtimeLanguage) {
      return 'IDLE';
    }
    if (this.isExecuting) {
      return 'RUNNING';
    }
    return this.lastExitCode === 0 ? 'SUCCESS' : 'FAILED';
  }

  private getRunStatusColor(): string {
    if (!this.runtimeLanguage) {
      return this.currentTheme.colors.textSecondary;
    }
    if (this.isExecuting) {
      return this.currentTheme.colors.warning;
    }
    return this.lastExitCode === 0 ? this.currentTheme.colors.success : this.currentTheme.colors.error;
  }

  private getLogColor(log: string): string {
    if (log.startsWith('[Error]') || log.includes('[Runtime Error]')) {
      return this.currentTheme.colors.error;
    }
    if (log.startsWith('[Warn]')) {
      return this.currentTheme.colors.warning;
    }
    if (log.startsWith('[Output]')) {
      return this.currentTheme.colors.success;
    }
    if (log.startsWith('[System]')) {
      return this.currentTheme.colors.textSecondary;
    }
    return this.currentTheme.colors.text;
  }

  private getLogBackground(log: string): string {
    if (log.startsWith('[Error]') || log.includes('[Runtime Error]')) {
      return `${this.currentTheme.colors.error}12`;
    }
    if (log.startsWith('[Warn]')) {
      return `${this.currentTheme.colors.warning}12`;
    }
    if (log.startsWith('[Output]')) {
      return `${this.currentTheme.colors.success}12`;
    }
    if (log.startsWith('[System]')) {
      return `${this.currentTheme.colors.border}22`;
    }
    return `${this.currentTheme.colors.border}12`;
  }
}
