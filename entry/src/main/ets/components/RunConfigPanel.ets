/**
 * 运行配置面板
 * 用于配置执行语言、参数、stdin 和超时
 */
import { Theme, ThemeService } from '../services/ThemeService';
import { neutralPillBackground } from './NativeUIPrimitives';

@Component
export struct RunConfigPanel {
  @Prop theme: Theme = ThemeService.getInstance().getCurrentTheme();
  @Prop runLanguage: string = 'auto';
  @Prop runPreset: string = 'standard';
  @Prop runLanguageOptions: string[] = [];
  @Prop runArgs: string = '';
  @Prop runStdin: string = '';
  @Prop @Watch('syncTimeoutText') runTimeoutMs: number = 15000;
  @State timeoutText: string = '15000';
  private timeoutEdited: boolean = false;

  onLanguageChange?: (language: string) => void;
  onPresetChange?: (preset: string) => void;
  onArgsChange?: (value: string) => void;
  onStdinChange?: (value: string) => void;
  onTimeoutChange?: (value: string) => void;

  private presets: string[] = ['fast', 'standard', 'extended'];
  private presetLabels: string[] = ['快速', '标准', '扩展'];

  aboutToAppear(): void { this.syncTimeoutText(); }
  aboutToDisappear(): void { this.commitTimeout(); }
  private syncTimeoutText(): void { this.timeoutText = `${this.runTimeoutMs}`; this.timeoutEdited = false; }
  private commitTimeout(): void {
    const value = Number(this.timeoutText);
    if (this.timeoutText.trim() && Number.isFinite(value)) {
      const bounded = Math.max(1000, Math.min(60000, Math.round(value)));
      this.timeoutText = `${bounded}`;
      const changed = this.timeoutEdited || bounded !== this.runTimeoutMs;
      this.timeoutEdited = false;
      if (changed) { this.onTimeoutChange?.(this.timeoutText); }
    } else { this.syncTimeoutText(); }
  }

  build() {
    Column({ space: 16 }) {
      Text('内置 JavaScript、TypeScript、Python、Lua 和 SQL（SQLite），插件可添加 C / C++ 等语言。Python 支持随包标准库；SQL 每次使用新的内存数据库；运行文件为临时文件。标准预设采用插件推荐超时，自定义超时按填写值执行。')
        .fontSize(13).fontColor(this.theme.colors.textSecondary).width('100%')
      Row({ space: 12 }) {
        Text('运行语言').fontSize(16).fontColor(this.theme.colors.text)
        Blank()
        Select(this.getLanguageOptions().map((language: string): SelectOption => {
          return { value: this.getLanguageLabel(language) };
        }))
          .selected(this.getLanguageOptions().indexOf(this.runLanguage))
          .value(this.getLanguageLabel(this.runLanguage))
          .fontColor(this.theme.colors.primary)
          .backgroundColor(neutralPillBackground(this.theme))
          .borderRadius(12)
          .onSelect((index: number) => { this.onLanguageChange?.(this.getLanguageOptions()[index]); })
      }.width('100%')
      Row({ space: 12 }) {
        Text('运行预设').fontSize(16).fontColor(this.theme.colors.text)
        Blank()
        Select(this.presetLabels.map((label: string): SelectOption => { return { value: label }; }))
          .selected(this.presets.indexOf(this.runPreset))
          .value(this.getPresetLabel())
          .fontColor(this.theme.colors.primary)
          .backgroundColor(neutralPillBackground(this.theme))
          .borderRadius(12)
          .onSelect((index: number) => { this.onPresetChange?.(this.presets[index]); })
      }.width('100%')
      Column({ space: 8 }) {
        Text('运行参数').fontSize(13).fontColor(this.theme.colors.textSecondary)
        TextInput({ placeholder: '例如：-v "hello world"', text: this.runArgs })
          .fontSize(14).fontColor(this.theme.colors.text)
          .placeholderColor(this.theme.colors.textSecondary)
          .caretColor(this.theme.colors.primary)
          .backgroundColor(this.theme.colors.surface)
          .border({ width: 0.5, color: this.theme.colors.border })
          .borderRadius(10)
          .onChange((value: string) => { this.onArgsChange?.(value); })
      }.width('100%').alignItems(HorizontalAlign.Start)
      Row({ space: 12 }) {
        Text('超时（毫秒）').fontSize(16).fontColor(this.theme.colors.text)
        Blank()
        TextInput({ text: this.timeoutText, placeholder: '15000' })
          .width(120).type(InputType.Number).fontSize(14)
          .fontColor(this.theme.colors.text)
          .placeholderColor(this.theme.colors.textSecondary)
          .caretColor(this.theme.colors.primary)
          .backgroundColor(this.theme.colors.surface)
          .border({ width: 0.5, color: this.theme.colors.border })
          .borderRadius(10)
          .onChange((value: string) => { this.timeoutText = value; this.timeoutEdited = true; })
          .onBlur(() => this.commitTimeout())
          .onSubmit(() => this.commitTimeout())
      }.width('100%')
      Column({ space: 8 }) {
        Text('标准输入').fontSize(13).fontColor(this.theme.colors.textSecondary)
        TextArea({ text: this.runStdin, placeholder: 'stdin（可选）' })
          .width('100%').height(120).fontSize(14).fontColor(this.theme.colors.text)
          .placeholderColor(this.theme.colors.textSecondary)
          .caretColor(this.theme.colors.primary)
          .backgroundColor(this.theme.colors.surface)
          .border({ width: 0.5, color: this.theme.colors.border })
          .borderRadius(10)
          .onChange((value: string) => { this.onStdinChange?.(value); })
      }.width('100%').alignItems(HorizontalAlign.Start)
    }.width('100%').padding(8).alignItems(HorizontalAlign.Start)
  }

  private getLanguageOptions(): string[] {
    return this.runLanguageOptions.length > 0 ? this.runLanguageOptions : ['auto'];
  }

  private getPresetLabel(): string {
    const index = this.presets.indexOf(this.runPreset);
    return index >= 0 ? this.presetLabels[index] : '自定义';
  }

  private getLanguageLabel(language: string): string {
    return language === 'auto' ? '自动' : language.toUpperCase();
  }
}
