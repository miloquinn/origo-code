import { HdsTabs, HdsTabsController, HdsNavigationMenuItemOptions, hdsMaterial } from '@kit.UIDesignKit';
import { ComponentContent } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { EditorState, EditorCallbacks } from './ResponsiveLayout';
import { NativePage } from '../NativePage';
import { SettingsContent } from '../SettingsContent';
import { NativeUIService } from '../../services/NativeUIService';
import { CodeEditorView } from '../CodeEditorView';
import { RunConfigPanel } from '../RunConfigPanel';
import { WorkspaceSearchPanel } from '../WorkspaceSearchPanel';
import { NativeFileTabBar, NativeFileTab } from '../NativeFileTabBar';
import { WorkspaceMenuParams, workspaceActionsMenu } from '../NativeWorkspaceMenu';
import { FileItem } from '../../services/FileManagerService';
import { FileTab } from '../../models/FileTabModel';
import { WorkspaceSearchResult } from '../../models/WorkspaceSearchModel';
import { webview } from '@kit.ArkWeb';

@Component
export struct NativeWorkspace {
  @Prop @Watch('syncConsole') state: EditorState;
  @Prop callbacks: EditorCallbacks;
  @Prop compact: boolean = true;
  webController: webview.WebviewController = new webview.WebviewController();
  @State activeSection: number = 0;
  @State fileQuery: string = '';
  @State showRunHistory: boolean = false;
  private consoleWasVisible: boolean = false;
  private consoleLogCount: number = 0;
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

  private selectSection(index: number): void {
    if (index !== this.activeSection) {
      this.activeSection = index;
      if (this.modernTabs) { this.modernTabs.changeIndex(index); }
      else { this.legacyTabs.changeIndex(index); }
    }
    if (index !== 2 && this.state.showConsole) { this.callbacks.onCloseConsole(); }
  }

  private pageBackground(): string {
    return !this.compact || this.activeSection === 0 ?
      this.state.currentTheme.editor.background : this.state.currentTheme.colors.background;
  }

