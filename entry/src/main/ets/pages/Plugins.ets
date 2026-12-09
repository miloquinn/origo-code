import { common } from '@kit.AbilityKit';
import { picker } from '@kit.CoreFileKit';
import pasteboard from '@ohos.pasteboard';
import { Theme, ThemeService } from '../services/ThemeService';
import { NativePage } from '../components/NativePage';
import { PluginStore, PluginCandidate } from '../services/PluginStore';
import { PluginMarketplaceService } from '../services/PluginMarketplaceService';
import { InstalledPlugin, PluginManifest } from '../core/plugins/PluginProtocol';
import { CatalogPluginEntry, compareVersions, formatPackageBytes } from '../core/plugins/PluginCatalog';
import { FileManagerService, FileItem } from '../services/FileManagerService';
import { GITHUB_REPO_URL, GITHUB_REPO_LABEL, openExternalUrl } from '../common/AppLinks';

@Entry
@Component
struct Plugins {
  @State theme: Theme = ThemeService.getInstance().getCurrentTheme();
  @State plugins: InstalledPlugin[] = [];
  @State candidate: PluginCandidate | undefined = undefined;
  @State busy: boolean = false;
  @State workspacePackages: FileItem[] = [];
  @State message: string = '';

  @State catalogEntries: CatalogPluginEntry[] = [];
  @State catalogLoading: boolean = false;
  @State catalogError: string = '';
  @State catalogFromCache: boolean = false;
  @State marketQuery: string = '';
  @State downloadingId: string = '';
  @State downloadProgress: number = 0;

  private store: PluginStore = PluginStore.getInstance();
  private marketplace: PluginMarketplaceService = PluginMarketplaceService.getInstance();
  private removeTheme?: () => void;
  private removeListener?: () => void;
  private present: boolean = false;
  private scroller: Scroller = new Scroller();

