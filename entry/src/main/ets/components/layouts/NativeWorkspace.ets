import { HdsTabs, HdsTabsController, HdsNavigationMenuItemOptions, hdsMaterial } from '@kit.UIDesignKit';
import { ComponentContent } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { EditorState, EditorCallbacks } from './ResponsiveLayout';
import { NativePage, NATIVE_MINI_TITLE_HEIGHT, nativeTitleTopInset, nativeBottomInset } from '../NativePage';
import { SettingsContent } from '../SettingsContent';
import { NativeUIService, NativePanelMaterial, NativeFullViewport, NativeTitleInset } from '../../services/NativeUIService';
import { WideWorkspaceRail } from '../WideWorkspaceRail';
import { CodeEditorView, EditorControllerBridge } from '../CodeEditorView';
import { CodingToolbar } from '../CodingToolbar';
import { MarkdownPreview } from '../MarkdownPreview';
import { RunConfigPanel } from '../RunConfigPanel';
import { WorkspaceSearchPanel } from '../WorkspaceSearchPanel';
import { NativeFileTabBar, NativeFileTab } from '../NativeFileTabBar';
import { WorkspaceMenuParams, workspaceActionsMenu } from '../NativeWorkspaceMenu';
import { CommandPaletteSheet, PaletteCommand } from '../CommandPaletteSheet';
import { CommandDescriptor } from '../../core/extensions/CommandRegistry';
import { FileItem, FileManagerService } from '../../services/FileManagerService';
import { withAlpha } from '../../services/ThemeService';
import { NativeActionButton, isLightTheme, neutralPillBackground } from '../NativeUIPrimitives';
import { FileTab } from '../../models/FileTabModel';
import { WorkspaceSearchResult } from '../../models/WorkspaceSearchModel';
import { webview } from '@kit.ArkWeb';
import { LOCAL_RUNTIME_ORIGIN, LocalRuntimeAssets } from '../../services/LocalRuntimeAssets';

interface WorkspaceTreeRow {
  file: FileItem;
  depth: number;
  expanded: boolean;
}

@Component
export struct NativeWorkspace {
  @Prop @Watch('syncConsole') state: EditorState;
  @Prop callbacks: EditorCallbacks;
  @Prop @Watch('syncLayout') compact: boolean = true;
  @Prop windowWidth: number = 0;
  webController: webview.WebviewController = new webview.WebviewController();
  editorBridge: EditorControllerBridge = new EditorControllerBridge();
  @State activeSection: number = 0;
  @State fileQuery: string = '';
  @State expandedDirs: string[] = [];
  @State showRunHistory: boolean = false;
  @State workspaceHeight: number = 600;
  @StorageProp('topRectHeight') topRectHeight: number = 0;
  @StorageProp('bottomRectHeight') bottomRectHeight: number = 0;
  private consoleWasVisible: boolean = false;
  private consoleLogCount: number = 0;
  private editorScroller: Scroller = new Scroller();
  private filesScroller: Scroller = new Scroller();
  private consoleScroller: Scroller = new Scroller();
  private settingsScroller: Scroller = new Scroller();
  private legacyTabs: TabsController = new TabsController();
  private modernTabs: HdsTabsController | undefined = NativeUIService.hasFloatingTabs() ? new HdsTabsController() : undefined;
  private menuContent: ComponentContent<WorkspaceMenuParams> | undefined = undefined;

  aboutToAppear(): void {
    NativeUIService.logCapabilities();
    this.syncConsole();
  }

  private syncConsole(): void {
    if (this.compact && this.state.showConsole && !this.consoleWasVisible) {
      this.selectSection(2);
    }
    this.consoleWasVisible = this.state.showConsole;
    if (this.consoleLogCount !== this.state.consoleLogs.length) {
      this.consoleLogCount = this.state.consoleLogs.length;
      setTimeout((): void => { this.consoleScroller.scrollEdge(Edge.Bottom); }, 50);
    }
  }

  private syncLayout(): void {
    // HdsTabs mounts after the layout switches; its initial index comes from state.
    if (this.compact && this.state.showConsole) { this.activeSection = 2; }
  }

  private selectSection(index: number): void {
    if (index !== this.activeSection) {
      this.activeSection = index;
      if (this.modernTabs) { this.modernTabs.changeIndex(index); }
      else { this.legacyTabs.changeIndex(index); }
    }
    if (this.compact && index !== 2 && this.state.showConsole) { this.callbacks.onCloseConsole(); }
  }

  private pageBackground(): string {
    return this.compact && this.activeSection === 0 ?
      this.state.currentTheme.editor.background : this.state.currentTheme.colors.background;
  }

  private floatingContentInset(): number {
    return this.compact && NativeUIService.hasFloatingTabs() ? 96 : 0;
  }

  private codingToolbarBottomMargin(): number {
    return this.floatingContentInset() > 0 ?
      this.floatingContentInset() + nativeBottomInset(this.getUIContext(), this.bottomRectHeight) : 0;
  }

  private titleContentInset(): number {
    return nativeTitleTopInset(this.getUIContext(), this.topRectHeight);
  }

  private pageTitle(): ResourceStr {
    if (!this.compact) { return '编辑'; }
    switch (this.activeSection) {
      case 1: return '文件';
      case 2: return '控制台';
      case 3: return $r('app.string.settings_title');
      default: return '编辑';
    }
  }

  @Builder
  actionsMenu() {
    workspaceActionsMenu(new WorkspaceMenuParams(this.state, this.callbacks, this.compact))
  }

