import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { NativePage } from '../components/NativePage';
import { Theme, ThemeService } from '../services/ThemeService';
import { PluginArtifactsService, BuildArtifact } from '../services/PluginArtifactsService';

@Entry
@Component
struct BuildArtifacts {
  @State theme: Theme = ThemeService.getInstance().getCurrentTheme();
  @State artifacts: BuildArtifact[] = [];
  @State busy: boolean = false;
  @State message: string = '';
  private removeTheme?: () => void;
  private scroller: Scroller = new Scroller();
  aboutToAppear(): void {
    this.removeTheme = ThemeService.getInstance().onThemeChange((theme: Theme) => { this.theme = theme; });
    const service = PluginArtifactsService.getInstance();
    service.init(this.getUIContext().getHostContext() as common.UIAbilityContext);
    this.artifacts = service.list();
  }
  aboutToDisappear(): void { this.removeTheme?.(); }
  private async exportArtifact(artifact: BuildArtifact): Promise<void> {
    if (this.busy) { return; }
    this.busy = true;
    this.message = '';
    try {
      const view = new picker.DocumentViewPicker(this.getUIContext().getHostContext() as common.UIAbilityContext);
      const destinations = await view.save({ newFileNames: [artifact.name] });
      if (!destinations.length) { return; }
      const source = fileIo.openSync(artifact.path, fileIo.OpenMode.READ_ONLY);
      try {
        const destination = fileIo.openSync(destinations[0], fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
        try { await fileIo.copyFile(source.fd, destination.fd); }
        finally { fileIo.closeSync(destination); }
      } finally { fileIo.closeSync(source); }
      this.message = artifact.name + ' 已导出';
    } catch (error) { this.message = String(error); }
    finally { this.busy = false; }
  }
  @Builder
  content() {
    Scroll(this.scroller) {
      Column({ space: 16 }) {
        Text('保留最近一次成功生成的文件。导出到系统文件夹后，可继续使用或分享。')
          .fontSize(14).fontColor(this.theme.colors.textSecondary).width('100%')
        if (this.message) { Text(this.message).fontSize(14).fontColor(this.theme.colors.text) }
        if (!this.artifacts.length) {
          Text('尚无编译产物。安装编译插件后，在编辑器选择“更多 → 构建 / 打包”。')
            .fontSize(14).fontColor(this.theme.colors.textSecondary).width('100%')
        }
        ForEach(this.artifacts, (artifact: BuildArtifact) => {
          Column({ space: 10 }) {
            Text(artifact.name).fontSize(18).fontWeight(FontWeight.Medium).fontColor(this.theme.colors.text)
            Text(artifact.plugin + ' · ' + artifact.bytes + ' 字节').fontSize(13).fontColor(this.theme.colors.textSecondary)
            Button('导出文件').id('artifact-export-' + artifact.name).enabled(!this.busy).onClick(() => this.exportArtifact(artifact))
          }.width('100%').alignItems(HorizontalAlign.Start).padding(16)
            .backgroundColor(this.theme.colors.surface).borderRadius(12)
        }, (artifact: BuildArtifact) => artifact.path)
      }.width('100%').constraintSize({ maxWidth: 760 }).alignItems(HorizontalAlign.Start)
        .padding({ left: 20, right: 20, top: 16, bottom: 40 })
    }.width('100%').height('100%')
  }
  build() {
    Stack() {
      NativePage({ title: '编译产物', theme: this.theme, scrollControllers: () => [this.scroller],
        content: () => { this.content(); } })
    }.width('100%').height('100%')
  }
}