  private floatingContentInset(): number {
    return this.compact && NativeUIService.hasFloatingTabs() ? 96 : 0;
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
    return [
      { content: { icon: $r('sys.symbol.save'), label: '保存', componentId: 'workspace-save',
        action: () => this.callbacks.onSaveFile() } },
      { content: { icon: $r('sys.symbol.play_fill'), label: this.state.isExecutingCode ? '正在运行' : '运行',
        componentId: 'workspace-run', isEnabled: !this.state.isExecutingCode,
        action: () => this.callbacks.onRunCode() } },
      { content: { icon: $r('sys.symbol.more'), label: '更多', componentId: 'workspace-more',
        action: () => this.openActionsMenu() } }
    ];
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
      MenuItem({ content: '重命名' }).onClick(() => this.callbacks.onRenameFile(file))
      MenuItem({ content: '删除' }).onClick(() => this.callbacks.onDeleteFile(file))
    }
  }

  @Builder
  legacyActions() {
    Row({ space: 8 }) {
      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.save')).fontSize(22).fontColor([this.state.currentTheme.colors.text])
      }
        .id('workspace-save').width(40).height(40).backgroundColor(Color.Transparent)
        .accessibilityText('保存')
        .onClick(() => this.callbacks.onSaveFile())
      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.play_fill')).fontSize(22).fontColor([this.state.currentTheme.colors.primary])
      }
        .id('workspace-run').width(40).height(40).backgroundColor(Color.Transparent)
        .accessibilityText(this.state.isExecutingCode ? '正在运行' : '运行')
        .enabled(!this.state.isExecutingCode)
        .onClick(() => this.callbacks.onRunCode())
      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.more')).fontSize(22).fontColor([this.state.currentTheme.colors.text])
      }
        .id('workspace-more').width(40).height(40).backgroundColor(Color.Transparent)
        .accessibilityText('更多')
        .bindMenu(this.actionsMenu)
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
        .backgroundColor(this.state.currentTheme.colors.background)
        .onChange((value: string) => this.callbacks.onSearchChange(value))
        .onSubmit(() => this.callbacks.onPerformSearch())
      Row({ space: 8 }) {
        TextInput({ text: this.state.replaceText, placeholder: '替换为' })
          .layoutWeight(1).height(40).fontColor(this.state.currentTheme.colors.text)
          .backgroundColor(this.state.currentTheme.colors.background)
          .onChange((value: string) => this.callbacks.onReplaceChange(value))
        Button('替换').height(40).fontSize(12).onClick(() => this.callbacks.onReplaceCurrent())
        Button('全部').height(40).fontSize(12).onClick(() => this.callbacks.onReplaceAll())
      }
      Row({ space: 8 }) {
        Text(this.state.searchResults.length > 0 ?
          `${this.state.currentSearchIndex + 1} / ${this.state.searchResults.length}` : '无匹配')
          .fontSize(12).fontColor(this.state.currentTheme.colors.textSecondary)
        Blank()
        Button('查找').height(32).fontSize(12).onClick(() => this.callbacks.onPerformSearch())
        Button('上一处').height(32).fontSize(12).onClick(() => this.callbacks.onPrevSearch())
        Button('下一处').height(32).fontSize(12).onClick(() => this.callbacks.onNextSearch())
        Button('完成').height(32).fontSize(12).onClick(() => this.callbacks.onCloseSearchBar())
      }
    }
    .padding(12).width('100%').backgroundColor(this.state.currentTheme.colors.surface)
  }

  @Builder
  editorStatus() {
    Row({ space: 8 }) {
      Text(this.state.language.toUpperCase()).fontSize(11).fontColor(this.state.currentTheme.colors.textSecondary)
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
      CodeEditorView({
        content: this.state.content, documentId: this.state.currentTabId, language: this.state.language,
        fontSize: this.state.fontSize, lineHeight: this.state.lineHeight, showLineNumbers: this.state.showLineNumbers,
        bottomInset: this.floatingContentInset(),
        textColor: this.state.currentTheme.editor.text, bgColor: this.state.currentTheme.editor.background,
        lineNumberColor: this.state.currentTheme.editor.lineNumber, caretColor: this.state.currentTheme.editor.cursor,
        keywordColor: this.state.currentTheme.syntax.keyword, stringColor: this.state.currentTheme.syntax.string,
        commentColor: this.state.currentTheme.syntax.comment, numberColor: this.state.currentTheme.syntax.number,
        functionColor: this.state.currentTheme.syntax.function, operatorColor: this.state.currentTheme.syntax.operator,
        typeColor: this.state.currentTheme.syntax.type,
        onChange: (value: string) => this.callbacks.onContentChange(value)
      }).layoutWeight(1).width('100%').key(this.state.currentTabId)
      if (this.floatingContentInset() === 0) {
        this.editorStatus()
      }
    }
    .width('100%').height('100%').backgroundColor(this.state.currentTheme.editor.background)
  }

  private filteredFiles(): FileItem[] {
    const query = this.fileQuery.trim().toLowerCase();
    return this.state.internalFiles.filter((file: FileItem) => file.name.toLowerCase().includes(query));
  }

  @Builder
  files() {
    Column({ space: 12 }) {
      Row() {
        Text('工作区').fontSize(20).fontWeight(FontWeight.Medium).fontColor(this.state.currentTheme.colors.text)
        Blank()
        Button('打开').height(36).fontSize(12).onClick(() => this.callbacks.onOpenWorkspace())
        Button('新建').height(36).fontSize(12).margin({ left: 8 }).onClick(() => this.callbacks.onNewFile())
      }.width('100%')
      Text(this.state.workspacePath || '应用内文件').fontSize(12)
        .fontColor(this.state.currentTheme.colors.textSecondary).maxLines(2).width('100%')
      Search({ value: this.fileQuery, placeholder: '搜索文件名' }).height(40)
        .fontColor(this.state.currentTheme.colors.text).backgroundColor(this.state.currentTheme.colors.surface)
        .onChange((value: string) => { this.fileQuery = value; })
      if (this.filteredFiles().length === 0) {
        Column({ space: 12 }) {
          Text(this.fileQuery ? '没有匹配的文件' : '从一个文件开始').fontSize(18)
            .fontColor(this.state.currentTheme.colors.text)
          Text(this.fileQuery ? '试试其他名称' : '创建文件，或打开设备中的工作区')
            .fontSize(13).fontColor(this.state.currentTheme.colors.textSecondary)
          Button('新建文件').onClick(() => this.callbacks.onNewFile())
        }.layoutWeight(1).width('100%').justifyContent(FlexAlign.Center)
      } else {
        List({ space: 4 }) {
          ForEach(this.filteredFiles(), (file: FileItem) => {
            ListItem() {
              Row({ space: 12 }) {
                Text(file.isDirectory ? '目录' : (file.name.split('.').pop() || '文件').toUpperCase())
                  .fontSize(10).fontColor(this.state.currentTheme.colors.primary).width(38).maxLines(1)
                Column({ space: 4 }) {
                  Text(file.name).fontSize(15).fontColor(this.state.currentTheme.colors.text).maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(file.path).fontSize(11).fontColor(this.state.currentTheme.colors.textSecondary)
                    .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                }.layoutWeight(1).alignItems(HorizontalAlign.Start)
              }.width('100%').padding(12).borderRadius(12)
              .backgroundColor(file.path === this.state.filePath ? this.state.currentTheme.colors.surface : Color.Transparent)
            }
            .onClick(() => {
              if (!file.isDirectory) { this.callbacks.onFileClick(file); this.selectSection(0); }
            })
            .bindContextMenu(() => { this.fileMenu(file); }, ResponseType.LongPress)
          }, (file: FileItem) => file.path)
        }.layoutWeight(1).width('100%').scrollBar(BarState.Auto)
          .contentEndOffset(this.floatingContentInset())
      }
    }
    .padding(16).width('100%').height('100%').alignItems(HorizontalAlign.Start)
    .backgroundColor(this.state.currentTheme.colors.background)
  }

  @Builder
  console() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        if (!this.compact) {
          Text('控制台').fontSize(20).fontWeight(FontWeight.Medium).fontColor(this.state.currentTheme.colors.text)
        }
        Blank()
        Button('复制').fontSize(12).height(36).onClick(() => this.callbacks.onCopyConsole())
        Button('清空').fontSize(12).height(36).onClick(() => this.callbacks.onClearConsole())
        if (this.state.runHistory.length > 0) {
          Button('历史').fontSize(12).height(36).onClick(() => { this.showRunHistory = !this.showRunHistory; })
        }
        if (!this.compact) {
          Button('收起').fontSize(12).height(36).onClick(() => this.callbacks.onCloseConsole())
        }
      }.width('100%')
      if (this.showRunHistory) {
        Scroll() {
          Column({ space: 8 }) {
            ForEach(this.state.runHistory, (run: string, index: number) => {
              Text(run).fontSize(12).fontColor(this.state.currentTheme.colors.textSecondary).width('100%')
            }, (run: string, index: number) => `${index}:${run}`)
          }.width('100%')
        }.width('100%').constraintSize({ maxHeight: 120 })
      }
      if (this.state.isExecutingCode) {
        Row({ space: 8 }) {
          LoadingProgress().width(20).height(20)
          Text('正在运行…').fontSize(13).fontColor(this.state.currentTheme.colors.textSecondary)
        }.width('100%')
      } else if (this.state.lastRunLanguage) {
        Text(`${this.state.lastRunLanguage} · ${this.state.lastRunMode} · ${this.state.lastRunDurationMs} ms · 退出码 ${this.state.lastRunExitCode}`)
          .fontSize(12).fontColor(this.state.currentTheme.colors.textSecondary).width('100%')
      }
      if (this.state.consoleLogs.length === 0) {
        Column({ space: 12 }) {
          Text('运行结果会显示在这里').fontSize(15).fontColor(this.state.currentTheme.colors.textSecondary)
          Button('运行当前文件').enabled(!this.state.isExecutingCode).onClick(() => this.callbacks.onRunCode())
        }.layoutWeight(1).width('100%').justifyContent(FlexAlign.Center)
      } else {
        List({ space: 6, scroller: this.consoleScroller }) {
          ForEach(this.state.consoleLogs, (log: string, index: number) => {
            ListItem() {
              Text(log).fontFamily('monospace').fontSize(13).width('100%')
                .fontColor(log.startsWith('[Error]') ? this.state.currentTheme.colors.error : this.state.currentTheme.colors.text)
                .textSelectable(TextSelectableMode.SELECTABLE_FOCUSABLE)
            }
          }, (log: string, index: number) => `${index}:${log}`)
        }.layoutWeight(1).width('100%').scrollBar(BarState.Auto)
          .contentEndOffset(this.floatingContentInset())
          .onAppear(() => { this.consoleScroller.scrollEdge(Edge.Bottom); })
      }
    }.width('100%').height('100%').padding(16).backgroundColor(this.state.currentTheme.colors.background)
  }

  @Builder
  sections() {
    TabContent() {
      Column() { this.editor() }.width('100%').height('100%')
        .backgroundColor(this.state.currentTheme.editor.background)
    }
      .tabBar(BottomTabBarStyle.of($r('app.media.nav_editor'), '编辑')
        .iconStyle({ selectedColor: this.state.currentTheme.colors.primary, unselectedColor: this.state.currentTheme.colors.textSecondary })
        .labelStyle({ selectedColor: this.state.currentTheme.colors.primary, unselectedColor: this.state.currentTheme.colors.textSecondary }))
    TabContent() {
      Column() { this.files() }.width('100%').height('100%')
        .backgroundColor(this.state.currentTheme.colors.background)
    }
      .tabBar(BottomTabBarStyle.of($r('app.media.nav_files'), '文件')
        .iconStyle({ selectedColor: this.state.currentTheme.colors.primary, unselectedColor: this.state.currentTheme.colors.textSecondary })
        .labelStyle({ selectedColor: this.state.currentTheme.colors.primary, unselectedColor: this.state.currentTheme.colors.textSecondary }))
    TabContent() {
      Column() { this.console() }.width('100%').height('100%')
        .backgroundColor(this.state.currentTheme.colors.background)
    }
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
        .width('100%').height('100%').backgroundColor(this.pageBackground())
      } else {
        Tabs({ barPosition: BarPosition.End, index: this.activeSection, controller: this.legacyTabs }) {
          this.sections()
        }
        .onChange((index: number) => this.selectSection(index))
        .scrollable(false).barMode(BarMode.Fixed).animationDuration(200)
        .barBackgroundColor(this.state.currentTheme.colors.surface).width('100%').height('100%')
      }
    } else {
      Row() {
        if (this.state.showFileBrowser) {
          Column() { this.files() }.width(280).height('100%')
          Divider().vertical(true).color(this.state.currentTheme.colors.border)
        }
        Column() {
          Column() { this.editor() }.layoutWeight(1).width('100%')
          if (this.state.showConsole) {
            Divider().color(this.state.currentTheme.colors.border)
            Column() { this.console() }.height(240).width('100%')
          }
        }.layoutWeight(1).height('100%')
      }.width('100%').height('100%')
    }
  }

  @Builder
  runSettings() {
    Scroll() {
      RunConfigPanel({
        theme: this.state.currentTheme, runLanguage: this.state.runLanguage, runPreset: this.state.runPreset,
        runLanguageOptions: this.state.runLanguageOptions, runArgs: this.state.runArgs,
        runStdin: this.state.runStdin, runTimeoutMs: this.state.runTimeoutMs, forceRemoteForJs: this.state.forceRemoteForJs,
        onLanguageChange: (value: string) => this.callbacks.onRunLanguageChange(value),
        onPresetChange: (value: string) => this.callbacks.onRunPresetChange(value),
        onArgsChange: (value: string) => this.callbacks.onRunArgsChange(value),
        onStdinChange: (value: string) => this.callbacks.onRunStdinChange(value),
        onTimeoutChange: (value: string) => this.callbacks.onRunTimeoutChange(value),
        onToggleForceRemoteForJs: (value: boolean) => this.callbacks.onToggleForceRemoteForJs(value)
      })
    }.width('100%').padding(16)
  }

  build() {
    WithTheme({ colorMode: this.state.currentTheme.id === 'light' || this.state.currentTheme.id === 'harmony-light' ?
      ThemeColorMode.LIGHT : ThemeColorMode.DARK }) {
      Stack() {
        NativePage({ title: this.pageTitle(), showBack: false,
          theme: this.state.currentTheme, pageBackground: this.pageBackground(),
          menus: this.headerMenuItems(), legacyActions: () => { this.legacyActions(); },
          scrollControllers: () => this.compact && this.activeSection === 3 ? [this.settingsScroller] : [],
          content: () => { this.workspace(); } })
        // This offscreen Web is the existing local JavaScript runner, not the editor UI.
        Web({ src: 'about:blank', controller: this.webController })
          .javaScriptAccess(true)
          .width(1).height(1).opacity(0).hitTestBehavior(HitTestMode.None)
          .onConsole((event) => {
            if (!event) { return false; }
            this.callbacks.onConsoleMessage(event.message.getMessage(), event.message.getMessageLevel());
            return true;
          })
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
    }
  }
}
