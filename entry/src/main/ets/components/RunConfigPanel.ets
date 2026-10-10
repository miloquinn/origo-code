/**
 * 运行配置面板
 * 用于配置执行语言、参数、stdin 和超时
 */
import { Theme, ThemeService } from '../services/ThemeService';

@Component
export struct RunConfigPanel {
  @Prop theme: Theme = ThemeService.getInstance().getCurrentTheme();
  @Prop runLanguage: string = 'auto';
  @Prop runPreset: string = 'standard';
  @Prop runLanguageOptions: string[] = [];
  @Prop runArgs: string = '';
  @Prop runStdin: string = '';
  @Prop runTimeoutMs: number = 15000;
  @Prop forceRemoteForJs: boolean = false;

  onLanguageChange?: (language: string) => void;
  onPresetChange?: (preset: string) => void;
  onArgsChange?: (value: string) => void;
  onStdinChange?: (value: string) => void;
  onTimeoutChange?: (value: string) => void;
  onToggleForceRemoteForJs?: (isOn: boolean) => void;

  build() {
    Column({ space: 10 }) {
      Row() {
        Column({ space: 2 }) {
          Text('运行配置')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme.colors.text)
          Text('支持多语言远程执行，JavaScript 可切换本地引擎')
            .fontSize(11)
            .fontColor(this.theme.colors.textSecondary)
            .opacity(0.8)
        }
        .alignItems(HorizontalAlign.Start)
        Blank()
        Text(`${this.runTimeoutMs}ms`)
          .fontSize(11)
          .fontColor(this.theme.colors.primary)
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .backgroundColor(`${this.theme.colors.primary}18`)
          .borderRadius(999)
      }
      .width('100%')

      Scroll() {
        Row({ space: 8 }) {
          ForEach(this.getLanguageOptions(), (option: string) => {
            Button(this.getLanguageLabel(option))
              .height(34)
              .padding({ left: 10, right: 10 })
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.runLanguage === option ? Color.White : this.theme.colors.text)
              .backgroundColor(this.runLanguage === option ? this.theme.colors.primary : this.theme.editor.background)
              .borderRadius(10)
              .border({
                width: 1,
                color: this.runLanguage === option ? this.theme.colors.primary : this.theme.colors.border
              })
              .onClick(() => {
                this.onLanguageChange?.(option);
              })
          }, (option: string) => option)
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')

      Row({ space: 8 }) {
        Text('预设')
          .fontSize(12)
          .fontColor(this.theme.colors.textSecondary)
        this.buildPresetChip('fast', '快速')
        this.buildPresetChip('standard', '标准')
        this.buildPresetChip('extended', '扩展')
      }
      .width('100%')

      Row({ space: 8 }) {
        TextInput({ placeholder: '运行参数，例如: -v "hello world"', text: this.runArgs })
          .layoutWeight(1)
          .height(40)
          .fontSize(13)
          .fontColor(this.theme.colors.text)
          .placeholderColor(this.theme.colors.textSecondary)
          .backgroundColor(this.theme.editor.background)
          .borderRadius(10)
          .border({ width: 1, color: this.theme.colors.border })
          .padding({ left: 10, right: 10 })
          .onChange((value: string) => {
            this.onArgsChange?.(value);
          })

        TextInput({ placeholder: '超时(ms)', text: `${this.runTimeoutMs}` })
          .width(106)
          .height(40)
          .fontSize(13)
          .fontColor(this.theme.colors.text)
          .placeholderColor(this.theme.colors.textSecondary)
          .backgroundColor(this.theme.editor.background)
          .borderRadius(10)
          .border({ width: 1, color: this.theme.colors.border })
          .padding({ left: 10, right: 10 })
          .onChange((value: string) => {
            this.onTimeoutChange?.(value);
          })
      }
      .width('100%')

      Row() {
        Text('JavaScript 强制远程执行')
          .fontSize(13)
          .fontColor(this.theme.colors.text)
        Blank()
        Toggle({ type: ToggleType.Switch, isOn: this.forceRemoteForJs })
          .selectedColor(this.theme.colors.primary)
          .onChange((isOn: boolean) => {
            this.onToggleForceRemoteForJs?.(isOn);
          })
      }
      .width('100%')
      .padding({ left: 2, right: 2 })

      TextArea({ text: this.runStdin, placeholder: '标准输入 stdin（可选）' })
        .width('100%')
        .height(84)
        .fontSize(13)
        .fontColor(this.theme.colors.text)
        .placeholderColor(this.theme.colors.textSecondary)
        .backgroundColor(this.theme.editor.background)
        .borderRadius(10)
        .border({ width: 1, color: this.theme.colors.border })
        .padding({ left: 10, right: 10, top: 8, bottom: 8 })
        .onChange((value: string) => {
          this.onStdinChange?.(value);
        })
    }
    .width('100%')
    .padding(12)
    .backgroundColor(this.theme.colors.surface)
    .border({ width: 1, color: `${this.theme.colors.border}CC` })
    .borderRadius(14)
    .shadow({
      radius: 10,
      color: 'rgba(0,0,0,0.08)',
      offsetX: 0,
      offsetY: 3
    })
    .transition(TransitionEffect.OPACITY.animation({ duration: 220, curve: Curve.EaseInOut })
      .combine(TransitionEffect.translate({ y: -8 })))
  }

  private getLanguageOptions(): string[] {
    if (this.runLanguageOptions.length > 0) {
      return this.runLanguageOptions;
    }
    return ['auto'];
  }

  private getLanguageLabel(language: string): string {
    if (language === 'auto') {
      return '自动';
    }
    return language.toUpperCase();
  }

  @Builder
  private buildPresetChip(key: string, label: string) {
    Button(label)
      .height(30)
      .padding({ left: 10, right: 10 })
      .fontSize(12)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.runPreset === key ? Color.White : this.theme.colors.text)
      .backgroundColor(this.runPreset === key ? this.theme.colors.primary : this.theme.editor.background)
      .borderRadius(999)
      .border({
        width: 1,
        color: this.runPreset === key ? this.theme.colors.primary : this.theme.colors.border
      })
      .onClick(() => {
        this.onPresetChange?.(key);
      })
  }
}
