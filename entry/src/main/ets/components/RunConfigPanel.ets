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

  private presets: string[] = ['fast', 'standard', 'extended'];
  private presetLabels: string[] = ['快速', '标准', '扩展'];

  build() {
    Column({ space: 16 }) {
      Text('支持多语言远程执行，JavaScript 可切换本地引擎')
        .fontSize(13).fontColor(this.theme.colors.textSecondary).width('100%')
      Row({ space: 12 }) {
        Text('运行语言').fontSize(16).fontColor(this.theme.colors.text)
        Blank()
        Select(this.getLanguageOptions().map((language: string): SelectOption => {
          return { value: this.getLanguageLabel(language) };
        }))
          .selected(this.getLanguageOptions().indexOf(this.runLanguage))
          .value(this.getLanguageLabel(this.runLanguage))
          .onSelect((index: number) => { this.onLanguageChange?.(this.getLanguageOptions()[index]); })
      }.width('100%')
      Row({ space: 12 }) {
        Text('运行预设').fontSize(16).fontColor(this.theme.colors.text)
        Blank()
        Select(this.presetLabels.map((label: string): SelectOption => { return { value: label }; }))
          .selected(this.presets.indexOf(this.runPreset))
          .value(this.getPresetLabel())
          .onSelect((index: number) => { this.onPresetChange?.(this.presets[index]); })
      }.width('100%')
      Column({ space: 8 }) {
        Text('运行参数').fontSize(13).fontColor(this.theme.colors.textSecondary)
        TextInput({ placeholder: '例如：-v "hello world"', text: this.runArgs })
          .fontSize(14).fontColor(this.theme.colors.text).backgroundColor(this.theme.colors.surface)
          .onChange((value: string) => { this.onArgsChange?.(value); })
      }.width('100%').alignItems(HorizontalAlign.Start)
      Row({ space: 12 }) {
        Text('超时（毫秒）').fontSize(16).fontColor(this.theme.colors.text)
        Blank()
        TextInput({ text: `${this.runTimeoutMs}`, placeholder: '15000' })
          .width(120).type(InputType.Number).fontSize(14)
          .fontColor(this.theme.colors.text).backgroundColor(this.theme.colors.surface)
          .onChange((value: string) => { this.onTimeoutChange?.(value); })
      }.width('100%')
      Row({ space: 12 }) {
        Text('JavaScript 强制远程执行').fontSize(15).fontColor(this.theme.colors.text).layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.forceRemoteForJs })
          .selectedColor(this.theme.colors.primary)
          .onChange((isOn: boolean) => { this.onToggleForceRemoteForJs?.(isOn); })
      }.width('100%')
      Column({ space: 8 }) {
        Text('标准输入').fontSize(13).fontColor(this.theme.colors.textSecondary)
        TextArea({ text: this.runStdin, placeholder: 'stdin（可选）' })
          .width('100%').height(120).fontSize(14).fontColor(this.theme.colors.text)
          .backgroundColor(this.theme.colors.surface)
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