  private headerMenuItems(): HdsNavigationMenuItemOptions[] {
    if (this.compact) {
      switch (this.activeSection) {
        case 1:
          return [
            { content: { icon: $r('sys.symbol.folder'), label: '打开工作区', componentId: 'workspace-open',
              action: () => this.callbacks.onOpenWorkspace() } },
            { content: { icon: $r('sys.symbol.folder_badge_plus'), label: '新建文件夹', componentId: 'workspace-new-folder',
              action: () => this.callbacks.onNewFolder() } },
            { content: { icon: $r('sys.symbol.plus'), label: '新建文件', componentId: 'workspace-new',
              action: () => this.callbacks.onNewFile() } }
          ];
        case 2:
          const items: HdsNavigationMenuItemOptions[] = [
            { content: { icon: $r('sys.symbol.square_on_square_fill'), label: '复制输出', componentId: 'console-copy',
              isEnabled: this.state.consoleLogs.length > 0, action: () => this.callbacks.onCopyConsole() } },
            { content: { icon: $r('sys.symbol.trash'), label: '清空输出', componentId: 'console-clear',
              isEnabled: this.state.consoleLogs.length > 0, action: () => this.callbacks.onClearConsole() } }
          ];
          if (this.state.runHistory.length > 0) {
            items.push({ content: { icon: $r('sys.symbol.clock'), label: this.showRunHistory ? '收起历史' : '运行历史',
              componentId: 'console-history', action: () => { this.showRunHistory = !this.showRunHistory; } } });
          }
          return items;
        case 3:
          return [];
      }
    }
    return [
      { content: { icon: $r('sys.symbol.save'), label: '保存', componentId: 'workspace-save',
        action: () => this.callbacks.onSaveFile() } },
      { content: { icon: this.state.isExecutingCode ? $r('sys.symbol.xmark') : $r('sys.symbol.play_fill'),
        label: this.state.isExecutingCode ? '停止运行' : '运行',
        componentId: this.state.isExecutingCode ? 'workspace-stop' : 'workspace-run',
        action: () => this.state.isExecutingCode ? this.callbacks.onStopCode() : this.callbacks.onRunCode() } },
      { content: { icon: $r('sys.symbol.more'), label: '更多', componentId: 'workspace-more',
        action: () => this.openActionsMenu() } }
    ];
  }

  private pageScrollers(): Scroller[] {
    if (!this.compact) { return [this.editorScroller]; }
    switch (this.activeSection) {
      case 1: return [this.filesScroller];
      case 2: return [this.consoleScroller];
      case 3: return [this.settingsScroller];
      default: return [this.editorScroller];
    }
  }

  private openActionsMenu(): void {
    if (this.menuContent) { return; }
    const content = new ComponentContent(this.getUIContext(), wrapBuilder(workspaceActionsMenu),
      new WorkspaceMenuParams(this.state, this.callbacks, this.compact), { nestingBuilderSupported: true });
    this.menuContent = content;
    this.getUIContext().getPromptAction().openMenu(content, { id: 'workspace-more' }, {
      placement: Placement.BottomRight,
      onDisappear: () => {
        this.menuContent = undefined;
        content.dispose();
      }
    }).catch((error: BusinessError) => {
      this.menuContent = undefined;
      content.dispose();
      console.error(`Workspace menu failed: ${error.code} ${error.message}`);
    });
  }

  @Builder
  fileMenu(file: FileItem) {
    Menu() {
      if (file.isDirectory) {
        MenuItem({ content: '在此新建文件' }).onClick(() => {
          this.ensureDirExpanded(file.path);
          this.callbacks.onCreateFileInDir(file.path);
        })
        MenuItem({ content: '新建子文件夹' }).onClick(() => {
          this.ensureDirExpanded(file.path);
          this.callbacks.onCreateFolderInDir(file.path);
        })
      }
      MenuItem({ content: '重命名' }).onClick(() => this.callbacks.onRenameFile(file))
      MenuItem({ content: '删除' }).onClick(() => this.callbacks.onDeleteFile(file))
    }
  }

