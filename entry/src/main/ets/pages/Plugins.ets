import { common } from '@kit.AbilityKit';
import { picker } from '@kit.CoreFileKit';
import { Theme, ThemeService } from '../services/ThemeService';
import { NativePage } from '../components/NativePage';
import { PluginStore, PluginCandidate } from '../services/PluginStore';
import { InstalledPlugin, PluginManifest } from '../core/plugins/PluginProtocol';
import { FileManagerService, FileItem } from '../services/FileManagerService';

@Entry
@Component
struct Plugins {
  @State theme: Theme = ThemeService.getInstance().getCurrentTheme();
  @State plugins: InstalledPlugin[] = [];
  @State candidate: PluginCandidate | undefined = undefined;
  @State busy: boolean = false;
  @State workspacePackages: FileItem[] = [];
  @State message: string = '';
  private store: PluginStore = PluginStore.getInstance();
  private removeTheme?: () => void;
  private removeListener?: () => void;
  private present: boolean = false;
  private scroller: Scroller = new Scroller();

  async aboutToAppear(): Promise<void> {
    this.present = true;
    // Use the same theme subscription as the native workspace.
    this.removeTheme = ThemeService.getInstance().onThemeChange((theme: Theme) => { this.theme = theme; });
    try {
      this.store.init(this.getUIContext().getHostContext() as common.UIAbilityContext);
      const files = FileManagerService.getInstance();
      if (!files.getCodesDir()) { await files.init(this.getUIContext().getHostContext() as common.UIAbilityContext); }
      this.workspacePackages = files.listFiles().filter((file: FileItem) =>
        !file.isDirectory && file.name.endsWith('.origo-plugin'));
      this.plugins = this.store.list();
      this.removeListener = this.store.subscribe(() => { this.plugins = this.store.list(); });
    } catch (error) { this.message = String(error); }
  }
  aboutToDisappear(): void {
    this.present = false;
    this.removeTheme?.();
    this.removeListener?.();
    if (this.candidate) { this.store.discard(this.candidate); }
  }
  private async selectPackage(): Promise<void> {
    if (this.busy) { return; }
    this.busy = true;
    this.message = '';
    if (this.candidate) { this.store.discard(this.candidate); this.candidate = undefined; }
    try {
      const view = new picker.DocumentViewPicker(this.getUIContext().getHostContext() as common.UIAbilityContext);
      const files = await view.select({ maxSelectNumber: 1 });
      if (!files.length) { return; }
      await this.preparePackage(files[0]);
    } catch (error) { this.message = String(error); }
    finally { this.busy = false; }
  }
  private async preparePackage(uri: string): Promise<void> {
    this.busy = true;
    if (this.candidate) { this.store.discard(this.candidate); this.candidate = undefined; }
    try {
      this.message = '正在读取插件包并核对文件…';
      const candidate = await this.store.prepare(uri);
      if (!this.present) { this.store.discard(candidate); return; }
      this.candidate = candidate;
      this.message = '';
    } catch (error) { this.message = String(error); }
    finally { this.busy = false; }
  }
  private install(): void {
    if (!this.candidate || this.busy) { return; }
    try {
      const name = this.candidate.manifest.name;
      this.store.install(this.candidate);
      this.candidate = undefined;
      this.message = name + ' 已安装';
    } catch (error) { this.message = String(error); }
  }
  private toggle(plugin: InstalledPlugin): void {
    try { this.store.setEnabled(plugin.manifest.id, !plugin.enabled); this.message = ''; }
    catch (error) { this.message = String(error); }
  }
  private remove(plugin: InstalledPlugin): void {
    this.getUIContext().showAlertDialog({
      title: '卸载 ' + plugin.manifest.name,
      message: '将移除插件和它提供的命令、语言与运行器。',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: { value: '卸载', action: () => {
        try { this.store.uninstall(plugin.manifest.id); this.message = '插件已卸载'; }
        catch (error) { this.message = String(error); }
      } }
    });
  }
  private capabilities(manifest: PluginManifest): string {
    return manifest.capabilities.map((capability) => PluginStore.capabilityLabel(capability)).join(' · ') || '无宿主权限';
  }
  private operations(manifest: PluginManifest): string {
    return manifest.contributes.runners.map((runner) =>
      runner.languages.join('、') + '：' + runner.operations.map((operation: string) => operation === 'build' ? '编译/打包' : '运行').join('、')).join('\n');
  }
  @Builder
  manifestDetails(manifest: PluginManifest) {
    Text(manifest.name).fontSize(18).fontWeight(FontWeight.Medium).fontColor(this.theme.colors.text)
    Text(manifest.publisher + ' · ' + manifest.version).fontSize(13).fontColor(this.theme.colors.textSecondary)
    Text(manifest.id).fontSize(12).fontColor(this.theme.colors.textSecondary)
    if (manifest.description) { Text(manifest.description).fontSize(14).fontColor(this.theme.colors.text) }
    Text(this.capabilities(manifest)).fontSize(13).fontColor(this.theme.colors.textSecondary)
    if (manifest.contributes.runners.length) { Text(this.operations(manifest)).fontSize(13).fontColor(this.theme.colors.text) }
  }
  @Builder
  content() {
    Scroll(this.scroller) {
      Column({ space: 16 }) {
        Text('安装插件，为编辑器添加语言、命令和本地编译能力。选择 .origo-plugin 文件即可导入。')
          .fontSize(14).fontColor(this.theme.colors.textSecondary).width('100%')
        Button(this.busy ? '正在校验…' : '从本地导入').id('plugins-import').width('100%').enabled(!this.busy)
          .onClick(() => this.selectPackage())
        if (this.workspacePackages.length) {
          Column({ space: 8 }) {
            Text('工作区中的插件包').fontSize(14).fontColor(this.theme.colors.textSecondary)
            ForEach(this.workspacePackages, (file: FileItem) => {
              Button(file.name).id('plugin-package-' + file.name).enabled(!this.busy)
                .onClick(() => this.preparePackage(file.path))
            }, (file: FileItem) => file.path)
          }.width('100%').alignItems(HorizontalAlign.Start)
        }
        if (this.message) { Text(this.message).id('plugins-message').fontSize(14).fontColor(this.theme.colors.text).width('100%') }
        if (this.candidate) {
          Column({ space: 10 }) {
            Text('安装前确认').fontSize(14).fontColor(this.theme.colors.primary)
            this.manifestDetails(this.candidate.manifest)
            Text('请确认文件来源可信。插件在独立环境中运行，只能通过声明的接口使用当前文档；发布者名称由插件作者填写。')
              .fontSize(13).fontColor(this.theme.colors.textSecondary)
            Row({ space: 12 }) {
              Button('取消').onClick(() => {
                if (this.candidate) { this.store.discard(this.candidate); this.candidate = undefined; }
              })
              Button(this.plugins.some((plugin: InstalledPlugin) =>
                plugin.manifest.id === this.candidate?.manifest.id) ? '替换并安装' : '安装插件')
                .id('plugins-install').onClick(() => this.install())
            }
          }.width('100%').alignItems(HorizontalAlign.Start).padding(16)
            .backgroundColor(this.theme.colors.surface).borderRadius(12)
        }
        Text('已安装').fontSize(16).fontWeight(FontWeight.Medium).fontColor(this.theme.colors.text).width('100%')
        if (!this.plugins.length) {
          Text('还没有安装插件。导入后，命令会出现在“更多 → 扩展命令”，语言运行器会接入“运行”和“构建 / 打包”。')
            .fontSize(14).fontColor(this.theme.colors.textSecondary).width('100%')
        }
        ForEach(this.plugins, (plugin: InstalledPlugin) => {
          Column({ space: 10 }) {
            this.manifestDetails(plugin.manifest)
            Row({ space: 12 }) {
              Text(plugin.enabled ? '已启用' : '已停用').fontSize(13).fontColor(this.theme.colors.textSecondary).layoutWeight(1)
              Button(plugin.enabled ? '停用' : '启用').id('plugin-toggle-' + plugin.manifest.id).onClick(() => this.toggle(plugin))
              Button('卸载').id('plugin-remove-' + plugin.manifest.id).onClick(() => this.remove(plugin))
            }.width('100%')
          }.width('100%').alignItems(HorizontalAlign.Start).padding(16)
            .backgroundColor(this.theme.colors.surface).borderRadius(12)
        }, (plugin: InstalledPlugin) => plugin.manifest.id + ':' + plugin.revision + ':' + plugin.enabled)
      }.width('100%').constraintSize({ maxWidth: 760 }).alignItems(HorizontalAlign.Start)
        .padding({ left: 20, right: 20, top: 16, bottom: 40 })
    }.width('100%').height('100%').scrollBar(BarState.Auto)
  }
  build() {
    Stack() {
      NativePage({ title: '插件管理', theme: this.theme, scrollControllers: () => [this.scroller],
        content: () => { this.content(); } })
    }.width('100%').height('100%')
  }
}
