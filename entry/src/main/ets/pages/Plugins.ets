import { common } from '@kit.AbilityKit';
import { picker } from '@kit.CoreFileKit';
import pasteboard from '@ohos.pasteboard';
import { Theme, ThemeService } from '../services/ThemeService';
import { NativeScrollPage, nativeBottomInset } from '../components/NativePage';
import {
  NativeActionButton, NativeGroupedCard, NativeListDivider, NativeSectionHeader,
  NativeSegmentedControl, isLightTheme, neutralPillBackground
} from '../components/NativeUIPrimitives';
import { PluginStore, PluginCandidate, WorkspaceDevPlugin } from '../services/PluginStore';
import { PluginMarketplaceService } from '../services/PluginMarketplaceService';
import {
  InstalledPlugin, PluginManifest, PluginSettingField, PluginSettingsValues, PluginSettingValue
} from '../core/plugins/PluginProtocol';
import { CatalogPluginEntry, compareVersions, formatPackageBytes } from '../core/plugins/PluginCatalog';
import { FileManagerService, FileItem } from '../services/FileManagerService';
import { GITHUB_REPO_URL, GITHUB_REPO_LABEL, openExternalUrl } from '../common/AppLinks';

const MARKET_CATEGORIES: string[] = ['全部', '效率工具', '编译器 / 语言', '开发示例'];

@Entry
@Component
struct Plugins {
  @State theme: Theme = ThemeService.getInstance().getCurrentTheme();
  @State activeTab: number = 0;
  @State plugins: InstalledPlugin[] = [];
  @State candidate: PluginCandidate | undefined = undefined;
  @State busy: boolean = false;
  @State workspacePackages: FileItem[] = [];
  @State devPlugins: WorkspaceDevPlugin[] = [];
  @State message: string = '';

  @State catalogEntries: CatalogPluginEntry[] = [];
  @State catalogLoading: boolean = false;
  @State catalogError: string = '';
  @State catalogFromCache: boolean = false;
  @State marketQuery: string = '';
  @State marketCategory: string = '全部';
  @State downloadingId: string = '';
  @State downloadProgress: number = 0;

  @State showGitHubSheet: boolean = false;
  @State githubRepoInput: string = '';
  @State githubInstalling: boolean = false;
  @State settingsPlugin: InstalledPlugin | undefined = undefined;
  @State settingsDraft: PluginSettingsValues = {};
  @StorageProp('bottomRectHeight') bottomRectHeight: number = 0;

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
      this.scanDevPlugins(false);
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