  @Builder
  legacyActions() {
    Row({ space: 8 }) {
      ForEach(this.headerMenuItems(), (item: HdsNavigationMenuItemOptions) => {
        if (item.content?.componentId === 'workspace-more') {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph(item.content?.icon as Resource).fontSize(22).fontColor([this.state.currentTheme.colors.text])
          }
            .id('workspace-more').width(40).height(40).backgroundColor(Color.Transparent)
            .accessibilityText('更多').bindMenu(this.actionsMenu)
        } else {
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph(item.content?.icon as Resource).fontSize(22).fontColor([this.state.currentTheme.colors.text])
          }
            .id(item.content?.componentId ?? '').width(40).height(40).backgroundColor(Color.Transparent)
            .accessibilityText((item.content?.label ?? '') as string).enabled(item.content?.isEnabled ?? true)
            .onClick(() => { item.content?.action?.(); })
        }
      }, (item: HdsNavigationMenuItemOptions) => item.content?.componentId ?? '')
    }
  }

  private fileTabHeaders(): NativeFileTab[] {
    return this.state.tabs.map((tab: FileTab): NativeFileTab => {
      return {
        id: tab.id,
        fileName: tab.id === this.state.currentTabId ? this.state.fileName : tab.fileName,
        isModified: tab.id === this.state.currentTabId ? this.state.isModified : tab.isModified
      };
    });
  }

  @Builder
  fileTabs() {
    NativeFileTabBar({
      tabs: this.fileTabHeaders(), currentTabId: this.state.currentTabId, theme: this.state.currentTheme,
      immersive: !this.compact,
      onTabClick: (tabId: string) => this.callbacks.onTabClick(tabId),
      onTabClose: (tabId: string) => this.callbacks.onTabClose(tabId),
      onNewTab: () => this.callbacks.onNewTab()
    })
  }

  @Builder
  searchPanel() {
    Column({ space: 8 }) {
      Search({ value: this.state.searchText, placeholder: '在当前文件中查找' })
        .height(40).fontColor(this.state.currentTheme.colors.text)
        .placeholderColor(this.state.currentTheme.colors.textSecondary)
        .backgroundColor(this.state.currentTheme.colors.background)
        .onChange((value: string) => this.callbacks.onSearchChange(value))
        .onSubmit(() => this.callbacks.onPerformSearch())
      Row({ space: 6 }) {
        TextInput({ text: this.state.replaceText, placeholder: '替换为' })
          .layoutWeight(1).height(38).fontColor(this.state.currentTheme.colors.text)
          .placeholderColor(this.state.currentTheme.colors.textSecondary)
          .caretColor(this.state.currentTheme.colors.primary)
          .backgroundColor(this.state.currentTheme.colors.background)
          .border({ width: 0.5, color: this.state.currentTheme.colors.border })
          .borderRadius(10)
          .onChange((value: string) => this.callbacks.onReplaceChange(value))
        NativeActionButton({
          label: '替换',
          role: 'secondary',
          theme: this.state.currentTheme,
          controlHeight: 36,
          onTap: () => this.callbacks.onReplaceCurrent()
        })
        NativeActionButton({
          label: '全部',
          role: 'secondary',
          theme: this.state.currentTheme,
          controlHeight: 36,
          onTap: () => this.callbacks.onReplaceAll()
        })
      }
      Row({ space: 6 }) {
        Text(this.state.searchResults.length > 0 ?
          `${this.state.currentSearchIndex + 1} / ${this.state.searchResults.length}` : '无匹配')
          .fontSize(12).fontColor(this.state.currentTheme.colors.textSecondary)
        Blank()
        NativeActionButton({
          label: '查找',
          role: 'primary',
          theme: this.state.currentTheme,
          controlHeight: 32,
          onTap: () => this.callbacks.onPerformSearch()
        })
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.chevron_up'))
            .fontSize(16)
            .fontColor([this.state.currentTheme.colors.text])
        }
          .width(32).height(32)
          .backgroundColor(neutralPillBackground(this.state.currentTheme))
          .accessibilityText('上一处')
          .onClick(() => this.callbacks.onPrevSearch())
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.chevron_down'))
            .fontSize(16)
            .fontColor([this.state.currentTheme.colors.text])
        }
          .width(32).height(32)
          .backgroundColor(neutralPillBackground(this.state.currentTheme))
          .accessibilityText('下一处')
          .onClick(() => this.callbacks.onNextSearch())
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(15)
            .fontColor([this.state.currentTheme.colors.textSecondary])
        }
          .width(32).height(32)
          .backgroundColor(neutralPillBackground(this.state.currentTheme))
          .accessibilityText('完成')
          .onClick(() => this.callbacks.onCloseSearchBar())
      }.width('100%').alignItems(VerticalAlign.Center)
    }
    .padding(12).width('100%').backgroundColor(this.state.currentTheme.colors.surface)
    .border({ width: { bottom: 0.5 }, color: this.state.currentTheme.colors.border })
  }

  @Builder
  editorStatus() {
    Row({ space: 10 }) {
      Text(this.state.language.toUpperCase()).fontSize(11).fontColor(this.state.currentTheme.colors.textSecondary)
      Text(`行 ${this.state.cursorLine}, 列 ${this.state.cursorColumn}`).fontSize(11)
        .fontColor(this.state.currentTheme.colors.textSecondary)
      Text(`${this.state.lineCount} 行`).fontSize(11).fontColor(this.state.currentTheme.colors.textSecondary)
      Blank()
      Text(this.state.isModified ? '未保存' : '已保存').fontSize(11).fontColor(this.state.currentTheme.colors.textSecondary)
    }
    .width('100%').height(30)
    .padding({ left: 16, right: 16 }).backgroundColor(this.state.currentTheme.editor.background)
  }

  @Builder
  editor() {
    Column() {
      this.fileTabs()
      if (this.floatingContentInset() > 0) {
        this.editorStatus()
      }
      if (this.state.showSearchBar) { this.searchPanel() }
      if (this.state.showWorkspaceSearchPanel) {
        WorkspaceSearchPanel({
          theme: this.state.currentTheme, query: this.state.workspaceSearchQuery,
          results: this.state.workspaceSearchResults, isSearching: this.state.isWorkspaceSearching,
          onQueryChange: (value: string) => this.callbacks.onWorkspaceSearchQueryChange(value),
          onSearch: () => this.callbacks.onWorkspaceSearchPerform(),
          onResultClick: (result: WorkspaceSearchResult) => this.callbacks.onWorkspaceSearchOpenResult(result),
          onClose: () => this.callbacks.onToggleWorkspaceSearchPanel()
        })
      }
      Row() {
        CodeEditorView({
          scroller: this.editorScroller,
          bridge: this.editorBridge,
          content: this.state.content, documentId: this.state.currentTabId, language: this.state.language,
          fontSize: this.state.fontSize, lineHeight: this.state.lineHeight, showLineNumbers: this.state.showLineNumbers,
          wordWrap: this.state.wordWrap,
          searchMatches: this.state.searchMatchSpans,
          activeSearchIndex: this.state.currentSearchIndex,
          bottomInset: 0,
          textColor: this.state.currentTheme.editor.text, bgColor: this.state.currentTheme.editor.background,
          lineNumberColor: this.state.currentTheme.editor.lineNumber, caretColor: this.state.currentTheme.editor.cursor,
          keywordColor: this.state.currentTheme.syntax.keyword, stringColor: this.state.currentTheme.syntax.string,
          commentColor: this.state.currentTheme.syntax.comment, numberColor: this.state.currentTheme.syntax.number,
          functionColor: this.state.currentTheme.syntax.function, operatorColor: this.state.currentTheme.syntax.operator,
          typeColor: this.state.currentTheme.syntax.type,
          onChange: (value: string) => this.callbacks.onContentChange(value),
          onCursorChange: (line: number, column: number) => this.callbacks.onCursorChange(line, column)
        }).layoutWeight(1).height('100%').key(this.state.currentTabId)
        if (!this.compact && this.state.showMarkdownPreview) {
          Divider().vertical(true).width(1).height('100%').color(this.state.currentTheme.colors.border)
          MarkdownPreview({ markdown: this.state.content, theme: this.state.currentTheme })
            .layoutWeight(1).height('100%')
        }
      }.layoutWeight(1).width('100%')
      if (this.compact) {
        CodingToolbar({
          theme: this.state.currentTheme,
          onUndo: () => this.callbacks.onUndo(),
          onRedo: () => this.callbacks.onRedo(),
          onInsertSnippet: (text: string, caretDelta: number) => this.callbacks.onInsertSnippet(text, caretDelta)
        })
          .margin({ bottom: this.codingToolbarBottomMargin() })
      }
      if (this.floatingContentInset() === 0) {
        this.editorStatus()
      }
    }
    .width('100%').height('100%').backgroundColor(this.state.currentTheme.editor.background)
  }

  private ensureDirExpanded(dirPath: string): void {
    if (!this.expandedDirs.includes(dirPath)) {
      this.expandedDirs = [...this.expandedDirs, dirPath];
    }
  }

  private toggleDirExpanded(dirPath: string): void {
    if (this.expandedDirs.includes(dirPath)) {
      this.expandedDirs = this.expandedDirs.filter((item: string) => item !== dirPath);
    } else {
      this.expandedDirs = [...this.expandedDirs, dirPath];
    }
  }

  private treeRows(): WorkspaceTreeRow[] {
    const query = this.fileQuery.trim().toLowerCase();
    if (query) {
      return FileManagerService.getInstance().listAllFiles(undefined, 6)
        .filter((file: FileItem) => file.name.toLowerCase().includes(query))
        .map((file: FileItem): WorkspaceTreeRow => ({ file, depth: 0, expanded: false }));
    }
    const rows: WorkspaceTreeRow[] = [];
    this.appendTreeLevel(this.state.internalFiles, 0, rows);
    return rows;
  }

  private appendTreeLevel(items: FileItem[], depth: number, collector: WorkspaceTreeRow[]): void {
    if (depth > 6) { return; }
    for (const item of items) {
      const expanded = item.isDirectory && this.expandedDirs.includes(item.path);
      collector.push({ file: item, depth, expanded });
      if (expanded) {
        const children = FileManagerService.getInstance().listFiles(item.path);
        this.appendTreeLevel(children, depth + 1, collector);
      }
    }
  }

  private filteredFiles(): FileItem[] {
    return this.treeRows().map((row: WorkspaceTreeRow) => row.file);
  }

  @Builder
  files() {
    Column({ space: this.compact ? 0 : 12 }) {
      if (!this.compact) {
        Row({ space: 4 }) {
          Text('工作区').fontSize(17).fontWeight(FontWeight.Medium).fontColor(this.state.currentTheme.colors.text)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).flexShrink(1)
          Blank()
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.folder')).fontSize(16).fontColor([this.state.currentTheme.colors.text])
          }
            .width(32).height(32).backgroundColor(neutralPillBackground(this.state.currentTheme))
            .accessibilityText('打开工作区').onClick(() => this.callbacks.onOpenWorkspace())
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.folder_badge_plus')).fontSize(16).fontColor([this.state.currentTheme.colors.text])
          }
            .width(32).height(32).backgroundColor(neutralPillBackground(this.state.currentTheme))
            .accessibilityText('新建文件夹').onClick(() => this.callbacks.onNewFolder())
          Button({ type: ButtonType.Circle }) {
            SymbolGlyph($r('sys.symbol.plus')).fontSize(16).fontColor([this.state.currentTheme.colors.primary])
          }
            .width(32).height(32).backgroundColor(neutralPillBackground(this.state.currentTheme))
            .accessibilityText('新建文件').onClick(() => this.callbacks.onNewFile())
        }.width('100%').alignItems(VerticalAlign.Center)
      }
      List({ space: 6, scroller: this.filesScroller }) {
        ListItem() {
          Column({ space: 10 }) {
            Text(this.workspaceName()).fontSize(12)
              .fontColor(this.state.currentTheme.colors.textSecondary).maxLines(2).width('100%')
            Search({ value: this.fileQuery, placeholder: '搜索文件名' }).height(40)
              .fontColor(this.state.currentTheme.colors.text).placeholderColor(this.state.currentTheme.colors.textSecondary)
              .backgroundColor(this.compact ? this.state.currentTheme.colors.surface : this.state.currentTheme.colors.background)
              .onChange((value: string) => { this.fileQuery = value; })
          }.width('100%').padding({ bottom: 6 })
        }
        ListItem() {
          Column({ space: 8 }) {
            Text('一键试跑 · 本机离线运行时')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.state.currentTheme.colors.textSecondary)
              .width('100%')

            Row({ space: this.compact ? 8 : 6 }) {
              Button({ type: ButtonType.Normal }) {
                Text('Python')
                  .fontSize(this.compact ? 13 : 12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.state.currentTheme.colors.primary)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
                .layoutWeight(1)
                .height(36)
                .padding({ left: this.compact ? 8 : 4, right: this.compact ? 8 : 4 })
                .backgroundColor(this.compact ? this.state.currentTheme.colors.surface : neutralPillBackground(this.state.currentTheme))
                .borderRadius(12)
                .onClick(() => {
                  this.callbacks.onQuickStartDemo?.('python');
                  this.selectSection(0);
                })

              Button({ type: ButtonType.Normal }) {
                Text(this.compact ? 'TypeScript' : 'TS')
                  .fontSize(this.compact ? 13 : 12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.state.currentTheme.colors.primary)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
                .layoutWeight(1)
                .height(36)
                .padding({ left: this.compact ? 8 : 4, right: this.compact ? 8 : 4 })
                .backgroundColor(this.compact ? this.state.currentTheme.colors.surface : neutralPillBackground(this.state.currentTheme))
                .borderRadius(12)
                .onClick(() => {
                  this.callbacks.onQuickStartDemo?.('typescript');
                  this.selectSection(0);
                })

              Button({ type: ButtonType.Normal }) {
                Text('SQLite')
                  .fontSize(this.compact ? 13 : 12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.state.currentTheme.colors.primary)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
                .layoutWeight(1)
                .height(36)
                .padding({ left: this.compact ? 8 : 4, right: this.compact ? 8 : 4 })
                .backgroundColor(this.compact ? this.state.currentTheme.colors.surface : neutralPillBackground(this.state.currentTheme))
                .borderRadius(12)
                .onClick(() => {
                  this.callbacks.onQuickStartDemo?.('sql');
                  this.selectSection(0);
                })
            }
            .width('100%')
          }
          .width('100%')
          .padding({ top: 4, bottom: 8 })
        }
        if (this.treeRows().length === 0) {
          ListItem() {
            Column({ space: 12 }) {
              Text(this.fileQuery ? '没有匹配的文件' : '从一个文件开始').fontSize(18)
                .fontColor(this.state.currentTheme.colors.text)
              Text(this.fileQuery ? '试试其他名称' : '创建文件，或打开设备中的工作区')
                .fontSize(13).fontColor(this.state.currentTheme.colors.textSecondary)
              Button('新建文件')
                .backgroundColor(this.state.currentTheme.colors.primary)
                .fontColor('#FFFFFF')
                .onClick(() => this.callbacks.onNewFile())
            }.width('100%').padding({ top: 64, bottom: 48 }).justifyContent(FlexAlign.Center)
          }
        } else {
          ForEach(this.treeRows(), (row: WorkspaceTreeRow) => {
            ListItem() {
              Row({ space: 10 }) {
                if (row.file.isDirectory) {
                  Row() {
                    SymbolGlyph(row.expanded ? $r('sys.symbol.chevron_down') : $r('sys.symbol.chevron_right'))
                      .fontSize(14).fontColor([this.state.currentTheme.colors.primary])
                  }.width(42)
                } else {
                  Text((row.file.name.split('.').pop() || '文件').toUpperCase())
                    .fontSize(10).fontColor(this.state.currentTheme.colors.primary).width(42).maxLines(1)
                }
                Column({ space: 4 }) {
                  Text(row.file.name).fontSize(15).fontColor(this.state.currentTheme.colors.text).maxLines(1).width('100%')
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  if (row.depth === 0 && this.relativeFolder(row.file.path).length > 0) {
                    Text(this.relativeFolder(row.file.path)).fontSize(11)
                      .fontColor(this.state.currentTheme.colors.textSecondary)
                      .maxLines(1).width('100%').textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                }.layoutWeight(1).alignItems(HorizontalAlign.Start)
              }.width('100%').padding({ left: 12 + row.depth * 16, right: 12, top: 10, bottom: 10 }).borderRadius(12)
              .constraintSize({ minHeight: 48 })
              .backgroundColor(row.file.path === this.state.filePath
                ? (this.compact ? this.state.currentTheme.colors.surface : withAlpha(this.state.currentTheme.colors.primary, '1F'))
                : Color.Transparent)
            }
            .onClick(() => {
              if (row.file.isDirectory) {
                this.toggleDirExpanded(row.file.path);
              } else {
                this.callbacks.onFileClick(row.file);
                this.selectSection(0);
              }
            })
            .bindContextMenu(() => { this.fileMenu(row.file); }, ResponseType.LongPress)
          }, (row: WorkspaceTreeRow) => `${row.file.path}:${row.depth}:${row.expanded}:${row.file.name}`)
        }
      }
      .layoutWeight(this.compact ? 0 : 1)
      .width('100%')
      .attributeModifier(this.compact ? new NativeFullViewport() : undefined)
      .scrollBar(BarState.Auto)
      .contentStartOffset(this.compact ? 12 + this.titleContentInset() : 0)
      .contentEndOffset(this.compact ? 16 + this.floatingContentInset() + nativeBottomInset(this.getUIContext(), this.bottomRectHeight) : 0)
      .onAppear(() => {
        if (this.compact) {
          setTimeout(() => { this.filesScroller.scrollEdge(Edge.Top); }, 50);
        }
      })
    }
    .padding(this.compact ? { left: 16, right: 16 } : 16)
    .width('100%').height('100%').alignItems(HorizontalAlign.Start)
    .backgroundColor(this.compact ? this.state.currentTheme.colors.background : Color.Transparent)
  }

  @Builder
  console() {
    Column({ space: this.compact ? 0 : 12 }) {
      if (!this.compact) {
        Row({ space: 6 }) {
          Text('控制台').fontSize(17).fontWeight(FontWeight.Medium).fontColor(this.state.currentTheme.colors.text)
          Blank()
          NativeActionButton({ label: '复制', role: 'secondary', theme: this.state.currentTheme, controlHeight: 30,
            onTap: () => this.callbacks.onCopyConsole() })
          NativeActionButton({ label: '清空', role: 'secondary', theme: this.state.currentTheme, controlHeight: 30,
            onTap: () => this.callbacks.onClearConsole() })
          if (this.state.runHistory.length > 0) {
            NativeActionButton({ label: '历史', role: 'secondary', theme: this.state.currentTheme, controlHeight: 30,
              onTap: () => { this.showRunHistory = !this.showRunHistory; } })
          }
          NativeActionButton({ label: '收起', role: 'secondary', theme: this.state.currentTheme, controlHeight: 30,
            onTap: () => this.callbacks.onCloseConsole() })
        }.width('100%').alignItems(VerticalAlign.Center)
      }
      List({ space: 8, scroller: this.consoleScroller }) {
        if (this.showRunHistory) {
          ListItem() {
            Column({ space: 6 }) {
              ForEach(this.state.runHistory, (run: string, index: number) => {
                Text(run).fontSize(12).fontColor(this.state.currentTheme.colors.textSecondary).width('100%')
              }, (run: string, index: number) => `${index}:${run}`)
            }.width('100%').padding(12).borderRadius(12)
              .backgroundColor(this.compact ? this.state.currentTheme.colors.surface : this.state.currentTheme.colors.background)
          }
        }
        if (this.state.isExecutingCode) {
          ListItem() {
            Row({ space: 8 }) {
              LoadingProgress().width(20).height(20)
              Text('正在运行…').fontSize(13).fontColor(this.state.currentTheme.colors.textSecondary)
              Blank()
              Button('停止').id('console-stop').fontSize(12).height(32).onClick(() => this.callbacks.onStopCode())
            }.width('100%').padding({ bottom: 4 })
          }
        } else if (this.state.lastRunLanguage) {
          ListItem() {
            Text(`${this.state.lastRunLanguage} · ${this.state.lastRunMode} · ${this.state.lastRunDurationMs} ms · 退出码 ${this.state.lastRunExitCode}`)
              .fontSize(12).fontColor(this.state.currentTheme.colors.textSecondary).width('100%')
              .padding({ bottom: 4 })
          }
        }
        if (this.state.consoleLogs.length === 0) {
          ListItem() {
            Column({ space: 12 }) {
              Text('运行结果会显示在这里').fontSize(15).fontColor(this.state.currentTheme.colors.textSecondary)
              Button('运行当前文件')
                .backgroundColor(this.state.currentTheme.colors.primary)
                .fontColor('#FFFFFF')
                .enabled(!this.state.isExecutingCode)
                .onClick(() => this.callbacks.onRunCode())
            }.width('100%').padding({ top: 72, bottom: 48 }).justifyContent(FlexAlign.Center)
          }
        } else {
          ForEach(this.state.consoleLogs, (log: string, index: number) => {
            ListItem() {
              Text(log).fontFamily('monospace').fontSize(13).width('100%')
                .fontColor(log.startsWith('[Error]') ? this.state.currentTheme.colors.error : this.state.currentTheme.colors.text)
                .textSelectable(TextSelectableMode.SELECTABLE_FOCUSABLE)
            }
          }, (log: string, index: number) => `${index}:${log}`)
        }
      }
      .layoutWeight(this.compact ? 0 : 1)
      .width('100%')
      .attributeModifier(this.compact ? new NativeFullViewport() : undefined)
      .scrollBar(BarState.Auto)
      .contentStartOffset(this.compact ? 12 + this.titleContentInset() : 0)
      .contentEndOffset(this.compact ? 16 + this.floatingContentInset() + nativeBottomInset(this.getUIContext(), this.bottomRectHeight) : 0)
      .onAppear(() => {
        if (this.state.consoleLogs.length > 0) {
          this.consoleScroller.scrollEdge(Edge.Bottom);
        } else if (this.compact) {
          setTimeout(() => { this.consoleScroller.scrollEdge(Edge.Top); }, 50);
        }
      })
    }
    .padding(this.compact ? { left: 16, right: 16 } : 16)
    .width('100%').height('100%')
    .backgroundColor(this.compact ? this.state.currentTheme.colors.background : Color.Transparent)
  }

  private wideSidebarWidth(): number {
    return Math.round(Math.min(320, Math.max(240, this.windowWidth * 0.22)));
  }

  private wideConsoleHeight(): number {
    // Leave room for the editor when the software keyboard or split view reduces the height.
    return Math.min(280, Math.max(140, this.workspaceHeight * 0.32), this.workspaceHeight * 0.45);
  }

  @Builder
  wideWorkspace() {
    Row({ space: 12 }) {
      WideWorkspaceRail({
        theme: this.state.currentTheme, showFiles: this.state.showFileBrowser, showConsole: this.state.showConsole,
        onToggleFiles: () => this.callbacks.onToggleFileBrowser(),
        onToggleConsole: () => this.callbacks.onToggleConsole(),
        onOpenSettings: () => this.callbacks.onOpenSettings()
      })
      SideBarContainer(SideBarContainerType.Embed) {
        Column() { this.files() }
          .id('wide-file-panel').width('100%').height('100%').borderRadius(20).clip(true)
          .attributeModifier(new NativePanelMaterial(this.state.currentTheme.colors.surface))
        Column({ space: 12 }) {
          Column() { this.editor() }
            .id('wide-editor-panel').layoutWeight(1).width('100%').borderRadius(20).clip(true)
          if (this.state.showConsole) {
            Column() { this.console() }
              .id('wide-console-panel').height(this.wideConsoleHeight()).width('100%').borderRadius(20).clip(true)
              .attributeModifier(new NativePanelMaterial(this.state.currentTheme.colors.surface))
          }
        }.layoutWeight(1).width('100%').height('100%')
      }
      .showSideBar(this.state.showFileBrowser).showControlButton(false)
      .sideBarWidth(this.wideSidebarWidth()).minSideBarWidth(200).maxSideBarWidth(360).minContentWidth(320)
      .autoHide(false).divider({ strokeWidth: 12, color: Color.Transparent })
      // Visibility comes from the workspace; delayed native transition events must not toggle it back.
      .layoutWeight(1).height('100%').clip(true)
    }
    .width('100%').height('100%').padding({
      left: 12,
      right: 12,
      top: 8,
      bottom: 12 + nativeBottomInset(this.getUIContext(), this.bottomRectHeight)
    })
    .onAreaChange((_old: Area, area: Area) => {
      this.workspaceHeight = Math.max(0, Number(area.height) - 28);
    })
  }

  @Builder
  sections() {
    TabContent() {
      Column() { this.editor() }.width('100%').height('100%')
        .attributeModifier(new NativeTitleInset(this.titleContentInset()))
        .backgroundColor(this.state.currentTheme.editor.background)
    }
      .clip(false)
      .tabBar(BottomTabBarStyle.of($r('app.media.nav_editor'), '编辑')
        .iconStyle({ selectedColor: this.state.currentTheme.colors.primary, unselectedColor: this.state.currentTheme.colors.textSecondary })
        .labelStyle({ selectedColor: this.state.currentTheme.colors.primary, unselectedColor: this.state.currentTheme.colors.textSecondary }))
    TabContent() {
      Column() { this.files() }.width('100%').height('100%')
        .backgroundColor(this.state.currentTheme.colors.background)
    }
      .clip(false)
      .tabBar(BottomTabBarStyle.of($r('app.media.nav_files'), '文件')
        .iconStyle({ selectedColor: this.state.currentTheme.colors.primary, unselectedColor: this.state.currentTheme.colors.textSecondary })
        .labelStyle({ selectedColor: this.state.currentTheme.colors.primary, unselectedColor: this.state.currentTheme.colors.textSecondary }))
    TabContent() {
      Column() { this.console() }.width('100%').height('100%')
        .backgroundColor(this.state.currentTheme.colors.background)
    }
      .clip(false)
      .tabBar(BottomTabBarStyle.of($r('app.media.nav_console'), '控制台')
        .iconStyle({ selectedColor: this.state.currentTheme.colors.primary, unselectedColor: this.state.currentTheme.colors.textSecondary })
        .labelStyle({ selectedColor: this.state.currentTheme.colors.primary, unselectedColor: this.state.currentTheme.colors.textSecondary }))
    TabContent() {
      Column() {
        SettingsContent({ active: this.activeSection === 3, bottomInset: this.floatingContentInset(), scroller: this.settingsScroller,
          onEditorPreferencesChange: () => this.callbacks.onEditorPreferencesChange() })
      }.width('100%').height('100%')
        .backgroundColor(this.state.currentTheme.colors.background)
    }
      .clip(false)
      .tabBar(BottomTabBarStyle.of($r('app.media.nav_settings'), $r('app.string.settings_title'))
        .iconStyle({ selectedColor: this.state.currentTheme.colors.primary, unselectedColor: this.state.currentTheme.colors.textSecondary })
        .labelStyle({ selectedColor: this.state.currentTheme.colors.primary, unselectedColor: this.state.currentTheme.colors.textSecondary }))
  }

  @Builder
  workspace() {
    if (this.compact) {
      if (NativeUIService.hasFloatingTabs()) {
        HdsTabs({ barPosition: BarPosition.End, index: this.activeSection, controller: this.modernTabs }) {
          this.sections()
        }
        .onChange((index: number) => this.selectSection(index))
        .scrollable(false).barMode(BarMode.Fixed).animationDuration(200)
        .barOverlap(true).vertical(false)
        .barFloatingStyle({
          barWidth: { smallWidth: 320, mediumWidth: 360, largeWidth: 400 },
          barSideMargin: 20, barBottomMargin: 24,
          // The page paints through the gesture area; only the floating pill has material.
          gradientMask: { maskColor: Color.Transparent },
          systemMaterialEffect: {
            materialType: NativeUIService.materialType(), materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
          }
        })
        // The internal pager must cover the same viewport as the settings list.
        .attributeModifier(new NativeFullViewport())
        .width('100%').backgroundColor(this.pageBackground())
      } else {
        Tabs({ barPosition: BarPosition.End, index: this.activeSection, controller: this.legacyTabs }) {
          this.sections()
        }
        .onChange((index: number) => this.selectSection(index))
        .scrollable(false).barMode(BarMode.Fixed).animationDuration(200)
        .barBackgroundColor(this.state.currentTheme.colors.surface).width('100%')
        .attributeModifier(new NativeFullViewport())
      }
    } else {
      this.wideWorkspace()
    }
  }

  private buildPaletteCommands(): PaletteCommand[] {
    const items: PaletteCommand[] = [
      { id: 'builtin.save', title: '保存文件', category: '文件', shortcut: 'Ctrl+S',
        action: () => this.callbacks.onSaveFile() },
      { id: 'builtin.new', title: '新建文件', category: '文件',
        action: () => this.callbacks.onNewFile() },
      { id: 'builtin.open', title: '打开文件', category: '文件',
        action: () => this.callbacks.onOpenFile() },
      { id: 'builtin.workspace', title: '打开工作区文件夹', category: '文件',
        action: () => this.callbacks.onOpenWorkspace() },
      { id: 'builtin.run', title: '运行代码', category: '运行与调试', shortcut: 'Ctrl+Enter',
        action: () => this.callbacks.onRunCode() },
      { id: 'builtin.build', title: '构建 / 打包', category: '运行与调试',
        action: () => this.callbacks.onBuildCode() },
      { id: 'builtin.run_config', title: '运行配置', category: '运行与调试',
        action: () => this.callbacks.onToggleRunConfigPanel() },
      { id: 'builtin.search', title: '查找与替换', category: '编辑', shortcut: 'Ctrl+F',
        action: () => this.callbacks.onToggleSearchBar() },
      { id: 'builtin.workspace_search', title: '项目全局搜索', category: '搜索',
        action: () => this.callbacks.onToggleWorkspaceSearchPanel() },
      { id: 'builtin.format', title: '格式化代码', category: '编辑',
        action: () => this.callbacks.onFormatCode() },
      { id: 'builtin.markdown', title: this.state.showMarkdownPreview ? '关闭 Markdown 预览' : 'Markdown 预览', category: '视图',
        action: () => this.callbacks.onToggleMarkdownPreview() },
      { id: 'builtin.plugins', title: '插件管理', category: '插件',
        action: () => this.callbacks.onOpenPlugins() },
      { id: 'builtin.artifacts', title: '导出编译产物', category: '运行与调试',
        action: () => this.callbacks.onOpenBuildArtifacts() },
      { id: 'builtin.templates', title: '从模板创建', category: '文件',
        action: () => this.callbacks.onOpenTemplateDialog() },
      { id: 'builtin.settings', title: '编辑器设置', category: '系统',
        action: () => this.callbacks.onOpenSettings() }
    ];
    this.state.extensionCommands.forEach((command: CommandDescriptor) => {
      items.push({
        id: 'plugin.' + command.id,
        title: command.title,
        category: '插件命令',
        action: () => this.callbacks.onExecuteExtensionCommand(command.id)
      });
    });
    return items;
  }

  @Builder
  commandPaletteSheet() {
    CommandPaletteSheet({
      theme: this.state.currentTheme,
      commands: this.buildPaletteCommands(),
      onSelect: (cmd: PaletteCommand) => {
        if (this.state.showCommandPalette) {
          this.callbacks.onToggleCommandPalette();
        }
        cmd.action();
      }
    })
  }

  @Builder
  markdownPreviewSheet() {
    Column() {
      MarkdownPreview({ markdown: this.state.content, theme: this.state.currentTheme })
        .width('100%').layoutWeight(1)
    }.width('100%').height('100%').backgroundColor(this.state.currentTheme.colors.background)
      .padding({ bottom: nativeBottomInset(this.getUIContext(), this.bottomRectHeight) })
  }

  @Builder
  runSettings() {
    Scroll() {
      RunConfigPanel({
        theme: this.state.currentTheme, runLanguage: this.state.runLanguage, runPreset: this.state.runPreset,
        runLanguageOptions: this.state.runLanguageOptions, runArgs: this.state.runArgs,
        runStdin: this.state.runStdin, runTimeoutMs: this.state.runTimeoutMs,
        onLanguageChange: (value: string) => this.callbacks.onRunLanguageChange(value),
        onPresetChange: (value: string) => this.callbacks.onRunPresetChange(value),
        onArgsChange: (value: string) => this.callbacks.onRunArgsChange(value),
        onStdinChange: (value: string) => this.callbacks.onRunStdinChange(value),
        onTimeoutChange: (value: string) => this.callbacks.onRunTimeoutChange(value)
      })
    }.width('100%').padding({
      left: 16,
      right: 16,
      top: 16,
      bottom: 16 + nativeBottomInset(this.getUIContext(), this.bottomRectHeight)
    })
  }

  /** 应用沙箱路径对用户没有意义，只展示工作区名称 */
  private workspaceName(): string {
    const path = this.state.workspacePath.replace(/\/+$/, '');
    if (!path.startsWith('/') && !path.startsWith('file:') || path.endsWith('/files/codes')) {
      return '应用内工作区';
    }
    const name = path.substring(path.lastIndexOf('/') + 1);
    try {
      return decodeURIComponent(name);
    } catch (_) {
      return name;
    }
  }

  /** 文件所在子目录（相对工作区）；位于根目录时返回空串 */
  private relativeFolder(path: string): string {
    const root = this.state.workspacePath.replace(/\/+$/, '') + '/';
    const folder = path.substring(0, path.lastIndexOf('/') + 1);
    if (folder.startsWith(root)) {
      return folder.substring(root.length).replace(/\/$/, '');
    }
    return '';
  }

  build() {
    WithTheme({ colorMode: isLightTheme(this.state.currentTheme) ?
      ThemeColorMode.LIGHT : ThemeColorMode.DARK }) {
      Stack() {
        NativePage({ title: this.pageTitle(), showBack: false,
          theme: this.state.currentTheme, pageBackground: this.pageBackground(),
          menus: this.headerMenuItems(), legacyActions: () => { this.legacyActions(); },
          scrollControllers: () => this.pageScrollers(),
          content: () => { this.workspace(); } })
        // A local origin serves only packaged runtimes; user code runs in a worker.
        Web({ src: `${LOCAL_RUNTIME_ORIGIN}index.html`, controller: this.webController })
          .javaScriptAccess(true)
          .domStorageAccess(false)
          .fileAccess(false)
          .onInterceptRequest((event) => LocalRuntimeAssets.respond(event.request.getRequestUrl()))
          .width(1).height(1).opacity(0).hitTestBehavior(HitTestMode.None)
          .onConsole(() => true)
      }
      .width('100%').height('100%')
      .backgroundColor(this.pageBackground())
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
      .bindSheet(this.state.showRunConfigPanel, this.runSettings, {
        title: { title: '运行配置' }, height: SheetSize.FIT_CONTENT,
        backgroundColor: this.state.currentTheme.colors.background,
        onDisappear: () => {
          if (this.state.showRunConfigPanel) { this.callbacks.onToggleRunConfigPanel(); }
        }
      })
      .bindSheet(this.compact && this.state.showMarkdownPreview, this.markdownPreviewSheet, {
        title: { title: 'Markdown 预览' }, height: SheetSize.LARGE,
        backgroundColor: this.state.currentTheme.colors.background,
        onDisappear: () => {
          if (this.state.showMarkdownPreview) { this.callbacks.onToggleMarkdownPreview(); }
        }
      })
      .bindSheet(this.state.showCommandPalette, this.commandPaletteSheet, {
        title: { title: '命令面板' }, height: SheetSize.LARGE,
        backgroundColor: this.state.currentTheme.colors.background,
        onDisappear: () => {
          if (this.state.showCommandPalette) { this.callbacks.onToggleCommandPalette(); }
        }
      })
    }
  }
}
