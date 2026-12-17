import { DocumentStore } from '../core/document/DocumentStore';
import { DocumentSnapshot } from '../core/document/TextDocument';
import { ExtensionHost } from '../core/extensions/ExtensionHost';
import { ExtensionWorkspace, ExtensionContext } from '../core/extensions/ExtensionApi';
import { CommandDescriptor } from '../core/extensions/CommandRegistry';
import { TextToolsExtension } from '../extensions/TextToolsExtension';
import { ImportedExtension } from '../core/plugins/ImportedExtension';
import { InstalledPlugin, PluginInvocation, PluginRunResult, PluginRunner } from '../core/plugins/PluginProtocol';
import { PluginStore } from '../services/PluginStore';
import { PluginArtifactsService } from '../services/PluginArtifactsService';
import { LOCAL_RUNTIME_ORIGIN } from '../services/LocalRuntimeAssets';
import { BusinessError } from '@kit.BasicServicesKit';
/**
 * xxCode 主编辑器页面
 * 简化版代码编辑器，支持新建、打开、保存文件
 */
import { router, window } from '@kit.ArkUI';
import { picker } from '@kit.CoreFileKit';
import { fileIo } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { preferences } from '@kit.ArkData';
import pasteboard from '@ohos.pasteboard';
import { ThemeService, Theme } from '../services/ThemeService';
import { BreakpointService, Breakpoint } from '../services/BreakpointService';
import { CodeFormatterService } from '../services/CodeFormatterService';
import { FileManagerService, FileItem } from '../services/FileManagerService';
import { CodeExecutionService } from '../services/LocalCodeExecutionService';
import { SearchService, SearchOptions, SearchResult } from '../services/SearchService';
import { LanguageRegistryService } from '../services/LanguageRegistryService';
import { FileTab } from '../models/FileTabModel';
import { WorkspaceSearchResult } from '../models/WorkspaceSearchModel';
import { CodeTemplate, CodeTemplateData } from '../models/CodeTemplateModel';
import { NewFileDialog } from '../components/NewFileDialog';
import { TemplateDialog } from '../components/TemplateDialog';
import { LetterDialog } from '../components/LetterDialog';
import { RatingPromptOverlay } from '../components/RatingPromptOverlay';
import { RatingPromptManager, RATING_PROMPT_VISIBLE_KEY } from '../services/RatingPromptManager';
import { nativeSpringCurve } from '../components/NativeUIPrimitives';
import { ResponsiveLayout, EditorState, EditorCallbacks } from '../components/layouts/ResponsiveLayout';
import { EditorControllerBridge, SearchMatchSpan } from '../components/CodeEditorView';
import { DraftSessionService, DraftTabEntry, DraftSessionSnapshot } from '../services/DraftSessionService';
import webview from '@ohos.web.webview';

interface WindowBackgroundSetter {
  setWindowBackgroundColor?: (color: string) => void;
}

// 保存对话框参数
interface SaveDialogOptions {
  newFileNames: string[]
  fileSuffixChoices?: string[]
}

interface RecentFileEntry {
  name: string;
  path: string;
  lastOpened: number;
}

@Entry
@Component
struct CodeEditor {
  // 多标签状态
  @State tabs: FileTab[] = [];
  @State currentTabId: string = '';
  @State showFileBrowser: boolean = true;
  @State sidebarWidth: number = 200; // 侧边栏宽度
  @State internalFiles: FileItem[] = [];
  
  // 移动端状态
  @State isMobileMode: boolean = false;
  @State showLeftDrawer: boolean = false;
  @State showRightDrawer: boolean = false;
  @State showTabManager: boolean = false;
  
  // 运行控制台状态
  @State showConsole: boolean = false;
  @State consoleLogs: string[] = [];
  @State isExecutingCode: boolean = false; // 代码执行中状态
  @State showRunConfigPanel: boolean = false;
  @State runLanguage: string = 'auto';
  @State runPreset: string = 'standard';
  @State runLanguageOptions: string[] = [];
  @State runStdin: string = '';
  @State runArgs: string = '';
  @State runTimeoutMs: number = 15000;
  @State showWorkspaceSearchPanel: boolean = false;
  @State workspaceSearchQuery: string = '';
  @State workspaceSearchResults: WorkspaceSearchResult[] = [];
  @State isWorkspaceSearching: boolean = false;
  @State lastRunDurationMs: number = 0;
  @State lastRunExitCode: number = 0;
  @State lastRunLanguage: string = '';
  @State lastRunMode: string = '';
  @State runHistory: string[] = [];
  private webController: webview.WebviewController = new webview.WebviewController();
  private codeExecutionService: CodeExecutionService = CodeExecutionService.getInstance();
  
  // 编辑器状态（当前标签）
  @State content: string = '';
  @State fileName: string = '未命名';
  @State filePath: string = '';
  @State isModified: boolean = false;
  @State language: string = 'text';
  @State lineCount: number = 1;
  @State cursorLine: number = 1;
  @State cursorColumn: number = 1;
  
  // UI 状态
  @State currentTheme: Theme = ThemeService.getInstance().getCurrentTheme();
  @State currentBreakpoint: Breakpoint = 'sm';
  @State showFileTypeMenu: boolean = false;
  @State fontSize: number = 14; // 字体大小
  @State lineHeight: number = 22; // 行高
  @State showLineNumbers: boolean = true; // 是否显示行号
  @State wordWrap: boolean = false;
  @State showMarkdownPreview: boolean = false;
  @State workspacePath: string = '';
  
  // 搜索替换状态
  @State showCommandPalette: boolean = false;
  @State showSearchBar: boolean = false;
  @State searchText: string = '';
  @State replaceText: string = '';
  @State searchResults: number[] = []; // 匹配的位置
  @State searchMatchSpans: SearchMatchSpan[] = [];
  @State currentSearchIndex: number = -1;
  
  // 键盘状态
  @State isCtrlPressed: boolean = false;
  @State isAltPressed: boolean = false;
  @State isShiftPressed: boolean = false;

  // 用于强制刷新布局的计数器
  @State layoutRefreshCounter: number = 0;
  @StorageProp(RATING_PROMPT_VISIBLE_KEY) ratingPromptVisible: boolean = false;
  