  private switchTab(index: number): void {
    this.activeTab = index;
    setTimeout(() => { this.scroller.scrollEdge(Edge.Top); }, 20);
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

  private async checkAllUpdates(): Promise<void> {
    if (this.catalogLoading) { return; }
    await this.loadCatalog(true);
    if (!this.present || this.catalogError) { return; }
    let updatable = 0;
    this.catalogEntries.forEach((entry: CatalogPluginEntry) => {
      const installed = this.installedPluginFor(entry.id);
      if (installed && compareVersions(entry.version, installed.manifest.version) > 0) {
        updatable++;
      }
    });
    this.message = updatable > 0 ? `发现 ${updatable} 个插件可更新，请切换到“插件市场”查看` : '当前已安装插件均为最新版本';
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

  private async installFromGitHub(): Promise<void> {
    if (this.busy || this.githubInstalling) { return; }
    const input = this.githubRepoInput.trim();
    if (!input) {
      this.message = '请输入 GitHub 仓库（例如 owner/repo）';
      return;
    }
    this.busy = true;
    this.githubInstalling = true;
    this.downloadProgress = 0;
    this.message = `正在从 ${input} 获取最新发布包…`;
    if (this.candidate) { this.store.discard(this.candidate); this.candidate = undefined; }
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const filePath = await this.marketplace.downloadFromGitHubRepo(context, input, (received: number, total: number) => {
        if (!this.present || total <= 0) { return; }
        this.downloadProgress = Math.min(100, Math.round((received * 100) / total));
      });
      if (!this.present) { return; }
      this.showGitHubSheet = false;
      this.busy = false;
      this.githubInstalling = false;
      await this.preparePackage(filePath);
    } catch (error) {
      if (this.present) {
        this.message = error instanceof Error ? error.message : String(error);
      }
    } finally {
      if (this.present) {
        this.busy = false;
        this.githubInstalling = false;
        this.downloadProgress = 0;
      }
    }
  }

  private scanDevPlugins(announce: boolean): void {
    const files = FileManagerService.getInstance();
    const workspaceDir = files.getCodesDir();
    this.devPlugins = this.store.scanWorkspaceDevPlugins(workspaceDir);
    this.workspacePackages = files.listFiles().filter((file: FileItem) =>
      !file.isDirectory && file.name.endsWith('.origo-plugin'));
    if (announce) {
      this.message = this.devPlugins.length > 0
        ? `在 .origo/plugins 发现 ${this.devPlugins.length} 个开发插件`
        : '工作区 .origo/plugins 目录下未发现插件';
    }
  }

  private async reloadDevPlugin(dev: WorkspaceDevPlugin): Promise<void> {
    if (this.busy) { return; }
    this.busy = true;
    this.message = `正在热重载 ${dev.name}…`;
    try {
      const installed = await this.store.installFromDirectory(dev.dirPath);
      if (!this.present) { return; }
      this.message = `${installed.manifest.name} 已热重载 (v${installed.manifest.version})`;
    } catch (error) {
      if (this.present) {
        this.message = error instanceof Error ? error.message : String(error);
      }
    } finally {
      if (this.present) { this.busy = false; }
    }
  }

  private openPluginSettings(plugin: InstalledPlugin): void {
    this.settingsDraft = this.store.getPluginSettings(plugin.manifest.id);
    this.settingsPlugin = plugin;
  }

  private updateSettingDraft(key: string, value: PluginSettingValue): void {
    const plugin = this.settingsPlugin;
    if (!plugin || !plugin.manifest.settings) { return; }
    const next: PluginSettingsValues = {};
    plugin.manifest.settings.forEach((field: PluginSettingField) => {
      const current = this.settingsDraft[field.key];
      next[field.key] = current !== undefined ? current : field.default;
    });
    next[key] = value;
    this.settingsDraft = next;
  }

  private savePluginSettings(): void {
    const plugin = this.settingsPlugin;
    if (!plugin) { return; }
    try {
      this.store.savePluginSettings(plugin.manifest.id, this.settingsDraft);
      this.settingsPlugin = undefined;
      this.message = `${plugin.manifest.name} 设置已保存`;
    } catch (error) {
      this.message = error instanceof Error ? error.message : String(error);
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
      this.message = '正在核验插件包与权限…';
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

  private discardCandidate(): void {
    if (this.candidate) {
      this.store.discard(this.candidate);
      this.candidate = undefined;
    }
  }

  private setEnabled(plugin: InstalledPlugin, enabled: boolean): void {
    if (plugin.enabled === enabled) { return; }
    try {
      this.store.setEnabled(plugin.manifest.id, enabled);
      this.message = '';
    } catch (error) { this.message = String(error); }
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

  private enabledPluginCount(): number {
    return this.plugins.filter((item: InstalledPlugin) => item.enabled).length;
  }

  private hasMarketUpdate(entry: CatalogPluginEntry): boolean {
    const installed = this.installedPluginFor(entry.id);
    return !!installed && compareVersions(entry.version, installed.manifest.version) > 0;
  }

  private marketActionLabel(entry: CatalogPluginEntry): string {
    if (this.downloadingId === entry.id) { return `${this.downloadProgress}%`; }
    const installed = this.installedPluginFor(entry.id);
    if (!installed) { return '获取'; }
    return compareVersions(entry.version, installed.manifest.version) > 0 ? '更新' : '重装';
  }

  private filteredCatalog(): CatalogPluginEntry[] {
    const query = this.marketQuery.trim().toLowerCase();
    return this.catalogEntries.filter((entry: CatalogPluginEntry) => {
      if (this.marketCategory !== '全部' && entry.category !== this.marketCategory) {
        return false;
      }
      if (!query) { return true; }
      return entry.name.toLowerCase().includes(query) ||
        entry.id.toLowerCase().includes(query) ||
        entry.description.toLowerCase().includes(query) ||
        entry.category.toLowerCase().includes(query);
    });
  }

  private capabilities(manifest: PluginManifest): string {
    return manifest.capabilities.map((capability) => PluginStore.capabilityLabel(capability)).join(' · ') || '无宿主权限';
  }

  private operations(manifest: PluginManifest): string {
    return manifest.contributes.runners.map((runner) =>
      runner.languages.join('、') + '：' + runner.operations.map((operation: string) =>
        operation === 'build' ? '编译/打包' : '运行').join('、')).join('\n');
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
  checkUpdatesTrailing() {
    NativeActionButton({
      label: this.catalogLoading ? '检查中…' : '检查更新',
      role: 'secondary',
      theme: this.theme,
      buttonEnabled: !this.catalogLoading && !this.busy,
      onTap: () => { this.checkAllUpdates(); }
    }).id('marketplace-check-updates')
  }

  @Builder
  refreshMarketTrailing() {
    NativeActionButton({
      label: this.catalogLoading ? '刷新中…' : '刷新',
      role: 'secondary',
      theme: this.theme,
      buttonEnabled: !this.catalogLoading,
      onTap: () => { this.loadCatalog(true); }
    }).id('marketplace-refresh')
  }

  @Builder
  scanDevTrailing() {
    NativeActionButton({
      label: '扫描',
      role: 'secondary',
      theme: this.theme,
      buttonEnabled: !this.busy,
      onTap: () => { this.scanDevPlugins(true); }
    }).id('plugin-dev-scan')
  }

  @Builder
  emptyInstalledContent() {
    Column({ space: 12 }) {
      Text('还没有安装插件').fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.theme.colors.text)
      Text('从插件市场浏览安装，或在“开发与导入”中加载本地包与工作区热重载。')
        .fontSize(13).fontColor(this.theme.colors.textSecondary).textAlign(TextAlign.Center)
      NativeActionButton({
        label: '去插件市场',
        role: 'primary',
        theme: this.theme,
        onTap: () => { this.switchTab(1); }
      })
    }.width('100%').padding({ left: 20, right: 20, top: 28, bottom: 28 }).alignItems(HorizontalAlign.Center)
  }

  @Builder
  installedListContent() {
    ForEach(this.plugins, (plugin: InstalledPlugin, index: number) => {
      Column() {
        if (index > 0) { NativeListDivider({ theme: this.theme }) }
        Column({ space: 10 }) {
          Row({ space: 12 }) {
            Column({ space: 3 }) {
              Row({ space: 6 }) {
                Text(plugin.manifest.name)
                  .fontSize(16).fontWeight(FontWeight.Medium).fontColor(this.theme.colors.text)
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
                Text(`v${plugin.manifest.version}`)
                  .fontSize(12).fontColor(this.theme.colors.textSecondary)
              }
              Text(plugin.manifest.publisher)
                .fontSize(12).fontColor(this.theme.colors.textSecondary)
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)

            Toggle({ type: ToggleType.Switch, isOn: plugin.enabled })
              .id('plugin-toggle-' + plugin.manifest.id)
              .selectedColor(this.theme.colors.primary)
              .onChange((isOn: boolean) => this.setEnabled(plugin, isOn))
          }.width('100%').alignItems(VerticalAlign.Center)

          if (plugin.manifest.description) {
            Text(plugin.manifest.description)
              .fontSize(13).fontColor(this.theme.colors.textSecondary)
              .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
          }

          Row({ space: 8 }) {
            Text(this.capabilities(plugin.manifest))
              .fontSize(12).fontColor(this.theme.colors.textSecondary)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
            if ((plugin.manifest.settings?.length ?? 0) > 0) {
              NativeActionButton({
                label: '设置',
                role: 'secondary',
                theme: this.theme,
                onTap: () => { this.openPluginSettings(plugin); }
              }).id('plugin-settings-' + plugin.manifest.id)
            }
            NativeActionButton({
              label: '卸载',
              role: 'destructive',
              theme: this.theme,
              onTap: () => { this.remove(plugin); }
            }).id('plugin-remove-' + plugin.manifest.id)
          }.width('100%').alignItems(VerticalAlign.Center)
        }.width('100%').padding(16)
      }.width('100%')
    }, (plugin: InstalledPlugin) => plugin.manifest.id + ':' + plugin.revision + ':' + plugin.enabled)
  }

  @Builder
  installedTab() {
    Column({ space: 12 }) {
      NativeSectionHeader({
        title: `已启用 ${this.enabledPluginCount()} / 共 ${this.plugins.length} 个`,
        theme: this.theme,
        trailing: () => { this.checkUpdatesTrailing(); }
      })

      if (this.plugins.length === 0) {
        NativeGroupedCard({ theme: this.theme, content: () => { this.emptyInstalledContent(); } })
      } else {
        NativeGroupedCard({ theme: this.theme, content: () => { this.installedListContent(); } })
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  marketLoadingContent() {
    Row({ space: 10 }) {
      LoadingProgress().width(20).height(20)
      Text('正在获取开源插件目录…').fontSize(13).fontColor(this.theme.colors.textSecondary)
    }.width('100%').padding(20)
  }

  @Builder
  marketErrorContent() {
    Column({ space: 6 }) {
      Text('在线目录加载失败：' + this.catalogError)
        .fontSize(13).fontColor(this.theme.colors.text)
      Text('可点击“刷新”重试，或切换到“开发与导入”安装本地 .origo-plugin。')
        .fontSize(12).fontColor(this.theme.colors.textSecondary)
    }.width('100%').padding(16).alignItems(HorizontalAlign.Start)
  }

  @Builder
  marketEmptyContent() {
    Text('没有匹配的在线插件')
      .fontSize(13).fontColor(this.theme.colors.textSecondary).padding(20)
  }

  @Builder
  marketListContent() {
    ForEach(this.filteredCatalog(), (entry: CatalogPluginEntry, index: number) => {
      Column() {
        if (index > 0) { NativeListDivider({ theme: this.theme }) }
        Column({ space: 8 }) {
          Row({ space: 12 }) {
            Column({ space: 3 }) {
              Text(entry.name)
                .fontSize(16).fontWeight(FontWeight.Medium).fontColor(this.theme.colors.text)
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(`${formatPackageBytes(entry.bytes)} · v${entry.version} · ${entry.publisher}`)
                .fontSize(12).fontColor(this.theme.colors.textSecondary)
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)

            NativeActionButton({
              label: this.marketActionLabel(entry),
              role: (!this.installedPluginFor(entry.id) || this.hasMarketUpdate(entry)) ? 'primary' : 'secondary',
              theme: this.theme,
              buttonEnabled: !this.busy && !this.downloadingId,
              onTap: () => { this.downloadAndPrepare(entry); }
            }).id('market-install-' + entry.id)
          }.width('100%').alignItems(VerticalAlign.Center)

          Text(entry.description)
            .fontSize(13).fontColor(this.theme.colors.textSecondary)
            .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')

          if (this.downloadingId === entry.id) {
            Progress({ value: this.downloadProgress, total: 100, type: ProgressType.Linear })
              .width('100%').height(3).color(this.theme.colors.primary)
          }
        }.width('100%').padding(16)
      }.width('100%')
    }, (entry: CatalogPluginEntry) => entry.id + ':' + entry.version)
  }

  @Builder
  marketTab() {
    Column({ space: 12 }) {
      Search({ value: this.marketQuery, placeholder: '搜索插件名称、能力或语言' })
        .height(40)
        .borderRadius(20)
        .fontColor(this.theme.colors.text)
        .placeholderColor(this.theme.colors.textSecondary)
        .backgroundColor(this.theme.colors.surface)
        .onChange((value: string) => { this.marketQuery = value; })

      Row({ space: 8 }) {
        Scroll() {
          Row({ space: 6 }) {
            ForEach(MARKET_CATEGORIES, (cat: string) => {
              Button(cat === '编译器 / 语言' ? '编译器' : cat)
                .height(28)
                .padding({ left: 12, right: 12 })
                .fontSize(12)
                .borderRadius(14)
                .fontColor(this.marketCategory === cat ? '#FFFFFF' : this.theme.colors.textSecondary)
                .backgroundColor(this.marketCategory === cat ? this.theme.colors.primary : neutralPillBackground(this.theme))
                .onClick(() => { this.marketCategory = cat; })
            }, (cat: string) => cat)
          }
        }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).align(Alignment.Start).layoutWeight(1)

        this.refreshMarketTrailing()
      }.width('100%').alignItems(VerticalAlign.Center)

      if (this.catalogLoading && this.catalogEntries.length === 0) {
        NativeGroupedCard({ theme: this.theme, content: () => { this.marketLoadingContent(); } })
      } else if (this.catalogError && this.catalogEntries.length === 0) {
        NativeGroupedCard({ theme: this.theme, content: () => { this.marketErrorContent(); } })
      } else if (this.filteredCatalog().length === 0) {
        NativeGroupedCard({ theme: this.theme, content: () => { this.marketEmptyContent(); } })
      } else {
        NativeGroupedCard({ theme: this.theme, content: () => { this.marketListContent(); } })
      }

      if (this.catalogFromCache && this.catalogEntries.length > 0) {
        Text('当前展示本地缓存目录，点击“刷新”获取最新版本')
          .fontSize(12).fontColor(this.theme.colors.textSecondary).padding({ left: 4 })
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  devSourcesContent() {
    Row({ space: 12 }) {
      Column({ space: 2 }) {
        Text('从本地导入插件包').fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.theme.colors.text)
        Text('选择设备中的 .origo-plugin 文件').fontSize(12).fontColor(this.theme.colors.textSecondary)
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      NativeActionButton({
        label: this.busy && !this.downloadingId ? '校验中…' : '选择文件',
        role: 'secondary',
        theme: this.theme,
        buttonEnabled: !this.busy,
        onTap: () => { this.selectPackage(); }
      }).id('plugins-import')
    }.width('100%').padding(16).alignItems(VerticalAlign.Center)

    NativeListDivider({ theme: this.theme })

    Row({ space: 12 }) {
      Column({ space: 2 }) {
        Text('从 GitHub 仓库安装').fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.theme.colors.text)
        Text('输入 owner/repo 拉取最新 Release 试用').fontSize(12).fontColor(this.theme.colors.textSecondary)
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      NativeActionButton({
        label: '输入仓库',
        role: 'secondary',
        theme: this.theme,
        buttonEnabled: !this.busy,
        onTap: () => { this.showGitHubSheet = true; }
      }).id('market-github-open')
    }.width('100%').padding(16).alignItems(VerticalAlign.Center)
  }

  @Builder
  devWorkspaceContent() {
    if (this.devPlugins.length === 0 && this.workspacePackages.length === 0) {
      Text('工作区 .origo/plugins 目录下暂无开发插件')
        .fontSize(13).fontColor(this.theme.colors.textSecondary).padding(16)
    } else {
      ForEach(this.devPlugins, (dev: WorkspaceDevPlugin, index: number) => {
        Column() {
          if (index > 0) { NativeListDivider({ theme: this.theme }) }
          Row({ space: 12 }) {
            Column({ space: 2 }) {
              Text(dev.name).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.theme.colors.text)
              Text(`${dev.id} · v${dev.version}`).fontSize(12).fontColor(this.theme.colors.textSecondary)
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            NativeActionButton({
              label: '热重载',
              role: 'secondary',
              theme: this.theme,
              buttonEnabled: !this.busy,
              onTap: () => { this.reloadDevPlugin(dev); }
            }).id('plugin-dev-reload-' + dev.id)
          }.width('100%').padding(16).alignItems(VerticalAlign.Center)
        }.width('100%')
      }, (dev: WorkspaceDevPlugin) => dev.id + ':' + dev.version + ':' + dev.dirPath)

      ForEach(this.workspacePackages, (file: FileItem, index: number) => {
        Column() {
          if (index > 0 || this.devPlugins.length > 0) { NativeListDivider({ theme: this.theme }) }
          Row({ space: 12 }) {
            Column({ space: 2 }) {
              Text(file.name).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.theme.colors.text)
              Text('工作区插件包').fontSize(12).fontColor(this.theme.colors.textSecondary)
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            NativeActionButton({
              label: '安装',
              role: 'secondary',
              theme: this.theme,
              buttonEnabled: !this.busy,
              onTap: () => { this.preparePackage(file.path); }
            }).id('plugin-package-' + file.name)
          }.width('100%').padding(16).alignItems(VerticalAlign.Center)
        }.width('100%')
      }, (file: FileItem) => file.path)
    }
  }

  @Builder
  openSourceContent() {
    Row({ space: 10 }) {
      Column({ space: 2 }) {
        Text(GITHUB_REPO_LABEL)
          .fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.theme.colors.text)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text('社区目录与 SHA-256 校验源码').fontSize(12).fontColor(this.theme.colors.textSecondary)
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      NativeActionButton({ label: '复制', role: 'secondary', theme: this.theme, onTap: () => { this.copyGitHubUrl(); } })
      NativeActionButton({ label: '打开', role: 'secondary', theme: this.theme, onTap: () => { this.openGitHub(); } })
    }.width('100%').padding(16).alignItems(VerticalAlign.Center)
  }

  @Builder
  devAndImportTab() {
    Column({ space: 14 }) {
      NativeSectionHeader({ title: '安装来源', theme: this.theme })
      NativeGroupedCard({ theme: this.theme, content: () => { this.devSourcesContent(); } })

      NativeSectionHeader({
        title: '工作区开发与热重载',
        theme: this.theme,
        trailing: () => { this.scanDevTrailing(); }
      })
      NativeGroupedCard({ theme: this.theme, content: () => { this.devWorkspaceContent(); } })

      NativeSectionHeader({ title: '开源仓库', theme: this.theme })
      NativeGroupedCard({ theme: this.theme, content: () => { this.openSourceContent(); } })
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  content() {
    Column({ space: 14 }) {
      NativeSegmentedControl({
        theme: this.theme,
        labels: [`已安装 (${this.plugins.length})`, '插件市场', '开发与导入'],
        selectedIndex: this.activeTab,
        onSelect: (index: number) => { this.switchTab(index); }
      })

      if (this.message) {
        Row({ space: 8 }) {
          Text(this.message)
            .id('plugins-message')
            .fontSize(13)
            .fontColor(this.theme.colors.primary)
            .layoutWeight(1)
          Text('关闭')
            .fontSize(12)
            .fontColor(this.theme.colors.textSecondary)
            .onClick(() => { this.message = ''; })
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 10, bottom: 10 })
        .backgroundColor(this.theme.colors.surface)
        .borderRadius(12)
      }

      if (this.activeTab === 0) {
        this.installedTab()
      } else if (this.activeTab === 1) {
        this.marketTab()
      } else {
        this.devAndImportTab()
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  candidateCardContent() {
    if (this.candidate) {
      Column({ space: 6 }) {
        Row({ space: 8 }) {
          Text(this.candidate!.manifest.name)
            .fontSize(18).fontWeight(FontWeight.Medium).fontColor(this.theme.colors.text)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
          Text(`v${this.candidate!.manifest.version}`)
            .fontSize(13).fontColor(this.theme.colors.textSecondary)
        }
        Text(`${this.candidate!.manifest.publisher} · ${this.candidate!.manifest.id}`)
          .fontSize(12).fontColor(this.theme.colors.textSecondary)
        if (this.candidate!.manifest.description) {
          Text(this.candidate!.manifest.description)
            .fontSize(14).fontColor(this.theme.colors.text).padding({ top: 4 })
        }
        Divider().strokeWidth(0.5).color(this.theme.colors.border).margin({ top: 4, bottom: 2 })
        Text('声明权限：' + this.capabilities(this.candidate!.manifest))
          .fontSize(13).fontColor(this.theme.colors.textSecondary)
        if (this.candidate!.manifest.contributes.runners.length > 0) {
          Text(this.operations(this.candidate!.manifest))
            .fontSize(13).fontColor(this.theme.colors.text)
        }
      }.width('100%').padding(16).alignItems(HorizontalAlign.Start)
    }
  }

  @Builder
  candidateSheet() {
    if (this.candidate) {
      Column({ space: 16 }) {
        NativeGroupedCard({ theme: this.theme, content: () => { this.candidateCardContent(); } })

        Text('插件在独立 Worker 沙箱中运行，仅能访问声明的宿主接口；请确认插件包来源可信。')
          .fontSize(12).fontColor(this.theme.colors.textSecondary).width('100%').padding({ left: 4, right: 4 })

        Row({ space: 12 }) {
          Row() {
            NativeActionButton({
              label: '取消', role: 'secondary', theme: this.theme, fullWidth: true, controlHeight: 42,
              onTap: () => { this.discardCandidate(); }
            })
          }.layoutWeight(1)
          Row() {
            NativeActionButton({
              label: this.installedPluginFor(this.candidate!.manifest.id) ? '替换并安装' : '安装插件',
              role: 'primary', theme: this.theme, fullWidth: true, controlHeight: 42,
              onTap: () => { this.install(); }
            }).id('plugins-install')
          }.layoutWeight(1)
        }.width('100%')
      }.width('100%').padding({
        left: 20, right: 20, top: 8,
        bottom: 24 + nativeBottomInset(this.getUIContext(), this.bottomRectHeight)
      })
    }
  }

  @Builder
  githubInstallSheet() {
    Column({ space: 14 }) {
      Text('支持 owner/repo 或完整 GitHub 仓库链接，系统将自动读取最新 Release 中的 .origo-plugin 并执行校验。')
        .fontSize(13).fontColor(this.theme.colors.textSecondary).width('100%')
      TextInput({ text: this.githubRepoInput, placeholder: '例如：miloquinn/origo-code' })
        .id('market-github-input')
        .height(44)
        .fontSize(14)
        .borderRadius(12)
        .fontColor(this.theme.colors.text)
        .placeholderColor(this.theme.colors.textSecondary)
        .backgroundColor(this.theme.colors.surface)
        .onChange((value: string) => { this.githubRepoInput = value; })
      NativeActionButton({
        label: this.githubInstalling ? '获取中…' : '获取并校验',
        role: 'primary',
        theme: this.theme,
        fullWidth: true,
        controlHeight: 44,
        buttonEnabled: !this.busy && !this.githubInstalling,
        onTap: () => { this.installFromGitHub(); }
      }).id('market-github-install')
    }.width('100%').padding({
      left: 20, right: 20, top: 8,
      bottom: 24 + nativeBottomInset(this.getUIContext(), this.bottomRectHeight)
    })
  }

  @Builder
  settingsCardContent() {
    if (this.settingsPlugin) {
      ForEach(this.settingsPlugin!.manifest.settings ?? [], (field: PluginSettingField, index: number) => {
        Column() {
          if (index > 0) { NativeListDivider({ theme: this.theme }) }
          Column({ space: 8 }) {
            if (field.type === 'toggle') {
              Row({ space: 12 }) {
                Column({ space: 2 }) {
                  Text(field.title).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.theme.colors.text)
                  if (field.description) {
                    Text(field.description).fontSize(12).fontColor(this.theme.colors.textSecondary)
                  }
                }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                Toggle({
                  type: ToggleType.Switch,
                  isOn: Boolean(this.settingsDraft[field.key] ?? field.default)
                })
                  .selectedColor(this.theme.colors.primary)
                  .onChange((isOn: boolean) => this.updateSettingDraft(field.key, isOn))
              }.width('100%')
            } else {
              Text(field.title).fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.theme.colors.text)
              if (field.description) {
                Text(field.description).fontSize(12).fontColor(this.theme.colors.textSecondary)
              }
              if (field.type === 'select' && field.options) {
                Flex({ wrap: FlexWrap.Wrap }) {
                  ForEach(field.options, (option: string) => {
                    Button(option)
                      .height(32)
                      .padding({ left: 14, right: 14 })
                      .fontSize(13)
                      .borderRadius(16)
                      .margin({ right: 8, bottom: 6 })
                      .fontColor(String(this.settingsDraft[field.key] ?? field.default) === option
                        ? '#FFFFFF' : this.theme.colors.text)
                      .backgroundColor(String(this.settingsDraft[field.key] ?? field.default) === option
                        ? this.theme.colors.primary : neutralPillBackground(this.theme))
                      .onClick(() => this.updateSettingDraft(field.key, option))
                  }, (option: string) => option)
                }.width('100%')
              } else {
                TextInput({ text: String(this.settingsDraft[field.key] ?? field.default) })
                  .height(40)
                  .fontSize(14)
                  .borderRadius(10)
                  .type(field.type === 'number' ? InputType.Number : InputType.Normal)
                  .fontColor(this.theme.colors.text)
                  .backgroundColor(this.theme.colors.background)
                  .onChange((value: string) => {
                    if (field.type === 'number') {
                      const num = Number(value);
                      if (Number.isFinite(num)) { this.updateSettingDraft(field.key, num); }
                    } else {
                      this.updateSettingDraft(field.key, value);
                    }
                  })
              }
            }
          }.width('100%').padding(16).alignItems(HorizontalAlign.Start)
        }.width('100%')
      }, (field: PluginSettingField) => field.key)
    }
  }

  @Builder
  pluginSettingsSheet() {
    if (this.settingsPlugin) {
      Column({ space: 16 }) {
        Scroll() {
          NativeGroupedCard({ theme: this.theme, content: () => { this.settingsCardContent(); } })
        }
        .width('100%')
        .constraintSize({ maxHeight: '60%' })
        .scrollBar(BarState.Auto)

        NativeActionButton({
          label: '保存设置',
          role: 'primary',
          theme: this.theme,
          fullWidth: true,
          controlHeight: 44,
          onTap: () => { this.savePluginSettings(); }
        }).id('plugin-settings-save')
      }.width('100%').padding({
        left: 20, right: 20, top: 8,
        bottom: 24 + nativeBottomInset(this.getUIContext(), this.bottomRectHeight)
      })
    }
  }

  build() {
    WithTheme({ colorMode: isLightTheme(this.theme) ? ThemeColorMode.LIGHT : ThemeColorMode.DARK }) {
      Stack() {
        NativeScrollPage({
          title: '插件管理',
          theme: this.theme,
          scroller: this.scroller,
          horizontalPadding: 16,
          topSpacing: 12,
          bottomSpacing: 40,
          content: () => { this.content(); }
        })

        Column().width(0).height(0)
          .bindSheet(this.candidate !== undefined, this.candidateSheet, {
            title: { title: '安装前确认' },
            height: SheetSize.FIT_CONTENT,
            backgroundColor: this.theme.colors.background,
            onDisappear: () => { this.discardCandidate(); }
          })

        Column().width(0).height(0)
          .bindSheet(this.showGitHubSheet, this.githubInstallSheet, {
            title: { title: '从 GitHub 仓库安装' },
            height: SheetSize.FIT_CONTENT,
            backgroundColor: this.theme.colors.background,
            onDisappear: () => { this.showGitHubSheet = false; }
          })

        Column().width(0).height(0)
          .bindSheet(this.settingsPlugin !== undefined, this.pluginSettingsSheet, {
            title: { title: this.settingsPlugin ? `${this.settingsPlugin.manifest.name} · 设置` : '插件设置' },
            height: SheetSize.FIT_CONTENT,
            backgroundColor: this.theme.colors.background,
            onDisappear: () => { this.settingsPlugin = undefined; }
          })
      }.width('100%').height('100%')
    }
  }
}