  async aboutToAppear(): Promise<void> {
    this.present = true;
    this.removeTheme = ThemeService.getInstance().onThemeChange((theme: Theme) => { this.theme = theme; });
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      this.store.init(context);
      const files = FileManagerService.getInstance();
      if (!files.getCodesDir()) { await files.init(context); }
      this.workspacePackages = files.listFiles().filter((file: FileItem) =>
        !file.isDirectory && file.name.endsWith('.origo-plugin'));
      this.plugins = this.store.list();
      this.removeListener = this.store.subscribe(() => { this.plugins = this.store.list(); });
      this.loadCatalog(false);
    } catch (error) { this.message = String(error); }
  }

  aboutToDisappear(): void {
    this.present = false;
    this.removeTheme?.();
    this.removeListener?.();
    if (this.candidate) { this.store.discard(this.candidate); }
  }

  private async loadCatalog(forceRefresh: boolean): Promise<void> {
    if (this.catalogLoading) { return; }
    this.catalogLoading = true;
    this.catalogError = '';
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const result = await this.marketplace.fetchCatalog(context, forceRefresh);
      if (!this.present) { return; }
      this.catalogEntries = result.catalog.plugins;
      this.catalogFromCache = result.fromCache;
    } catch (error) {
      if (!this.present) { return; }
      this.catalogError = error instanceof Error ? error.message : String(error);
    } finally {
      if (this.present) { this.catalogLoading = false; }
    }
  }

  private async downloadAndPrepare(entry: CatalogPluginEntry): Promise<void> {
    if (this.busy || this.downloadingId) { return; }
    this.busy = true;
    this.downloadingId = entry.id;
    this.downloadProgress = 0;
    this.message = `正在下载 ${entry.name} (${formatPackageBytes(entry.bytes)})…`;
    if (this.candidate) { this.store.discard(this.candidate); this.candidate = undefined; }
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const filePath = await this.marketplace.downloadPlugin(context, entry, (received: number, total: number) => {
        if (!this.present) { return; }
        this.downloadProgress = total > 0 ? Math.min(100, Math.round((received * 100) / total)) : 0;
      });
      if (!this.present) { return; }
      this.downloadingId = '';
      this.downloadProgress = 0;
      this.busy = false;
      await this.preparePackage(filePath);
    } catch (error) {
      if (this.present) {
        this.message = error instanceof Error ? error.message : String(error);
      }
    } finally {
      if (this.present) {
        this.downloadingId = '';
        this.downloadProgress = 0;
        this.busy = false;
      }
    }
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
      setTimeout(() => { this.scroller.scrollEdge(Edge.Top); }, 50);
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

  private installedPluginFor(id: string): InstalledPlugin | undefined {
    return this.plugins.find((item: InstalledPlugin) => item.manifest.id === id);
  }

  private marketActionLabel(entry: CatalogPluginEntry): string {
    if (this.downloadingId === entry.id) { return `下载中 ${this.downloadProgress}%`; }
    const installed = this.installedPluginFor(entry.id);
    if (!installed) { return '获取'; }
    return compareVersions(entry.version, installed.manifest.version) > 0 ? '更新' : '重装';
  }

  private marketStatusText(entry: CatalogPluginEntry): string {
    const installed = this.installedPluginFor(entry.id);
    if (!installed) { return `${entry.category} · ${formatPackageBytes(entry.bytes)}`; }
    const cmp = compareVersions(entry.version, installed.manifest.version);
    if (cmp > 0) { return `已安装 v${installed.manifest.version} · 可更新`; }
    return `已安装 v${installed.manifest.version}`;
  }

  private filteredCatalog(): CatalogPluginEntry[] {
    const query = this.marketQuery.trim().toLowerCase();
    if (!query) { return this.catalogEntries; }
    return this.catalogEntries.filter((entry: CatalogPluginEntry) =>
      entry.name.toLowerCase().includes(query) ||
      entry.id.toLowerCase().includes(query) ||
      entry.description.toLowerCase().includes(query) ||
      entry.category.toLowerCase().includes(query)
    );
  }

  private capabilities(manifest: PluginManifest): string {
    return manifest.capabilities.map((capability) => PluginStore.capabilityLabel(capability)).join(' · ') || '无宿主权限';
  }

  private catalogCapabilities(entry: CatalogPluginEntry): string {
    return entry.capabilities.map((capability) => PluginStore.capabilityLabel(capability)).join(' · ') || '无宿主权限';
  }

  private operations(manifest: PluginManifest): string {
    return manifest.contributes.runners.map((runner) =>
      runner.languages.join('、') + '：' + runner.operations.map((operation: string) => operation === 'build' ? '编译/打包' : '运行').join('、')).join('\n');
  }

  private openGitHub(): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    openExternalUrl(context, GITHUB_REPO_URL).then((ok: boolean) => {
      if (!ok) { this.copyGitHubUrl(); }
    });
  }

  private copyGitHubUrl(): void {
    try {
      const pasteboardInstance = pasteboard.getSystemPasteboard();
      const pasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, GITHUB_REPO_URL);
      pasteboardInstance.setData(pasteData).then(() => {
        this.getUIContext().getPromptAction().showToast({ message: 'GitHub 地址已复制' });
      }).catch(() => {});
    } catch (_) {}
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
        Text('从在线插件市场一键获取，或选择本地 .origo-plugin 文件导入，为编辑器扩展语言、命令与本地编译能力。')
          .fontSize(14).fontColor(this.theme.colors.textSecondary).width('100%')

        if (this.message) {
          Text(this.message).id('plugins-message').fontSize(14).fontColor(this.theme.colors.primary).width('100%')
        }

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

        // 在线插件市场
        Row({ space: 8 }) {
          Text('在线插件市场').fontSize(16).fontWeight(FontWeight.Medium).fontColor(this.theme.colors.text)
          if (this.catalogFromCache && this.catalogEntries.length > 0) {
            Text('已缓存').fontSize(12).fontColor(this.theme.colors.textSecondary)
          }
          Blank()
          Button(this.catalogLoading ? '刷新中…' : '刷新')
            .id('marketplace-refresh')
            .height(32)
            .fontSize(12)
            .enabled(!this.catalogLoading)
            .onClick(() => this.loadCatalog(true))
        }.width('100%')

        Search({ value: this.marketQuery, placeholder: '搜索插件名称、能力或语言' })
          .height(40)
          .fontColor(this.theme.colors.text)
          .placeholderColor(this.theme.colors.textSecondary)
          .backgroundColor(this.theme.colors.surface)
          .onChange((value: string) => { this.marketQuery = value; })

        if (this.catalogLoading && this.catalogEntries.length === 0) {
          Row({ space: 10 }) {
            LoadingProgress().width(20).height(20)
            Text('正在获取开源插件目录…').fontSize(13).fontColor(this.theme.colors.textSecondary)
          }.width('100%').padding(12)
        } else if (this.catalogError && this.catalogEntries.length === 0) {
          Column({ space: 8 }) {
            Text('在线目录加载失败：' + this.catalogError)
              .fontSize(13).fontColor(this.theme.colors.textSecondary).width('100%')
            Text('仍可通过下方“从本地导入”安装 .origo-plugin 插件包。')
              .fontSize(12).fontColor(this.theme.colors.textSecondary).width('100%')
          }.width('100%').padding(14).backgroundColor(this.theme.colors.surface).borderRadius(12)
        } else if (this.filteredCatalog().length === 0) {
          Text('没有匹配的在线插件').fontSize(13).fontColor(this.theme.colors.textSecondary).width('100%')
        } else {
          ForEach(this.filteredCatalog(), (entry: CatalogPluginEntry) => {
            Column({ space: 8 }) {
              Row({ space: 8 }) {
                Column({ space: 2 }) {
                  Text(entry.name).fontSize(17).fontWeight(FontWeight.Medium).fontColor(this.theme.colors.text)
                  Text(`${entry.publisher} · v${entry.version}`).fontSize(12).fontColor(this.theme.colors.textSecondary)
                }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                Button(this.marketActionLabel(entry))
                  .id('market-install-' + entry.id)
                  .height(34)
                  .fontSize(13)
                  .enabled(!this.busy && !this.downloadingId)
                  .onClick(() => this.downloadAndPrepare(entry))
              }.width('100%')

              Text(entry.description).fontSize(13).fontColor(this.theme.colors.text).width('100%')
              Text(`${this.marketStatusText(entry)} · ${this.catalogCapabilities(entry)}`)
                .fontSize(12).fontColor(this.theme.colors.textSecondary).width('100%')

              if (this.downloadingId === entry.id) {
                Progress({ value: this.downloadProgress, total: 100, type: ProgressType.Linear })
                  .width('100%').height(4).color(this.theme.colors.primary)
              }
            }.width('100%').alignItems(HorizontalAlign.Start).padding(16)
              .backgroundColor(this.theme.colors.surface).borderRadius(12)
          }, (entry: CatalogPluginEntry) => entry.id + ':' + entry.version)
        }

        // 已安装
        Text('已安装').fontSize(16).fontWeight(FontWeight.Medium).fontColor(this.theme.colors.text).width('100%')
        if (!this.plugins.length) {
          Text('还没有安装插件。从上方在线市场获取，或导入本地插件包；安装后命令出现在“更多 → 扩展命令”。')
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

        // 本地导入与工作区插件包
        Text('本地导入').fontSize(16).fontWeight(FontWeight.Medium).fontColor(this.theme.colors.text).width('100%')
        Button(this.busy && !this.downloadingId ? '正在校验…' : '从本地导入').id('plugins-import').width('100%')
          .enabled(!this.busy).onClick(() => this.selectPackage())
        if (this.workspacePackages.length) {
          Column({ space: 8 }) {
            Text('工作区中的插件包').fontSize(14).fontColor(this.theme.colors.textSecondary)
            ForEach(this.workspacePackages, (file: FileItem) => {
              Button(file.name).id('plugin-package-' + file.name).enabled(!this.busy)
                .onClick(() => this.preparePackage(file.path))
            }, (file: FileItem) => file.path)
          }.width('100%').alignItems(HorizontalAlign.Start)
        }

        // 开源社区
        Column({ space: 8 }) {
          Text('开源插件与源码').fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.theme.colors.text)
          Text(`插件目录由 ${GITHUB_REPO_LABEL} 开源仓库托管，所有安装包下载后均经 SHA-256 与权限核验。`)
            .fontSize(12).fontColor(this.theme.colors.textSecondary)
          Row({ space: 10 }) {
            Button('访问 GitHub 仓库').height(34).fontSize(12).onClick(() => this.openGitHub())
            Button('复制仓库地址').height(34).fontSize(12)
              .fontColor(this.theme.colors.text).backgroundColor(this.theme.colors.background)
              .onClick(() => this.copyGitHubUrl())
          }
        }.width('100%').alignItems(HorizontalAlign.Start).padding(16)
          .backgroundColor(this.theme.colors.surface).borderRadius(12)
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