  // 对话框控制器
  private newFileDialogController: CustomDialogController = new CustomDialogController({
    builder: NewFileDialog({
      theme: this.currentTheme,
      bgColor: this.currentTheme.colors.surface,
      inputBgColor: this.currentTheme.colors.background,
      textColor: this.currentTheme.colors.text,
      secondaryTextColor: this.currentTheme.colors.textSecondary,
      primaryColor: this.currentTheme.colors.primary,
      titleText: '新建文件',
      confirmText: '创建',
      initialName: '',
      placeholderText: '例如: test.js',
      onConfirm: (fileName: string) => {
        this.handleCreateFile(fileName);
      }
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true
  });
  
  private templateDialogController: CustomDialogController = new CustomDialogController({
    builder: TemplateDialog({
      theme: this.currentTheme,
      bgColor: this.currentTheme.colors.surface,
      textColor: this.currentTheme.colors.text,
      primaryColor: this.currentTheme.colors.primary,
      onConfirm: (template: CodeTemplate) => {
        this.insertTemplate(template);
      }
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true
  });

  private letterDialogController: CustomDialogController = new CustomDialogController({
    builder: LetterDialog({
      theme: this.currentTheme,
      bgColor: this.currentTheme.colors.surface,
      textColor: this.currentTheme.colors.text,
      accentColor: this.currentTheme.colors.primary,
      onConfirm: () => {
        this.markLetterShown();
      }
    }),
    autoCancel: false,
    alignment: DialogAlignment.Center,
    customStyle: true
  });

  private renameDialogController: CustomDialogController = new CustomDialogController({
    builder: NewFileDialog({
      theme: this.currentTheme,
      bgColor: this.currentTheme.colors.surface,
      inputBgColor: this.currentTheme.colors.background,
      textColor: this.currentTheme.colors.text,
      secondaryTextColor: this.currentTheme.colors.textSecondary,
      primaryColor: this.currentTheme.colors.primary,
      titleText: '重命名',
      confirmText: '保存',
      initialName: '',
      placeholderText: '例如: main.ts',
      onConfirm: (fileName: string) => {
        this.handleRenameFile(this.renameTargetFile, fileName);
      }
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center,
    customStyle: true
  });

  @State renameTargetFile: FileItem | null = null;
  
  // 避让区高度
  @StorageProp('topRectHeight') topRectHeight: number = 0;
  @StorageProp('bottomRectHeight') bottomRectHeight: number = 0;

  private context: common.UIAbilityContext | null = null;
  private themeService: ThemeService = ThemeService.getInstance();
  private breakpointService: BreakpointService = BreakpointService.getInstance();
  private formatterService: CodeFormatterService = CodeFormatterService.getInstance();
  private searchService: SearchService = SearchService.getInstance();
  private languageRegistry: LanguageRegistryService = LanguageRegistryService.getInstance();
  private fileManager: FileManagerService = FileManagerService.getInstance();
  private removeThemeListener?: () => void;
  private removeBreakpointListener?: () => void;
  private extensionHost?: ExtensionHost;
  private pluginStore: PluginStore = PluginStore.getInstance();
  private pluginArtifacts: PluginArtifactsService = PluginArtifactsService.getInstance();
  private draftService: DraftSessionService = DraftSessionService.getInstance();
  private editorBridge: EditorControllerBridge = new EditorControllerBridge();
  private targetDirForNewEntry: string = '';
  private newFolderDialogController?: CustomDialogController;
  private importedExtensionIds: string[] = [];
  private removePluginListener?: () => void;
  @State extensionCommands: CommandDescriptor[] = [];

  async aboutToAppear() {
    this.context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    
    // 初始化文件管理器（异步）
    if (this.context) {
      try {
        this.draftService.init(this.context);
        this.pluginStore.init(this.context);
        this.pluginArtifacts.init(this.context);
      } catch (error) { this.showToast('读取插件失败：' + String(error)); }
      await this.fileManager.init(this.context);
      this.loadInternalFiles();
      this.workspacePath = this.fileManager.getWorkspacePath();
    }
    this.runLanguageOptions = ['auto', ...this.codeExecutionService.getSupportedLanguages()];
    this.loadRunConfigPreferences();
    this.initializeExtensions();
    this.refreshPluginContributions();
    this.removePluginListener?.();
    this.removePluginListener = this.pluginStore.subscribe(() => this.refreshPluginContributions());

    this.restoreDraftSession();
    this.handlePendingOpenFile();
    this.handlePendingTemplate();
    this.handlePendingWantUri();
    
    // 创建默认标签
    if (this.tabs.length === 0) {
      this.createNewTab();
    }
    
    // 注册断点系统
    this.initializeExtensions();
    this.breakpointService.register();
    this.currentBreakpoint = this.breakpointService.getCurrentBreakpoint();
    // 初始时根据当前断点立即应用布局，避免抽屉宽度为 0 导致无法显示
    this.applyResponsiveLayout(this.breakpointService.isMobile(), false);
    
    this.removeBreakpointListener?.();
    this.removeBreakpointListener = this.breakpointService.onChange((breakpoint: Breakpoint) => {
      this.currentBreakpoint = breakpoint;
      const newMobileMode = this.breakpointService.isMobile();
      this.applyResponsiveLayout(newMobileMode, true);
    });
    
    // 监听主题变化
    this.removeThemeListener?.();
    this.removeThemeListener = this.themeService.onThemeChange((theme: Theme) => {
      this.currentTheme = theme;
      this.updateSystemBarColor(theme);
    });

    // 初始化时设置状态栏颜色
    this.updateSystemBarColor(this.currentTheme);
    
    // 加载字体大小设置
    this.loadFontSize();

    // 首次进入编辑器显示致用户的一封信；若已展示过则执行低打扰概率性好评检查
    if (!this.showLetterIfNeeded()) {
      RatingPromptManager.shared.scheduleColdLaunchCheck(this.internalFiles.length);
    }
  }
  
  /**
   * 加载字体大小设置
   */
  private loadFontSize() {
    try {
      if (!this.context) return;
      const store = preferences.getPreferencesSync(this.context, { name: 'settings' });
      this.fontSize = store.getSync('fontSize', 14) as number;
      const storedLineHeight = store.getSync('lineHeight', this.fontSize + 8) as number;
      this.lineHeight = Math.max(this.fontSize + 4, storedLineHeight);
      this.showLineNumbers = store.getSync('showLineNumbers', true) as boolean;
      this.wordWrap = store.getSync('wordWrap', false) as boolean;
    } catch (e) {
      console.error('加载字体大小失败:', JSON.stringify(e));
    }
  }
  
  /**
   * 打开设置页面
   */
  private openSettings() {
    router.pushUrl({ url: 'pages/Settings' });
  }

  private showLetterIfNeeded(): boolean {
    try {
      if (!this.context) return false;
      const store = preferences.getPreferencesSync(this.context, { name: 'user_settings' });
      const shown = store.getSync('letter_shown', false) as boolean;
      if (!shown) {
        this.letterDialogController = new CustomDialogController({
          builder: LetterDialog({
            theme: this.currentTheme,
            bgColor: this.currentTheme.colors.surface,
            textColor: this.currentTheme.colors.text,
            accentColor: this.currentTheme.colors.primary,
            onConfirm: () => {
              this.markLetterShown();
            }
          }),
          autoCancel: false,
          alignment: DialogAlignment.Center,
          customStyle: true
        });
        this.letterDialogController.open();
        return true;
      }
      return false;
    } catch (e) {
      console.error('showLetterIfNeeded error:', JSON.stringify(e));
      return false;
    }
  }

  private markLetterShown() {
    try {
      if (!this.context) return;
      const store = preferences.getPreferencesSync(this.context, { name: 'user_settings' });
      store.putSync('letter_shown', true);
      store.flush();
    } catch (e) {
      console.error('markLetterShown error:', JSON.stringify(e));
    }
  }

  aboutToDisappear() {
    this.saveDraftSession(true);
    this.removePluginListener?.();
    this.removePluginListener = undefined;
    this.importedExtensionIds = [];
    this.extensionHost?.dispose();
    this.extensionHost = undefined;
    this.saveRunConfigPreferences();
    this.removeThemeListener?.();
    this.removeThemeListener = undefined;
    this.removeBreakpointListener?.();
    this.removeBreakpointListener = undefined;
    this.breakpointService.unregister();
  }
  
  onPageShow() {
    this.initializeExtensions();
    this.refreshPluginContributions();
    // 从设置页面返回时重新加载字体大小
    this.loadFontSize();
    // 处理待打开的文件和模板
    this.handlePendingOpenFile();
    this.handlePendingTemplate();
    this.handlePendingWantUri();
  }

  /**
   * 根据当前主题更新系统状态栏颜色
   */
  private updateSystemBarColor(theme: Theme) {
    try {
      if (!this.context) {
        return;
      }
      
      // 判断是否为深色主题
      const isDarkTheme = theme.id !== 'light' && theme.id !== 'harmony-light';
      
      window.getLastWindow(this.context).then((windowClass) => {
        const systemBarProperties: window.SystemBarProperties = {
          statusBarContentColor: isDarkTheme ? '#FFFFFF' : '#000000',
          navigationBarContentColor: isDarkTheme ? '#FFFFFF' : '#000000',
          statusBarColor: '#00000000',
          navigationBarColor: '#00000000'
        };
        
        windowClass.setWindowSystemBarProperties(systemBarProperties);
        const windowRef = windowClass as WindowBackgroundSetter;
        windowRef.setWindowBackgroundColor?.(theme.colors.background);
      }).catch((err: Error) => {
        console.error('Failed to get window:', err.message);
      });
    } catch (error) {
      console.error('Failed to update system bar color:', JSON.stringify(error));
    }
  }

  /**
   * 根据当前断点应用布局
   */
  private applyResponsiveLayout(isMobile: boolean, animate: boolean = false) {
    const update = () => {
      this.isMobileMode = isMobile;
      if (this.isMobileMode) {
        // 移动端：隐藏左侧栏，使用抽屉
        this.sidebarWidth = 0;
        this.showFileBrowser = false;
      } else {
        // 大屏：固定侧边栏
        this.sidebarWidth = 200;
        this.showFileBrowser = true;
      }
    };

    if (animate) {
      this.getUIContext().animateTo({
        curve: nativeSpringCurve()
      }, update);
    } else {
      update();
    }
  }

  /**
   * 新建文件
   */
  private newFile() {
    if (this.isModified) {
      // 提示保存
      this.showConfirmDialog('提示', '当前文件未保存，是否保存？', (index: number) => {
        if (index === 0) {
          // 不保存，直接新建
          this.resetEditor();
        } else if (index === 1) {
          // 先保存再新建
          this.saveFileAs().then(() => {
            this.resetEditor();
          });
        }
        // index === 2 取消，不做任何操作
      });
    } else {
      this.resetEditor();
    }
  }

  /**
   * 重置编辑器为空白状态
   */
  private resetEditor() {
    this.content = '';
    this.fileName = '未命名';
    this.filePath = '';
    this.isModified = false;
    this.language = 'text';
  }

  /**
   * 打开文件
   */
  private async openFile() {
    try {
      if (!this.context) {
        this.showToast('无法获取应用上下文');
        return;
      }

      const documentPicker = new picker.DocumentViewPicker(this.context);
      const result = await documentPicker.select({
        maxSelectNumber: 1
      });
      
      if (!result || result.length === 0) {
        return;
      }
      
      await this.openExternalUriInTab(result[0]);
    } catch (err) {
      const error = err as Error;
      console.error('打开文件失败:', error.message);
      this.showToast(`打开失败: ${error.message}`);
    }
  }

  /**
   * 打开工作区文件夹
   */
  private async openWorkspaceFolder() {
    try {
      if (!this.context) {
        this.showToast('无法获取应用上下文');
        return;
      }

      const documentPicker = new picker.DocumentViewPicker(this.context);
      let result: string[] = [];
      try {
        result = await documentPicker.select({
          selectMode: picker.DocumentSelectMode.FOLDER,
          maxSelectNumber: 1
        });
      } catch (_) {
        result = await documentPicker.select({ maxSelectNumber: 1 });
      }

      if (!result || result.length === 0) {
        return;
      }

      let targetPath = this.fileManager.resolveUriToPath(result[0]);
      try {
        const stat = fileIo.statSync(targetPath);
        if (!stat.isDirectory()) {
          targetPath = targetPath.substring(0, targetPath.lastIndexOf('/'));
        }
      } catch (e) {
        targetPath = targetPath.substring(0, targetPath.lastIndexOf('/'));
      }

      if (!targetPath) {
        this.showToast('无法解析文件夹路径');
        return;
      }

      this.fileManager.setWorkspaceDir(targetPath);
      this.workspacePath = this.fileManager.getWorkspacePath();
      this.loadInternalFiles();
      this.saveDraftSession();
      this.showToast('已打开工作区');
    } catch (err) {
      const error = err as Error;
      console.error('打开工作区失败:', error.message);
      this.showToast(`打开失败: ${error.message}`);
    }
  }

  /**
   * 保存文件（如果已有路径则直接保存，否则另存为）
   */
  private async saveFile() {
    if (this.filePath) {
      // 判断是内部文件还是外部文件
      if (this.filePath.startsWith(this.fileManager.getCodesDir())) {
        // 内部文件，直接保存
        try {
          this.fileManager.writeFile(this.filePath, this.content);
          this.isModified = false;
          this.saveCurrentTabState();
          this.showToast('保存成功');
          this.loadInternalFiles();
          RatingPromptManager.shared.recordPositiveAction();
          RatingPromptManager.shared.schedulePostActionCheck(this.internalFiles.length);
        } catch (e) {
          this.showToast('保存失败');
        }
      } else {
        // 外部文件，使用原有方法
        await this.saveToPath(this.filePath);
        RatingPromptManager.shared.recordPositiveAction();
        RatingPromptManager.shared.schedulePostActionCheck(this.internalFiles.length);
      }
    } else {
      // 如果没有文件路径，检查是否是未命名文件
      const baseName = this.stripExtension(this.fileName);
      const isUntitled = baseName === '未命名';
      if (isUntitled) {
        // 在工作区创建文件
        try {
          const saveFileName = this.fileName === '未命名' ? 'untitled.txt' : this.fileName;
          this.filePath = this.fileManager.createFile(saveFileName, this.content);
          this.isModified = false;
          this.saveCurrentTabState();
          this.showToast('保存成功');
          this.loadInternalFiles();
          RatingPromptManager.shared.recordPositiveAction();
          RatingPromptManager.shared.schedulePostActionCheck(this.internalFiles.length);
        } catch (e) {
          this.showToast('创建文件失败，请选择保存位置');
          await this.saveFileAs();
        }
      } else {
        // 其他情况使用另存为
        await this.saveFileAs();
      }
    }
  }

  /**
   * 另存为（调用系统文件选择器选择保存位置）
   */
  private async saveFileAs() {
    try {
      if (!this.context) {
        this.showToast('无法获取应用上下文');
        return;
      }

      const documentPicker = new picker.DocumentViewPicker(this.context);

      // 获取当前文件后缀，填充到文件格式列表，避免系统下拉为空
      const currentSuffix = this.getCurrentFileSuffix();
      const suffixWithoutDot = currentSuffix.replace(/^\./, '') || 'txt';
      const commonFormats: string[] = ['txt', 'md', 'json', 'js', 'ts', 'ets', 'html', 'css', 'scss', 'xml', 'yaml', 'yml', 'java', 'py', 'c', 'cpp', 'rs', 'go'];
      const fileSuffixChoices = [suffixWithoutDot, ...commonFormats.filter(ext => ext !== suffixWithoutDot)];
      // 预填名称带上当前后缀，让系统在切换格式时替换后缀而不是拼接
      const baseName = this.stripExtension(this.fileName === '未命名' ? '新文件' : this.fileName);
      const prefillName = suffixWithoutDot ? `${baseName}.${suffixWithoutDot}` : baseName;
      const saveOptions: SaveDialogOptions = {
        newFileNames: [prefillName],
        fileSuffixChoices: fileSuffixChoices
      };
      const result = await documentPicker.save(saveOptions);
      
      if (!result || result.length === 0) {
        return;
      }
      
      const saveUri = result[0];
      await this.saveToPath(saveUri);
      
      // 更新文件信息
      this.filePath = saveUri;
      this.fileName = this.extractFileName(saveUri);
      this.language = this.getLanguageFromFileName(this.fileName);
      // 同步更新到当前标签
      this.saveCurrentTabState();
      
    } catch (err) {
      const error = err as Error;
      console.error('保存文件失败:', error.message);
      this.showToast(`保存失败: ${error.message}`);
    }
  }


  /**
   * 导入外部文件到工作区并打开
   */
  private async importFileToWorkspace() {
    try {
      if (!this.context) {
        this.showToast('无法获取应用上下文');
        return;
      }

      const documentPicker = new picker.DocumentViewPicker(this.context);
      const result = await documentPicker.select({ maxSelectNumber: 10 });
      if (!result || result.length === 0) {
        return;
      }

      let imported = 0;
      for (const fileUri of result) {
        try {
          const file = fileIo.openSync(fileUri, fileIo.OpenMode.READ_ONLY);
          const stat = fileIo.statSync(file.fd);
          const buffer = new ArrayBuffer(stat.size);
          const readLen = fileIo.readSync(file.fd, buffer);
          fileIo.closeSync(file);

          const decoder = util.TextDecoder.create('utf-8', { ignoreBOM: true });
          const content = decoder.decodeToString(new Uint8Array(buffer.slice(0, readLen)));
          const fileName = this.extractFileName(fileUri);

          const targetPath = `${this.fileManager.getCodesDir()}/${fileName}`;
          this.fileManager.writeFile(targetPath, content);

          const fileItem: FileItem = {
            name: fileName,
            path: targetPath,
            isDirectory: false,
            size: stat.size,
            modifiedTime: Date.now()
          };
          this.openInternalFile(fileItem);
          imported++;
        } catch (innerErr) {
          console.error('导入单个文件失败:', JSON.stringify(innerErr));
        }
      }

      if (imported > 0) {
        this.loadInternalFiles();
        this.showToast(`已导入 ${imported} 个文件到工作区`);
      } else {
        this.showToast('导入失败');
      }
    } catch (e) {
      console.error('importFileToWorkspace error:', JSON.stringify(e));
      this.showToast('导入失败');
    }
  }

  /**
   * 保存到指定路径
   */
  private async saveToPath(uri: string) {
    try {
      // 将字符串转换为 Uint8Array
      const textEncoder = util.TextEncoder.create();
      const buffer: Uint8Array = textEncoder.encodeInto(this.content);

      // 写入文件
      const file = fileIo.openSync(uri, fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      fileIo.writeSync(file.fd, buffer.buffer);
      fileIo.closeSync(file);

      this.isModified = false;
      // 同步更新到当前标签
      this.saveCurrentTabState();
      this.showToast('保存成功');
    } catch (err) {
      const error = err as Error;
      console.error('保存失败详细信息:', JSON.stringify(err));
      throw new Error(`写入文件失败: ${error.message}`);
    }
  }

  /**
   * 从 URI 提取文件名（解码 URL 编码的中文）
   */
  private extractFileName(uri: string): string {
    const parts = uri.split('/');
    const encodedName = parts[parts.length - 1] || '未命名';
    try {
      // 解码 URL 编码的文件名（如 %E4%B8%AD%E6%96%87 -> 中文）
      return decodeURIComponent(encodedName);
    } catch (e) {
      return encodedName;
    }
  }

  /**
   * 获取当前文件后缀
   */
  private getCurrentFileSuffix(): string {
    if (this.fileName.includes('.')) {
      return '.' + this.fileName.split('.').pop();
    }
    return '.txt';
  }

  /** 去掉已有后缀，交由系统按所选格式追加 */
  private stripExtension(name: string): string {
    const lastDot = name.lastIndexOf('.');
    if (lastDot > 0) {
      return name.substring(0, lastDot);
    }
    return name;
  }

  /**
   * 从文件名获取语言类型
   */
  private getLanguageFromFileName(fileName: string): string {
    return this.languageRegistry.getLanguageFromFileName(fileName);
  }

  /**
   * 切换主题（带动画）
   */
  private cycleTheme() {
    this.getUIContext().animateTo({
      curve: nativeSpringCurve()
    }, () => {
      const nextTheme = this.themeService.getNextTheme();
      this.themeService.switchTheme(nextTheme.id);
      this.themeService.saveThemePreference(nextTheme.id);
    });
  }

  /**
   * 内容变化时的处理
   */
  private onContentChange(newContent: string) {
    this.content = newContent;
    this.isModified = true;
    // 更新行数
    this.lineCount = DocumentStore.getInstance().get(this.currentTabId)?.document.getLineCount() ??
      newContent.split('\n').length;
    // 保存到当前标签
    this.saveCurrentTabState();
    this.saveDraftSession();
  }

  private initializeExtensions(): void {
    if (this.extensionHost) { return; }
    const workspace: ExtensionWorkspace = {
      getActiveDocument: (): DocumentSnapshot | undefined => {
        if (!this.currentTabId) { return undefined; }
        return DocumentStore.getInstance().open(this.currentTabId, this.language, this.content).document.snapshot();
      },
      onDocumentChanged: (snapshot: DocumentSnapshot): void => {
        if (snapshot.uri === this.currentTabId) { this.onContentChange(snapshot.text); }
      }
    };
    this.extensionHost = new ExtensionHost(workspace);
    this.extensionHost.activate(new TextToolsExtension());
    this.extensionCommands = this.extensionHost.commands.list();
  }

  private refreshPluginContributions(): void {
    const host = this.extensionHost;
    if (!host) { return; }
    this.importedExtensionIds.forEach((id: string) => host.deactivate(id));
    this.importedExtensionIds = [];
    this.pluginStore.list().filter((plugin: InstalledPlugin) => plugin.enabled).forEach((plugin: InstalledPlugin) => {
      try {
        host.activate(new ImportedExtension(plugin.manifest, (id: string, context: ExtensionContext): Promise<void> =>
          this.executePlugin(plugin, id, 'command', undefined, context)));
        this.importedExtensionIds.push(plugin.manifest.id);
      } catch (error) { this.showToast('插件激活失败：' + plugin.manifest.name + ' ' + String(error)); }
    });
    this.extensionCommands = host.commands.list();
    this.runLanguageOptions = ['auto', ...this.codeExecutionService.getSupportedLanguages(),
      ...this.pluginStore.runnerLanguages().filter((id: string) => !this.codeExecutionService.isLanguageSupported(id))];
    if (!this.runLanguageOptions.includes(this.runLanguage)) { this.runLanguage = 'auto'; }
    this.tabs.forEach((tab: FileTab) => { tab.language = this.getLanguageFromFileName(tab.fileName); });
    const active = this.tabs.find((tab: FileTab) => tab.id === this.currentTabId);
    if (active) {
      this.language = active.language;
      DocumentStore.getInstance().open(active.id, active.language, this.content);
      this.tabs = [...this.tabs];
    }
  }

  private async executePlugin(plugin: InstalledPlugin, handler: string, action: string,
    runner?: PluginRunner, context?: ExtensionContext): Promise<void> {
    if (this.isExecutingCode) { throw new Error('已有代码正在运行'); }
    const canRead = plugin.manifest.capabilities.includes('documents.read');
    const document = canRead ? (context ? context.getActiveDocument() :
      DocumentStore.getInstance().open(this.currentTabId, this.language, this.content).document.snapshot()) : undefined;
    const timeout = runner && this.runPreset === 'standard' ? runner.timeoutMs : this.runTimeoutMs;
    this.isExecutingCode = true;
    this.showConsole = true;
    this.lastRunLanguage = runner ? this.getExecutionLanguage() : 'plugin';
    this.lastRunMode = 'local';
    this.lastRunDurationMs = 0;
    this.lastRunExitCode = 0;
    this.consoleLogs = ['[System] ' + plugin.manifest.name + ' · ' + (action === 'build' ? '编译 / 打包' : action === 'run' ? '运行' : '命令'),
      '[System] Runtime mode: Local', '[System] Timeout: ' + timeout + 'ms'];
    let leased = false;
    const start = Date.now();
    try {
      const prefix = this.pluginStore.beginResources(plugin);
      leased = true;
      const invocation: PluginInvocation = {
        assetBase: LOCAL_RUNTIME_ORIGIN + prefix,
        main: plugin.manifest.main, action, handler, capabilities: plugin.manifest.capabilities,
        files: plugin.manifest.files.map((file) => file.path), document,
        settings: this.pluginStore.getPluginSettings(plugin.manifest.id)
      };
      const result = await this.codeExecutionService.executeCode(this.webController, document?.text ?? '',
        this.lastRunLanguage, canRead ? this.fileName : 'plugin',
        runner ? this.runStdin : '', runner ? this.parseRunArgs() : [], timeout,
        (lines: string[]) => { this.consoleLogs = [...this.consoleLogs, ...lines]; }, invocation);
      this.lastRunDurationMs = result.duration;
      this.lastRunExitCode = result.exitCode;
      if (result.exitCode === 0 && result.pluginResult) {
        this.applyPluginResult(plugin, result.pluginResult, context);
      }
      this.consoleLogs = [...this.consoleLogs,
        '[System] Execution completed in ' + result.duration + 'ms (Exit Code: ' + result.exitCode + ')'];
      if (action === 'command' && result.exitCode !== 0) {
        throw new Error('插件命令执行失败（退出码：' + result.exitCode + '）');
      }
      this.appendRunHistory(result.exitCode === 0, result.duration);
      if (result.exitCode === 0) {
        RatingPromptManager.shared.recordPositiveAction();
        RatingPromptManager.shared.schedulePostActionCheck(this.internalFiles.length);
      }
    } catch (error) {
      this.lastRunDurationMs = Date.now() - start;
      this.lastRunExitCode = 1;
      this.consoleLogs = [...this.consoleLogs, '[Error] ' + String(error)];
      this.appendRunHistory(false, this.lastRunDurationMs);
      throw error as Error;
    } finally {
      if (leased) { this.pluginStore.endResources(); }
      this.isExecutingCode = false;
    }
  }

  private applyPluginResult(plugin: InstalledPlugin, result: PluginRunResult, context?: ExtensionContext): void {
    if (!result || !Array.isArray(result.artifacts)) { throw new Error('插件返回了无效结果'); }
    if (result.edit && result.artifacts.length) { throw new Error('一次插件调用不能同时修改文档与生成产物'); }
    if (result.edit) {
      const edit = result.edit;
      if (!plugin.manifest.capabilities.includes('documents.write') || !context ||
        typeof edit.uri !== 'string' || !Number.isInteger(edit.expectedVersion) ||
        !Number.isInteger(edit.start) || !Number.isInteger(edit.end) ||
        typeof edit.text !== 'string' || edit.text.length > 1048576) { throw new Error('插件文档编辑无效或未授权'); }
      context.applyEdit(edit.uri, edit.expectedVersion, { start: edit.start, end: edit.end, text: edit.text });
    }
    const artifacts = this.pluginArtifacts.accept(plugin.manifest, result.artifacts);
    if (artifacts.length) {
      this.consoleLogs = [...this.consoleLogs, '[System] 已生成 ' + artifacts.map((artifact) => artifact.name).join('、') +
        '，可从“更多 → 导出编译产物”保存。'];
    }
  }

  private async executeExtensionCommand(id: string): Promise<void> {
    this.initializeExtensions();
    const host = this.extensionHost;
    if (!host) { return; }
    try {
      await host.commands.execute(id);
      this.showToast('命令已执行');
    } catch (error) {
      const failure = error as BusinessError;
      this.showToast(failure.message || '扩展命令执行失败');
    }
  }

  private buildEditorState(): EditorState {
    return {
      extensionCommands: this.extensionCommands,
      // 多标签状态
      tabs: this.tabs,
      currentTabId: this.currentTabId,
      showFileBrowser: this.showFileBrowser,
      sidebarWidth: this.sidebarWidth,
      internalFiles: this.internalFiles,
      workspacePath: this.workspacePath,

      // 移动端状态
      showLeftDrawer: this.showLeftDrawer,
      showRightDrawer: this.showRightDrawer,
      showTabManager: this.showTabManager,

      // 运行控制台状态
      showConsole: this.showConsole,
      consoleLogs: this.consoleLogs,
      isExecutingCode: this.isExecutingCode,
      showRunConfigPanel: this.showRunConfigPanel,
      runLanguage: this.runLanguage,
      runPreset: this.runPreset,
      runLanguageOptions: this.runLanguageOptions,
      runStdin: this.runStdin,
      runArgs: this.runArgs,
      runTimeoutMs: this.runTimeoutMs,
      showWorkspaceSearchPanel: this.showWorkspaceSearchPanel,
      workspaceSearchQuery: this.workspaceSearchQuery,
      workspaceSearchResults: this.workspaceSearchResults,
      isWorkspaceSearching: this.isWorkspaceSearching,
      lastRunDurationMs: this.lastRunDurationMs,
      lastRunExitCode: this.lastRunExitCode,
      lastRunLanguage: this.lastRunLanguage,
      lastRunMode: this.lastRunMode,
      runHistory: this.runHistory,

      // 编辑器状态
      content: this.content,
      fileName: this.fileName,
      isModified: this.isModified,
      language: this.language,
      lineCount: this.lineCount,
      cursorLine: this.cursorLine,
      cursorColumn: this.cursorColumn,
      filePath: this.filePath,

      // UI 状态
      currentTheme: this.currentTheme,
      showCommandPalette: this.showCommandPalette,
      showSearchBar: this.showSearchBar,
      searchText: this.searchText,
      replaceText: this.replaceText,
      searchResults: this.searchResults,
      searchMatchSpans: this.searchMatchSpans,
      currentSearchIndex: this.currentSearchIndex,
      fontSize: this.fontSize,
      lineHeight: this.lineHeight,
      showLineNumbers: this.showLineNumbers,
      wordWrap: this.wordWrap,
      showMarkdownPreview: this.showMarkdownPreview,

      // 避让区高度
      topRectHeight: this.topRectHeight,
      bottomRectHeight: this.bottomRectHeight,

    };
  }

  private buildEditorCallbacks(): EditorCallbacks {
    return {
      onExecuteExtensionCommand: (id: string): void => { this.executeExtensionCommand(id); },
      // 文件操作
      onFileClick: (file: FileItem): void => {
        this.openInternalFile(file);
      },
      onNewFile: (): void => {
        this.createInternalFile();
      },
      onNewFolder: (): void => {
        this.createInternalFolder();
      },
      onCreateFileInDir: (dirPath: string): void => {
        this.createInternalFile(dirPath);
      },
      onCreateFolderInDir: (dirPath: string): void => {
        this.createInternalFolder(dirPath);
      },
      onQuickStartDemo: (lang: string): void => {
        this.openQuickStartDemo(lang);
      },
      onRenameFile: (file: FileItem): void => {
        this.renameInternalFile(file);
      },
      onDeleteFile: (file: FileItem): void => {
        this.deleteInternalFile(file);
      },

      // 标签操作
      onTabClick: (tabId: string): void => {
        this.switchToTab(tabId);
      },
      onTabClose: (tabId: string): void => {
        this.closeTab(tabId);
      },
      onNewTab: (): void => {
        this.createNewTab();
      },

      // 工具栏操作
      onToggleCommandPalette: (): void => {
        this.showCommandPalette = !this.showCommandPalette;
      },
      onToggleFileBrowser: (): void => {
        this.toggleFileBrowser();
      },
      onOpenSettings: (): void => {
        this.openSettings();
      },
      onEditorPreferencesChange: (): void => {
        this.loadFontSize();
      },
      onRunCode: (): void => {
        this.runCode();
      },
      onStopCode: (): void => { this.stopCode(); },
      onBuildCode: (): void => { this.runCode('build'); },
      onOpenPlugins: (): void => { router.pushUrl({ url: 'pages/Plugins' }); },
      onOpenBuildArtifacts: (): void => { router.pushUrl({ url: 'pages/BuildArtifacts' }); },
      onToggleRunConfigPanel: (): void => {
        this.showRunConfigPanel = !this.showRunConfigPanel;
      },
      onRunLanguageChange: (language: string): void => {
        this.runLanguage = language;
        this.saveRunConfigPreferences();
      },
      onRunPresetChange: (preset: string): void => {
        this.applyRunPreset(preset);
        this.saveRunConfigPreferences();
      },
      onRunStdinChange: (value: string): void => {
        this.runStdin = value;
        this.saveRunConfigPreferences();
      },
      onRunArgsChange: (value: string): void => {
        this.runArgs = value;
        this.saveRunConfigPreferences();
      },
      onRunTimeoutChange: (value: string): void => {
        const parsed = Number.parseInt(value, 10);
        if (Number.isNaN(parsed)) {
          return;
        }
        const timeout = Math.max(1000, Math.min(60000, parsed));
        if (timeout === this.runTimeoutMs) { return; }
        this.runTimeoutMs = timeout;
        this.runPreset = 'custom';
        this.saveRunConfigPreferences();
      },
      onToggleWorkspaceSearchPanel: (): void => {
        const next = !this.showWorkspaceSearchPanel;
        this.showWorkspaceSearchPanel = next;
        if (next && this.showSearchBar) {
          this.showSearchBar = false;
        }
      },
      onWorkspaceSearchQueryChange: (value: string): void => {
        this.workspaceSearchQuery = value;
      },
      onWorkspaceSearchPerform: (): void => {
        this.performWorkspaceSearch();
      },
      onWorkspaceSearchOpenResult: (result: WorkspaceSearchResult): void => {
        this.openWorkspaceSearchResult(result);
      },
      onFormatCode: (): void => {
        this.formatCode();
      },
      onToggleSearchBar: (): void => {
        this.getUIContext().animateTo({
          curve: nativeSpringCurve()
        }, () => {
          const next = !this.showSearchBar;
          this.showSearchBar = next;
          if (next && this.showWorkspaceSearchPanel) {
            this.showWorkspaceSearchPanel = false;
          }
        });
      },
      onOpenTemplateDialog: (): void => {
        this.openTemplateDialog();
      },
      onSaveFile: (): void => {
        this.saveFile();
      },
      onOpenFile: (): void => {
        this.openFile();
      },
      onOpenWorkspace: (): void => {
        this.openWorkspaceFolder();
      },
      onImportFile: (): void => {
        this.importFileToWorkspace();
      },
      onExportFile: (): void => {
        this.saveFileAs();
      },

      // 搜索操作
      onSearchChange: (value: string): void => {
        this.searchText = value;
      },
      onReplaceChange: (value: string): void => {
        this.replaceText = value;
      },
      onPerformSearch: (): void => {
        this.performSearch();
      },
      onNextSearch: (): void => {
        this.nextSearchResult();
      },
      onPrevSearch: (): void => {
        this.prevSearchResult();
      },
      onReplaceCurrent: (): void => {
        this.replaceCurrent();
      },
      onReplaceAll: (): void => {
        this.replaceAll();
      },
      onCloseSearchBar: (): void => {
        this.showSearchBar = false;
        this.searchResults = [];
        this.searchMatchSpans = [];
        this.currentSearchIndex = -1;
      },

      // 编辑器操作
      onContentChange: (content: string): void => {
        this.onContentChange(content);
      },
      onCursorChange: (line: number, column: number): void => {
        this.cursorLine = line;
        this.cursorColumn = column;
      },
      onUndo: (): void => {
        if (!this.editorBridge.undo()) { this.showToast('没有可撤销的更改'); }
      },
      onRedo: (): void => {
        if (!this.editorBridge.redo()) { this.showToast('没有可重做的更改'); }
      },
      onInsertSnippet: (snippet: string, caretDelta: number): void => {
        this.editorBridge.insertText(snippet, caretDelta);
      },
      onToggleMarkdownPreview: (): void => {
        this.showMarkdownPreview = !this.showMarkdownPreview;
      },

      // 控制台操作
      onToggleConsole: (): void => {
        this.showConsole = !this.showConsole;
      },
      onCloseConsole: (): void => {
        this.showConsole = false;
      },
      onClearConsole: (): void => {
        this.consoleLogs = [];
      },
      onCopyConsole: (): void => {
        this.copyConsoleLogs();
      },

      // 移动端抽屉操作
      onToggleLeftDrawer: (show: boolean): void => {
        this.showLeftDrawer = show;
      },
      onToggleRightDrawer: (show: boolean): void => {
        this.showRightDrawer = show;
      },
      onToggleTabManager: (show: boolean): void => {
        this.showTabManager = show;
      },

      // 菜单操作
      onMenuAction: (action: string): void => {
        this.handleMenuAction(action);
      }
    };
  }

  build() {
    // Keep the native editor and local runner mounted when toolbar state changes.
    Stack() {
      ResponsiveLayout({
        callbacks: this.buildEditorCallbacks(),
        state: this.buildEditorState(),
        webController: this.webController,
        editorBridge: this.editorBridge
      })
      if (this.ratingPromptVisible) {
        RatingPromptOverlay({ theme: this.currentTheme })
      }
    }
    .width('100%')
    .height('100%')
    .onKeyEvent((event: KeyEvent) => {
      // 更新修饰键状态
      if (event.keyCode === 2072 || event.keyCode === 2073) { // Ctrl
        this.isCtrlPressed = (event.type === KeyType.Down);
      }
      if (event.keyCode === 2074 || event.keyCode === 2075) { // Alt
        this.isAltPressed = (event.type === KeyType.Down);
      }
      if (event.keyCode === 2047 || event.keyCode === 2048) { // Shift
        this.isShiftPressed = (event.type === KeyType.Down);
      }

      if (event.type === KeyType.Down) {
        // Ctrl + Shift + P : 命令面板
        if (event.keyCode === 2032 && this.isCtrlPressed && this.isShiftPressed) {
          this.showCommandPalette = !this.showCommandPalette;
          return;
        }
        // Ctrl + S : 保存
        if (event.keyCode === 2056 && this.isCtrlPressed) {
          this.saveFile();
          return;
        }
        // Ctrl + F : 搜索
        if (event.keyCode === 2034 && this.isCtrlPressed) {
          this.getUIContext().animateTo({
            curve: nativeSpringCurve()
          }, () => {
            this.showWorkspaceSearchPanel = false;
            this.showSearchBar = true;
          });
          return;
        }
        // Ctrl + Enter : 运行代码
        if (event.keyCode === 2054 && this.isCtrlPressed) {
          this.runCode();
          return;
        }
        // Ctrl + Alt + L : 格式化
        if (event.keyCode === 2043 && this.isCtrlPressed && this.isAltPressed) {
          this.formatCode();
          return;
        }
      }
    })
  }

  /**
   * 显示 Toast 提示（封装新 API）
   */
  private showToast(message: string) {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message });
    } catch (e) {
      console.error('showToast error:', JSON.stringify(e));
    }
  }

  /**
   * 显示确认对话框（封装新 API）
   */
  private showConfirmDialog(title: string, message: string, callback: (index: number) => void) {
    try {
      this.getUIContext().getPromptAction().showDialog({
        title: title,
        message: message,
        buttons: [
          { text: '不保存', color: this.currentTheme.colors.textSecondary },
          { text: '保存', color: this.currentTheme.colors.primary },
          { text: '取消', color: this.currentTheme.colors.textSecondary }
        ]
      }).then((result) => {
        callback(result.index);
      }).catch((err: Error) => {
        console.error('showDialog error:', err.message);
      });
    } catch (e) {
      console.error('showConfirmDialog error:', JSON.stringify(e));
    }
  }

  private loadRunConfigPreferences() {
    try {
      if (!this.context) {
        return;
      }
      const store = preferences.getPreferencesSync(this.context, { name: 'run_config' });
      const language = store.getSync('runLanguage', 'auto') as string;
      this.runLanguage = this.runLanguageOptions.includes(language) ? language : 'auto';
      const preset = store.getSync('runPreset', 'standard') as string;
      this.runPreset = preset || 'standard';
      this.runStdin = store.getSync('runStdin', '') as string;
      this.runArgs = store.getSync('runArgs', '') as string;
      const timeout = Number(store.getSync('runTimeoutMs', 15000) as number);
      this.runTimeoutMs = Number.isFinite(timeout) ? Math.max(1000, Math.min(60000, timeout)) : 15000;

      const historyRaw = store.getSync('runHistory', '') as string;
      if (historyRaw) {
        const parsed = JSON.parse(historyRaw) as string[];
        if (Array.isArray(parsed)) {
          this.runHistory = parsed.filter((item) => typeof item === 'string').slice(0, 10);
        }
      }
    } catch (e) {
      console.error('加载运行配置失败:', JSON.stringify(e));
    }
  }

  private saveRunConfigPreferences() {
    try {
      if (!this.context) {
        return;
      }
      const store = preferences.getPreferencesSync(this.context, { name: 'run_config' });
      store.putSync('runLanguage', this.runLanguage);
      store.putSync('runPreset', this.runPreset);
      store.putSync('runStdin', this.runStdin);
      store.putSync('runArgs', this.runArgs);
      store.putSync('runTimeoutMs', this.runTimeoutMs);
      store.putSync('runHistory', JSON.stringify(this.runHistory.slice(0, 10)));
      store.flush();
    } catch (e) {
      console.error('保存运行配置失败:', JSON.stringify(e));
    }
  }

  private appendRunHistory(success: boolean, durationMs: number) {
    const status = success ? 'OK' : 'ERR';
    const summary =
      `[${this.formatCurrentTime()}] ${this.lastRunLanguage}/${this.lastRunMode} ${status} ` +
      `exit=${this.lastRunExitCode} ${Math.max(0, Math.floor(durationMs))}ms`;
    this.runHistory = [summary, ...this.runHistory].slice(0, 10);
    this.saveRunConfigPreferences();
  }

  private formatCurrentTime(): string {
    const now = new Date();
    const hh = `${now.getHours()}`.padStart(2, '0');
    const mm = `${now.getMinutes()}`.padStart(2, '0');
    const ss = `${now.getSeconds()}`.padStart(2, '0');
    return `${hh}:${mm}:${ss}`;
  }

  private copyConsoleLogs() {
    if (this.consoleLogs.length === 0) {
      this.showToast('控制台无内容');
      return;
    }
    try {
      const text = this.consoleLogs.join('\n');
      const pasteboardInstance = pasteboard.getSystemPasteboard();
      const pasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      pasteboardInstance.setData(pasteData).then(() => {
        this.showToast('控制台日志已复制');
      }).catch((err: Error) => {
        console.error('复制控制台日志失败:', err.message);
        this.showToast('复制失败');
      });
    } catch (e) {
      console.error('复制控制台日志失败:', JSON.stringify(e));
      this.showToast('复制失败');
    }
  }

  private applyRunPreset(preset: string) {
    switch (preset) {
      case 'fast':
        this.runPreset = 'fast';
        this.runTimeoutMs = 3000;
        break;
      case 'extended':
        this.runPreset = 'extended';
        this.runTimeoutMs = 40000;
        break;
      case 'standard':
      default:
        this.runPreset = 'standard';
        this.runTimeoutMs = 15000;
        break;
    }
  }

  private performWorkspaceSearch() {
    const rawQuery = this.workspaceSearchQuery.trim();
    if (!rawQuery) {
      this.workspaceSearchResults = [];
      return;
    }

    this.isWorkspaceSearching = true;
    this.workspaceSearchResults = [];
    try {
      const files = this.fileManager.listAllFiles(undefined, 8);
      const fileOnlyMode = rawQuery.startsWith('>');
      const query = fileOnlyMode ? rawQuery.substring(1).trim().toLowerCase() : rawQuery;
      if (!query) {
        this.workspaceSearchResults = [];
        return;
      }
      const searchOptions = this.getSearchOptions();
      const foundResults: WorkspaceSearchResult[] = [];
      const maxResults = 200;

      for (const file of files) {
        if (foundResults.length >= maxResults) {
          break;
        }
        if (fileOnlyMode) {
          if (file.name.toLowerCase().includes(query)) {
            foundResults.push({
              fileName: file.name,
              filePath: file.path,
              line: 1,
              column: 1,
              snippet: this.getWorkspaceRelativePath(file.path)
            });
          }
          continue;
        }
        if (!this.isSearchableFile(file.name) || file.size > 1024 * 512) {
          continue;
        }
        try {
          const content = this.fileManager.readFile(file.path);
          const matches = this.searchService.search(content, query, searchOptions);
          for (const match of matches) {
            if (foundResults.length >= maxResults) {
              break;
            }
            foundResults.push({
              fileName: file.name,
              filePath: file.path,
              line: match.line,
              column: match.column,
              snippet: match.lineText.trim()
            });
          }
        } catch (e) {
          // 跳过无法读取的文件
        }
      }

      this.workspaceSearchResults = foundResults;
      this.showToast(`全局搜索完成：${foundResults.length} 条结果`);
    } catch (e) {
      console.error('全局搜索失败:', JSON.stringify(e));
      this.showToast('全局搜索失败');
    } finally {
      this.isWorkspaceSearching = false;
    }
  }

  private openWorkspaceSearchResult(result: WorkspaceSearchResult) {
    const fileItem: FileItem = {
      name: result.fileName,
      path: result.filePath,
      isDirectory: false,
      size: 0,
      modifiedTime: Date.now()
    };
    this.openInternalFile(fileItem);
    const rawQuery = this.workspaceSearchQuery.trim();
    const fileOnlyMode = rawQuery.startsWith('>');
    const query = fileOnlyMode ? rawQuery.substring(1).trim() : rawQuery;
    if (!fileOnlyMode && query) {
      this.searchText = query;
      this.showSearchBar = true;

      const matches = this.searchService.search(this.content, this.searchText, this.getSearchOptions());
      this.searchMatchSpans = this.searchMatchesToSpans(matches);
      this.searchResults = this.searchMatchSpans.map((span: SearchMatchSpan) => span.start);
      const targetIndex = matches.findIndex((match: SearchResult) =>
        match.line === result.line && match.column === result.column
      );
      this.currentSearchIndex = targetIndex >= 0 ? targetIndex : (this.searchResults.length > 0 ? 0 : -1);
    } else {
      const targetOffset = this.positionToOffset(result.line, result.column);
      setTimeout(() => { this.editorBridge.jumpToOffset(targetOffset, 0); }, 60);
    }
    if (this.currentSearchIndex >= 0) {
      const jumpIndex = this.currentSearchIndex;
      setTimeout(() => { this.jumpToSearchMatch(jumpIndex); }, 60);
    }
    this.showWorkspaceSearchPanel = false;
    this.showToast(`已打开 ${result.fileName}:${result.line}`);
  }

  private isSearchableFile(fileName: string): boolean {
    const ext = fileName.substring(fileName.lastIndexOf('.') + 1).toLowerCase();
    const searchable = [
      'txt', 'md', 'markdown', 'js', 'mjs', 'ts', 'ets', 'json',
      'html', 'css', 'scss', 'xml', 'yaml', 'yml', 'java', 'c',
      'cpp', 'cc', 'cxx', 'h', 'hpp', 'go', 'rs', 'py', 'rb', 'php', 'sh'
    ];
    return searchable.includes(ext);
  }

  private getWorkspaceRelativePath(filePath: string): string {
    const root = this.fileManager.getCodesDir();
    if (filePath.startsWith(root)) {
      const relative = filePath.substring(root.length);
      return relative.startsWith('/') ? relative.substring(1) : relative;
    }
    return filePath;
  }

  /**
   * 搜索文本
   */
  private performSearch() {
    if (!this.searchText) {
      this.searchResults = [];
      this.searchMatchSpans = [];
      this.currentSearchIndex = -1;
      return;
    }

    const matches = this.searchService.search(this.content, this.searchText, this.getSearchOptions());
    this.searchMatchSpans = this.searchMatchesToSpans(matches);
    this.searchResults = this.searchMatchSpans.map((span: SearchMatchSpan) => span.start);
    this.currentSearchIndex = this.searchResults.length > 0 ? 0 : -1;

    if (this.searchResults.length > 0) {
      this.jumpToSearchMatch(this.currentSearchIndex);
      this.showToast(`找到 ${this.searchResults.length} 个匹配项`);
    } else {
      this.showToast('未找到匹配项');
    }
  }
  
  /**
   * 跳转到下一个搜索结果
   */
  private nextSearchResult() {
    if (this.searchResults.length === 0) return;
    this.currentSearchIndex = (this.currentSearchIndex + 1) % this.searchResults.length;
    this.jumpToSearchMatch(this.currentSearchIndex);
  }
  
  /**
   * 跳转到上一个搜索结果
   */
  private prevSearchResult() {
    if (this.searchResults.length === 0) return;
    this.currentSearchIndex = (this.currentSearchIndex - 1 + this.searchResults.length) % this.searchResults.length;
    this.jumpToSearchMatch(this.currentSearchIndex);
  }

  private jumpToSearchMatch(index: number): void {
    if (index < 0 || index >= this.searchMatchSpans.length) { return; }
    const span = this.searchMatchSpans[index];
    this.editorBridge.jumpToOffset(span.start, span.end - span.start);
  }

  private searchMatchesToSpans(results: SearchResult[]): SearchMatchSpan[] {
    return results.map((result: SearchResult): SearchMatchSpan => {
      const start = this.positionToOffset(result.line, result.column);
      return { start, end: start + Math.max(1, result.length) };
    });
  }
  
  /**
   * 替换当前匹配项
   */
  private replaceCurrent() {
    if (this.currentSearchIndex === -1 || this.searchResults.length === 0) return;

    const matches = this.searchService.search(this.content, this.searchText, this.getSearchOptions());
    if (matches.length === 0) {
      this.searchResults = [];
      this.currentSearchIndex = -1;
      return;
    }
    const safeIndex = Math.min(this.currentSearchIndex, matches.length - 1);
    const target = matches[safeIndex];
    const startOffset = this.positionToOffset(target.line, target.column);
    const endOffset = startOffset + target.length;

    this.content = this.content.substring(0, startOffset) + this.replaceText + this.content.substring(endOffset);
    this.isModified = true;
    this.lineCount = this.content.split('\n').length;
    this.saveCurrentTabState();

    // 重新搜索
    this.performSearch();
  }
  
  /**
   * 替换所有匹配项
   */
  private replaceAll() {
    if (this.searchResults.length === 0) return;

    const result = this.searchService.replaceAll(this.content, this.searchText, this.replaceText, this.getSearchOptions());
    this.content = result.text;
    this.isModified = true;
    this.lineCount = this.content.split('\n').length;
    this.saveCurrentTabState();

    this.showToast(`已替换 ${result.count} 处`);
    this.searchResults = [];
    this.currentSearchIndex = -1;
  }

  private getSearchOptions(): SearchOptions {
    return {
      caseSensitive: false,
      wholeWord: false,
      useRegex: false
    };
  }

  private searchMatchesToOffsets(results: SearchResult[]): number[] {
    const offsets: number[] = [];
    results.forEach((result) => {
      offsets.push(this.positionToOffset(result.line, result.column));
    });
    return offsets;
  }

  private positionToOffset(line: number, column: number): number {
    const lines = this.content.split('\n');
    const targetLine = Math.max(1, line);
    const targetColumn = Math.max(1, column);
    let offset = 0;
    for (let i = 0; i < targetLine - 1 && i < lines.length; i++) {
      offset += lines[i].length + 1;
    }
    return offset + targetColumn - 1;
  }
  
  /**
   * 运行代码
   */
  private async stopCode(): Promise<void> {
    if (!this.isExecutingCode) { return; }
    try { await this.codeExecutionService.stop(this.webController); }
    catch (_) { this.showToast('停止失败，请稍后重试'); }
  }

  private async runCode(operation: string = 'run') {
    if (this.isExecutingCode) { return; }
    const executionLanguage = this.getExecutionLanguage();
    const selected = this.pluginStore.findRunner(executionLanguage, operation);
    if (selected) {
      this.saveRunConfigPreferences();
      try { await this.executePlugin(selected.plugin, selected.runner.id, operation, selected.runner); }
      catch (_) {}
      return;
    }
    if (operation === 'build') {
      this.showConsole = true;
      this.consoleLogs = ['[Error] 请先安装支持 ' + executionLanguage + ' 编译 / 打包的插件。'];
      return;
    }
    const runStart = Date.now();
    this.saveRunConfigPreferences();
    this.lastRunLanguage = executionLanguage;
    this.lastRunMode = 'local';
    this.lastRunDurationMs = 0;
    this.lastRunExitCode = 0;
    this.showConsole = true;
    this.consoleLogs = [`[System] Starting ${executionLanguage} execution...`, '[System] Runtime mode: Local',
      `[System] Timeout: ${this.runTimeoutMs}ms`];
    if (!this.codeExecutionService.isLanguageSupported(executionLanguage)) {
      this.lastRunExitCode = 1;
      this.consoleLogs = [...this.consoleLogs, `[Error] ${executionLanguage} 尚未接入本地运行器。`,
        '[System] 内置 JavaScript、TypeScript、Python、Lua 和 SQL。其他语言可安装运行插件，或继续编辑和保存。'];
      return;
    }
    this.isExecutingCode = true;
    try {
      const result = await this.codeExecutionService.executeCode(this.webController, this.content,
        executionLanguage, this.fileName, this.runStdin, this.parseRunArgs(), this.runTimeoutMs,
        (lines: string[]) => { this.consoleLogs = [...this.consoleLogs, ...lines]; });
      this.lastRunDurationMs = result.duration;
      this.lastRunExitCode = result.exitCode;
      this.consoleLogs = [...this.consoleLogs,
        `[System] Execution completed in ${result.duration}ms (Exit Code: ${result.exitCode})`];
      this.appendRunHistory(result.exitCode === 0, result.duration);
      if (result.exitCode === 0) {
        RatingPromptManager.shared.recordPositiveAction();
        RatingPromptManager.shared.schedulePostActionCheck(this.internalFiles.length);
      }
    } catch (error) {
      this.lastRunDurationMs = Date.now() - runStart;
      this.lastRunExitCode = 1;
      this.consoleLogs = [...this.consoleLogs, `[Error] ${error instanceof Error ? error.message : String(error)}`];
      this.appendRunHistory(false, this.lastRunDurationMs);
    } finally {
      this.isExecutingCode = false;
    }
  }

  private getExecutionLanguage(): string {
    return this.runLanguage === 'auto' ? this.language : this.runLanguage;
  }

  private parseRunArgs(): string[] {
    const raw = this.runArgs.trim();
    if (!raw) {
      return [];
    }
    const matches = raw.match(/(?:[^\s"]+|"[^"]*")+/g);
    if (!matches) {
      return [];
    }
    return matches.map((token: string) => token.replace(/^"(.*)"$/, '$1'));
  }

  /**
   * 格式化代码
   */
  private formatCode() {
    try {
      const formatted = this.formatterService.format(this.content, this.language);
      this.content = formatted;
      this.isModified = true;
      this.lineCount = this.content.split('\n').length;
      this.saveCurrentTabState();
      this.showToast('代码已格式化');
    } catch (e) {
      this.showToast('格式化失败');
      console.error('格式化错误:', JSON.stringify(e));
    }
  }
  
  /**
   * 处理移动端菜单操作
   */
  private handleMenuAction(action: string) {
    switch (action) {
      case 'run':
        this.runCode();
        break;
      case 'template':
        this.openTemplateDialog();
        break;
      case 'run_config':
        this.showRunConfigPanel = !this.showRunConfigPanel;
        break;
      case 'workspace_search':
        this.showWorkspaceSearchPanel = !this.showWorkspaceSearchPanel;
        if (this.showWorkspaceSearchPanel) {
          this.showSearchBar = false;
        }
        break;
      case 'format':
        this.formatCode();
        break;
      case 'search':
        this.getUIContext().animateTo({
          curve: nativeSpringCurve()
        }, () => {
          this.showWorkspaceSearchPanel = false;
          this.showSearchBar = true;
        });
        break;
      case 'save':
        this.saveFile();
        break;
      case 'export':
        this.saveFileAs();
        break;
      case 'open':
        this.openFile();
        break;
      case 'workspace':
        this.openWorkspaceFolder();
        break;
      case 'import':
        this.importFileToWorkspace();
        break;
      case 'command_palette':
        this.showCommandPalette = !this.showCommandPalette;
        break;
      case 'settings':
        this.openSettings();
        break;
    }
    // 强制刷新布局以更新状态
    this.layoutRefreshCounter++;
  }

  /**
   * 返回上一页（封装新 API）
   */
  private goBack() {
    try {
      router.back();
    } catch (e) {
      console.error('router.back error:', JSON.stringify(e));
    }
  }

  /**
   * 加载应用内部文件列表
   */
  private loadInternalFiles() {
    try {
      this.internalFiles = this.fileManager.listFiles();
    } catch (e) {
      console.error('加载文件列表失败:', JSON.stringify(e));
    }
  }

  /**
   * 创建新标签
   */
  private createNewTab() {
    const newTab = new FileTab(
      FileTab.generateId(),
      '未命名.txt',
      '',
      '',
      'text'
    );
    this.tabs = [...this.tabs, newTab];
    this.switchToTab(newTab.id);
    this.saveDraftSession();
  }

  /**
   * 切换到指定标签
   */
  private switchToTab(tabId: string) {
    // 保存当前标签内容
    this.saveCurrentTabState();
    
    // 切换标签
    this.currentTabId = tabId;
    const tab = this.tabs.find(t => t.id === tabId);
    if (tab) {
      // 更新编辑器状态
      this.content = tab.content;
      this.fileName = tab.fileName;
      this.filePath = tab.filePath;
      this.isModified = tab.isModified;
      this.language = tab.language;
      this.lineCount = tab.content.split('\n').length;
      this.cursorLine = 1;
      this.cursorColumn = 1;
      this.saveDraftSession();
    }
  }

  /**
   * 保存当前标签状态
   */
  private saveCurrentTabState() {
    const currentTab = this.tabs.find(t => t.id === this.currentTabId);
    if (currentTab) {
      currentTab.content = this.content;
      currentTab.fileName = this.fileName;
      currentTab.filePath = this.filePath;
      currentTab.isModified = this.isModified;
      currentTab.language = this.language;
    }
  }

  /**
   * 关闭标签
   */
  private closeTab(tabId: string) {
    this.saveCurrentTabState();
    const tabIndex = this.tabs.findIndex(t => t.id === tabId);
    if (tabIndex === -1) return;
    
    const tab = this.tabs[tabIndex];
    
    if (tab.isModified) {
      this.showConfirmDialog('关闭标签', `“${tab.fileName}”有未保存的更改，是否保存后关闭？`, (index: number) => {
        if (index === 0) {
          // 不保存，直接关闭
          this.removeTab(tabId);
        } else if (index === 1) {
          // 保存后关闭
          this.saveTabFile(tab).then((saved: boolean) => {
            if (saved) { this.removeTab(tabId); }
          });
        }
      });
    } else {
      this.removeTab(tabId);
    }
  }

  /**
   * 移除标签
   */
  private removeTab(tabId: string) {
    // A picker can outlive other tab changes; resolve the index when closing.
    const tabIndex = this.tabs.findIndex(t => t.id === tabId);
    if (tabIndex === -1) { return; }
    this.tabs = this.tabs.filter(t => t.id !== tabId);
    DocumentStore.getInstance().close(tabId);
    
    // 如果关闭的是当前标签，切换到其他标签
    if (tabId === this.currentTabId) {
      if (this.tabs.length > 0) {
        const newIndex = Math.min(tabIndex, this.tabs.length - 1);
        this.switchToTab(this.tabs[newIndex].id);
      } else {
        // 没有标签了，创建新标签
        this.createNewTab();
      }
    }
    this.saveDraftSession();
  }

  /**
   * 保存标签文件
   */
  private async saveTabFile(tab: FileTab): Promise<boolean> {
    const content = tab.content;
    let savePath = tab.filePath;
    try {
      if (!savePath || !savePath.startsWith(this.fileManager.getCodesDir())) {
        if (!this.context) {
          this.showToast('无法获取应用上下文');
          return false;
        }
        // Save the requested tab, including when closed from another tab's menu.
        const extension = tab.fileName.includes('.') ? tab.fileName.split('.').pop() || 'txt' : 'txt';
        const saveOptions: SaveDialogOptions = {
          newFileNames: [tab.fileName],
          fileSuffixChoices: [`.${extension}`]
        };
        const result = await new picker.DocumentViewPicker(this.context).save(saveOptions);
        if (!result || result.length === 0) { return false; }
        savePath = result[0];
      }

      if (savePath.startsWith(this.fileManager.getCodesDir())) {
        this.fileManager.writeFile(savePath, content);
      } else {
        const buffer = util.TextEncoder.create().encodeInto(content);
        const file = fileIo.openSync(savePath, fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
        try {
          fileIo.writeSync(file.fd, buffer.buffer);
        } finally {
          fileIo.closeSync(file);
        }
      }
      tab.filePath = savePath;
      tab.fileName = this.extractFileName(savePath);
      tab.language = FileTab.getLanguageFromPath(tab.fileName);
      // Keep any edits made while the system picker was open.
      tab.isModified = tab.content !== content;
      if (this.currentTabId === tab.id) {
        this.filePath = tab.filePath;
        this.fileName = tab.fileName;
        this.language = tab.language;
        this.isModified = tab.isModified;
      }
      this.tabs = [...this.tabs];
      this.loadInternalFiles();
      this.showToast('保存成功');
      return !tab.isModified;
    } catch (e) {
      this.showToast('保存失败，标签已保留');
      return false;
    }
  }

  /**
   * 从文件浏览器打开文件
   */
  private openInternalFile(file: FileItem) {
    try {
      // 检查是否已经打开
      const existingTab = this.tabs.find(t => t.filePath === file.path);
      if (existingTab) {
        this.switchToTab(existingTab.id);
        return;
      }
      
      // 读取文件内容
      const content = this.fileManager.readFile(file.path);
      const language = FileTab.getLanguageFromPath(file.path);
      
      // 创建新标签
      const newTab = new FileTab(
        FileTab.generateId(),
        file.name,
        file.path,
        content,
        language
      );
      
      this.tabs.push(newTab);
      this.switchToTab(newTab.id);
      this.addRecentFile(file.path, file.name);
      
    } catch (e) {
      this.showToast('打开文件失败');
      console.error('打开内部文件失败:', JSON.stringify(e));
    }
  }

  private handlePendingOpenFile() {
    try {
      if (!this.context) return;
      const store = preferences.getPreferencesSync(this.context, { name: 'recent' });
      const pendingPath = store.getSync('pendingOpenFilePath', '') as string;
      if (!pendingPath) return;
      store.putSync('pendingOpenFilePath', '');
      store.flush();
      this.openFileFromPath(pendingPath);
    } catch (e) {
      console.error('处理待打开文件失败:', JSON.stringify(e));
    }
  }

  private handlePendingTemplate() {
    try {
      if (!this.context) return;
      const store = preferences.getPreferencesSync(this.context, { name: 'templates' });
      const pendingId = store.getSync('pendingTemplateId', '') as string;
      if (!pendingId) return;
      store.putSync('pendingTemplateId', '');
      store.flush();
      const template = CodeTemplateData.getTemplateById(pendingId);
      if (template) {
        this.insertTemplate(template);
      }
    } catch (e) {
      console.error('处理待插入模板失败:', JSON.stringify(e));
    }
  }

  private openFileFromPath(filePath: string) {
    try {
      if (!filePath) return;
      const existingTab = this.tabs.find(t => t.filePath === filePath);
      if (existingTab) {
        this.switchToTab(existingTab.id);
        return;
      }
      const content = this.fileManager.readFile(filePath);
      const fileName = this.extractFileName(filePath);
      const language = FileTab.getLanguageFromPath(filePath);
      const newTab = new FileTab(
        FileTab.generateId(),
        fileName,
        filePath,
        content,
        language
      );
      this.tabs.push(newTab);
      this.switchToTab(newTab.id);
      this.addRecentFile(filePath, fileName);
    } catch (e) {
      this.showToast('打开文件失败');
      console.error('打开文件失败:', JSON.stringify(e));
    }
  }

  private addRecentFile(filePath: string, fileName: string) {
    try {
      if (!this.context) return;
      const store = preferences.getPreferencesSync(this.context, { name: 'recent' });
      const raw = store.getSync('recentFiles', '') as string;
      let list: RecentFileEntry[] = [];
      if (raw) {
        try {
          list = JSON.parse(raw) as RecentFileEntry[];
        } catch (e) {
          list = [];
        }
      }
      list = list.filter(item => item.path !== filePath);
      list.unshift({ name: fileName, path: filePath, lastOpened: Date.now() } as RecentFileEntry);
      if (list.length > 20) {
        list = list.slice(0, 20);
      }
      store.putSync('recentFiles', JSON.stringify(list));
      store.flush();
    } catch (e) {
      console.error('更新最近文件失败:', JSON.stringify(e));
    }
  }

  /**
   * 创建新的内部文件
   */
  private createInternalFile(parentDir?: string) {
    this.targetDirForNewEntry = parentDir || '';
    // 重新创建对话框控制器以使用最新的主题
    this.newFileDialogController = new CustomDialogController({
      builder: NewFileDialog({
        theme: this.currentTheme,
        bgColor: this.currentTheme.colors.surface,
        inputBgColor: this.currentTheme.colors.background,
        textColor: this.currentTheme.colors.text,
        secondaryTextColor: this.currentTheme.colors.textSecondary,
        primaryColor: this.currentTheme.colors.primary,
        titleText: '新建文件',
        confirmText: '创建',
        initialName: '',
        placeholderText: '例如: test.js',
        onConfirm: (fileName: string) => {
          this.handleCreateFile(fileName);
        }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: true
    });
    
    this.newFileDialogController.open();
  }

  private createInternalFolder(parentDir?: string) {
    this.targetDirForNewEntry = parentDir || '';
    this.newFolderDialogController = new CustomDialogController({
      builder: NewFileDialog({
        theme: this.currentTheme,
        bgColor: this.currentTheme.colors.surface,
        inputBgColor: this.currentTheme.colors.background,
        textColor: this.currentTheme.colors.text,
        secondaryTextColor: this.currentTheme.colors.textSecondary,
        primaryColor: this.currentTheme.colors.primary,
        titleText: '新建文件夹',
        confirmText: '创建',
        initialName: '',
        placeholderText: '例如: utils',
        onConfirm: (folderName: string) => {
          this.handleCreateFolder(folderName);
        }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: true
    });
    this.newFolderDialogController.open();
  }

  private handleCreateFolder(folderName: string) {
    try {
      this.fileManager.createDirectory(folderName, this.targetDirForNewEntry || undefined);
      this.targetDirForNewEntry = '';
      this.loadInternalFiles();
      this.showToast('文件夹已创建');
    } catch (e) {
      this.targetDirForNewEntry = '';
      this.showToast(e instanceof Error ? e.message : '创建文件夹失败');
    }
  }

  /**
   * 处理创建文件
   */
  private handleCreateFile(fileName: string) {
    try {
      const targetDir = this.targetDirForNewEntry || this.fileManager.getCodesDir();
      this.targetDirForNewEntry = '';
      const filePath = this.fileManager.createFileInDir(targetDir, fileName, '');
      this.loadInternalFiles();
      
      // 打开新创建的文件
      const file: FileItem = {
        name: fileName,
        path: filePath,
        isDirectory: false,
        size: 0,
        modifiedTime: Date.now()
      };
      this.openInternalFile(file);
      
      this.showToast('文件已创建');
    } catch (e) {
      this.targetDirForNewEntry = '';
      this.showToast('创建文件失败');
      console.error('创建文件失败:', JSON.stringify(e));
    }
  }

  private openQuickStartDemo(lang: string): void {
    let fileName = 'demo_python.py';
    let code = '# Python 3.12 本机离线运行示例\ndef fib(n):\n    return n if n <= 1 else fib(n - 1) + fib(n - 2)\n\nprint("Origo Code:", [fib(i) for i in range(8)])\n';
    if (lang === 'typescript') {
      fileName = 'demo_ts.ts';
      code = '// TypeScript 5.9 本机离线运行示例\ninterface AppInfo { name: string; offline: boolean; }\nconst app: AppInfo = { name: "元代码 Origo Code", offline: true };\nconsole.log(`Hello from ${app.name} (offline=${app.offline})`);\n';
    } else if (lang === 'sql') {
      fileName = 'demo_sqlite.sql';
      code = '-- SQLite 3.54 内存数据库离线示例\nCREATE TABLE apps (name TEXT, category TEXT);\nINSERT INTO apps VALUES ("元来", "工具箱"), ("元契", "2FA"), ("元代码", "编辑器");\nSELECT * FROM apps;\n';
    }
    try {
      const targetDir = this.fileManager.getCodesDir();
      const filePath = this.fileManager.createFileInDir(targetDir, fileName, code);
      this.loadInternalFiles();
      const file: FileItem = {
        name: fileName,
        path: filePath,
        isDirectory: false,
        size: code.length,
        modifiedTime: Date.now()
      };
      this.openInternalFile(file);
      this.runLanguage = 'auto';
      this.showToast(`正在本机离线试跑 ${fileName}...`);
      setTimeout(() => {
        this.runCode();
      }, 120);
    } catch (e) {
      this.showToast('打开示例失败');
      console.error('打开试跑示例失败:', JSON.stringify(e));
    }
  }

  private async openExternalUriInTab(fileUri: string): Promise<void> {
    if (!fileUri) { return; }
    const existingTab = this.tabs.find(t => t.filePath === fileUri);
    if (existingTab) {
      this.switchToTab(existingTab.id);
      return;
    }
    const file = fileIo.openSync(fileUri, fileIo.OpenMode.READ_ONLY);
    const stat = fileIo.statSync(file.fd);
    const arrayBuffer = new ArrayBuffer(stat.size);
    const readLen = fileIo.readSync(file.fd, arrayBuffer);
    fileIo.closeSync(file);

    const textDecoder = util.TextDecoder.create('utf-8', { ignoreBOM: true });
    const fileContent = textDecoder.decodeToString(new Uint8Array(arrayBuffer.slice(0, readLen)));
    const extractedFileName = this.extractFileName(fileUri);
    const language = this.getLanguageFromFileName(extractedFileName);

    const newTab = new FileTab(FileTab.generateId(), extractedFileName, fileUri, fileContent, language);
    this.tabs = [...this.tabs, newTab];
    this.switchToTab(newTab.id);
    this.addRecentFile(fileUri, extractedFileName);
    this.showToast('文件已打开');
  }

  private async handlePendingWantUri(): Promise<void> {
    const pending = AppStorage.get<string>('pendingWantUri') || '';
    if (!pending) { return; }
    AppStorage.setOrCreate('pendingWantUri', '');
    try {
      if (pending.startsWith('file://') || pending.startsWith('/')) {
        const resolved = this.fileManager.resolveUriToPath(pending);
        if (resolved && this.fileManager.fileExists(resolved)) {
          this.openFileFromPath(resolved);
          return;
        }
        await this.openExternalUriInTab(pending);
      }
    } catch (e) {
      console.error('打开外部传入文件失败:', JSON.stringify(e));
    }
  }

  private restoreDraftSession(): void {
    const snapshot = this.draftService.load();
    if (!snapshot || snapshot.tabs.length === 0) { return; }
    if (snapshot.workspacePath && this.fileManager.fileExists(snapshot.workspacePath)) {
      this.fileManager.setWorkspaceDir(snapshot.workspacePath);
      this.workspacePath = this.fileManager.getWorkspacePath();
      this.loadInternalFiles();
    }
    const restoredTabs: FileTab[] = snapshot.tabs
      .filter((entry: DraftTabEntry) => {
        if (entry.isModified || !entry.filePath) { return true; }
        if (entry.filePath.startsWith(this.fileManager.getCodesDir())) {
          return this.fileManager.fileExists(entry.filePath);
        }
        return true;
      })
      .map((entry: DraftTabEntry): FileTab => {
        const tab = new FileTab(entry.id, entry.fileName, entry.filePath, entry.content, entry.language);
        tab.isModified = entry.isModified;
        return tab;
      });
    if (restoredTabs.length === 0) { return; }
    this.tabs = restoredTabs;
    const target = restoredTabs.find((t: FileTab) => t.id === snapshot.activeTabId) || restoredTabs[0];
    this.currentTabId = target.id;
    this.content = target.content;
    this.fileName = target.fileName;
    this.filePath = target.filePath;
    this.isModified = target.isModified;
    this.language = target.language;
    this.lineCount = target.content.split('\n').length;
  }

  private saveDraftSession(immediate: boolean = false): void {
    this.saveCurrentTabState();
    const snapshot: DraftSessionSnapshot = {
      version: 1,
      activeTabId: this.currentTabId,
      workspacePath: this.fileManager.getCodesDir(),
      tabs: this.tabs.map((tab: FileTab): DraftTabEntry => ({
        id: tab.id,
        fileName: tab.fileName,
        filePath: tab.filePath,
        language: tab.language,
        content: tab.content,
        isModified: tab.isModified
      }))
    };
    if (immediate) {
      this.draftService.save(snapshot);
    } else {
      this.draftService.scheduleSave(snapshot, 1000);
    }
  }

  /**
   * 重命名内部文件
   */
  private renameInternalFile(file: FileItem) {
    this.renameTargetFile = file;
    this.renameDialogController = new CustomDialogController({
      builder: NewFileDialog({
        theme: this.currentTheme,
        bgColor: this.currentTheme.colors.surface,
        inputBgColor: this.currentTheme.colors.background,
        textColor: this.currentTheme.colors.text,
        secondaryTextColor: this.currentTheme.colors.textSecondary,
        primaryColor: this.currentTheme.colors.primary,
        titleText: '重命名',
        confirmText: '保存',
        initialName: file.name,
        placeholderText: '例如: main.ts',
        onConfirm: (newName: string) => {
          this.handleRenameFile(this.renameTargetFile, newName);
        }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: true
    });

    this.renameDialogController.open();
  }

  private handleRenameFile(file: FileItem | null, newName: string) {
    if (!file) {
      return;
    }
    const trimmedName = newName.trim();
    if (!trimmedName) {
      this.showToast('文件名不能为空');
      return;
    }

    if (trimmedName === file.name) {
      return;
    }

    if (trimmedName.includes('/') || trimmedName.includes('\\')) {
      this.showToast('文件名不能包含路径符号');
      return;
    }

    const dir = file.path.substring(0, file.path.lastIndexOf('/'));
    const newPathCandidate = `${dir}/${trimmedName}`;
    if (this.fileManager.fileExists(newPathCandidate)) {
      this.showToast('同名文件已存在');
      return;
    }

    try {
      const newPath = this.fileManager.renameFile(file.path, trimmedName);
      const newLanguage = this.getLanguageFromFileName(trimmedName);

      this.tabs.forEach((tab) => {
        if (tab.filePath === file.path) {
          tab.filePath = newPath;
          tab.fileName = trimmedName;
          tab.language = newLanguage;
        }
      });

      if (this.filePath === file.path) {
        this.filePath = newPath;
        this.fileName = trimmedName;
        this.language = newLanguage;
      }

      this.loadInternalFiles();
      this.showToast('重命名成功');
    } catch (e) {
      this.showToast('重命名失败');
      console.error('重命名失败:', JSON.stringify(e));
    }
  }

  /**
   * 删除内部文件
   */
  private deleteInternalFile(file: FileItem) {
    this.getUIContext().getPromptAction().showDialog({
      title: '确认删除',
      message: `确定要删除 ${file.name} 吗？`,
      buttons: [
        { text: '取消', color: this.currentTheme.colors.textSecondary },
        { text: '删除', color: '#FF4444' }
      ]
    }).then((result) => {
      if (result.index === 1) {
        try {
          this.fileManager.deleteFile(file.path);
          this.loadInternalFiles();
          
          // 如果文件或目录下的文件在标签中打开，移除对应标签
          const affected = this.tabs.filter(t =>
            t.filePath === file.path || (file.isDirectory && t.filePath.startsWith(file.path + '/'))
          );
          affected.forEach((tab: FileTab) => { this.removeTab(tab.id); });
          
          this.showToast('文件已删除');
        } catch (e) {
          this.showToast('删除文件失败');
        }
      }
    });
  }

  /**
   * 打开模板对话框
   */
  private openTemplateDialog() {
    // 重新创建对话框以使用最新主题
    this.templateDialogController = new CustomDialogController({
      builder: TemplateDialog({
        theme: this.currentTheme,
        bgColor: this.currentTheme.colors.surface,
        textColor: this.currentTheme.colors.text,
        primaryColor: this.currentTheme.colors.primary,
        initialLanguage: this.language,
        onConfirm: (template: CodeTemplate) => {
          this.insertTemplate(template);
        }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      customStyle: true
    });
    
    this.templateDialogController.open();
  }
  
  /**
   * 插入模板代码
   */
  private insertTemplate(template: CodeTemplate) {
    if (this.content) {
      // 如果有内容，在末尾添加
      this.content += '\n\n' + template.code;
    } else {
      // 如果是空文件，直接插入
      this.content = template.code;
    }
    
    // 更新语言类型
    this.language = template.language;
    
    // 自动更新文件名后缀
    const newSuffix = this.languageRegistry.getPreferredSuffix(template.language);
    
    // 如果是未命名文件，替换后缀
    if (this.fileName === '未命名') {
      this.fileName = '未命名' + newSuffix;
    } else {
      // 如果是已命名文件，替换现有后缀
      const lastDotIndex = this.fileName.lastIndexOf('.');
      if (lastDotIndex > 0) {
        this.fileName = this.fileName.substring(0, lastDotIndex) + newSuffix;
      } else {
        this.fileName = this.fileName + newSuffix;
      }
    }
    
    this.isModified = true;
    this.lineCount = this.content.split('\n').length;
    this.saveCurrentTabState();
    
    this.showToast(`已插入模板: ${template.name}`);
  }
  
  /**
   * 切换文件浏览器显示
   */
    private toggleFileBrowser() {
      this.getUIContext().animateTo({
        curve: nativeSpringCurve()
      }, () => {
        this.showFileBrowser = !this.showFileBrowser;
        this.sidebarWidth = this.showFileBrowser ? 200 : 0;
      });
    }}
