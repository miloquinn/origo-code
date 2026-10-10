/**
 * 响应式布局包装器
 * 一套原生工作区按窗口宽度切换页签与侧栏布局。
 */
import { FileItem } from '../../services/FileManagerService';
import { Theme } from '../../services/ThemeService';
import { FileTab } from '../../models/FileTabModel';
import { WorkspaceSearchResult } from '../../models/WorkspaceSearchModel';
import webview from '@ohos.web.webview';
import { NativeWorkspace } from './NativeWorkspace';
import { CommandDescriptor } from '../../core/extensions/CommandRegistry';

// 编辑器状态接口
export interface EditorState {
  extensionCommands: CommandDescriptor[];
  // 多标签状态
  tabs: FileTab[];
  currentTabId: string;
  showFileBrowser: boolean;
  sidebarWidth: number;
  internalFiles: FileItem[];
  workspacePath: string;

  // 移动端状态
  showLeftDrawer: boolean;
  showRightDrawer: boolean;
  showTabManager: boolean;

  // 运行控制台状态
  showConsole: boolean;
  consoleLogs: string[];
  isExecutingCode: boolean;
  showRunConfigPanel: boolean;
  runLanguage: string;
  runPreset: string;
  runLanguageOptions: string[];
  runStdin: string;
  runArgs: string;
  runTimeoutMs: number;
  forceRemoteForJs: boolean;
  showWorkspaceSearchPanel: boolean;
  workspaceSearchQuery: string;
  workspaceSearchResults: WorkspaceSearchResult[];
  isWorkspaceSearching: boolean;
  lastRunDurationMs: number;
  lastRunExitCode: number;
  lastRunLanguage: string;
  lastRunMode: string;
  runHistory: string[];

  // 编辑器状态
  content: string;
  fileName: string;
  isModified: boolean;
  language: string;
  lineCount: number;
  filePath: string;

  // UI 状态
  currentTheme: Theme;
  showSearchBar: boolean;
  searchText: string;
  replaceText: string;
  searchResults: number[];
  currentSearchIndex: number;
  fontSize: number;
  lineHeight: number;
  showLineNumbers: boolean;

  // 避让区高度
  topRectHeight: number;
  bottomRectHeight: number;

}

// 回调函数接口
export interface EditorCallbacks {
  onExecuteExtensionCommand: (id: string) => void;
  // 文件操作
  onFileClick: (file: FileItem) => void;
  onNewFile: () => void;
  onRenameFile: (file: FileItem) => void;
  onDeleteFile: (file: FileItem) => void;

  // 标签操作
  onTabClick: (tabId: string) => void;
  onTabClose: (tabId: string) => void;
  onNewTab: () => void;

  // 工具栏操作
  onToggleFileBrowser: () => void;
  onOpenSettings: () => void;
  onEditorPreferencesChange: () => void;
  onRunCode: () => void;
  onToggleRunConfigPanel: () => void;
  onRunLanguageChange: (language: string) => void;
  onRunPresetChange: (preset: string) => void;
  onRunStdinChange: (value: string) => void;
  onRunArgsChange: (value: string) => void;
  onRunTimeoutChange: (value: string) => void;
  onToggleForceRemoteForJs: (isOn: boolean) => void;
  onToggleWorkspaceSearchPanel: () => void;
  onWorkspaceSearchQueryChange: (value: string) => void;
  onWorkspaceSearchPerform: () => void;
  onWorkspaceSearchOpenResult: (result: WorkspaceSearchResult) => void;
  onFormatCode: () => void;
  onToggleSearchBar: () => void;
  onOpenTemplateDialog: () => void;
  onSaveFile: () => void;
  onOpenFile: () => void;
  onOpenWorkspace: () => void;
  onImportFile: () => void;
  onExportFile: () => void;

  // 搜索操作
  onSearchChange: (value: string) => void;
  onReplaceChange: (value: string) => void;
  onPerformSearch: () => void;
  onNextSearch: () => void;
  onPrevSearch: () => void;
  onReplaceCurrent: () => void;
  onReplaceAll: () => void;
  onCloseSearchBar: () => void;

  // 编辑器操作
  onContentChange: (content: string) => void;

  // 控制台操作
  onToggleConsole: () => void;
  onCloseConsole: () => void;
  onClearConsole: () => void;
  onCopyConsole: () => void;
  onConsoleMessage: (message: string, level: number) => void;

  // 移动端抽屉操作
  onToggleLeftDrawer: (show: boolean) => void;
  onToggleRightDrawer: (show: boolean) => void;
  onToggleTabManager: (show: boolean) => void;

  // 菜单操作
  onMenuAction: (action: string) => void;
}

@Component
export struct ResponsiveLayout {
  @State compact: boolean = true;
  @State windowWidth: number = 0;

  // 编辑器状态和回调
  @Prop state: EditorState;
  @Prop callbacks: EditorCallbacks;
  // Native controllers are identities; copying them through @Prop invalidates the binding.
  webController: webview.WebviewController = new webview.WebviewController();

  build() {
    Column() {
      NativeWorkspace({
        state: this.state,
        callbacks: this.callbacks,
        webController: this.webController,
        compact: this.compact,
        windowWidth: this.windowWidth
      })
    }.width('100%').height('100%')
    .onAreaChange((_old: Area, area: Area) => {
      this.windowWidth = Number(area.width);
      const compact = Number(area.width) < 840;
      if (compact !== this.compact) {
        this.compact = compact;
        if (!compact && !this.state.showFileBrowser) { this.callbacks.onToggleFileBrowser(); }
      }
    })
  }
}
