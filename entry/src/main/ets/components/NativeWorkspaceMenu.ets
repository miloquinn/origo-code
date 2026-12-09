import { EditorState, EditorCallbacks } from './layouts/ResponsiveLayout';
import { CommandDescriptor } from '../core/extensions/CommandRegistry';

export class WorkspaceMenuParams {
  extensionCommands: CommandDescriptor[];
  textColor: string;
  showFileBrowser: boolean;
  showMarkdownPreview: boolean;
  callbacks: EditorCallbacks;
  compact: boolean;

  constructor(state: EditorState, callbacks: EditorCallbacks, compact: boolean) {
    this.extensionCommands = state.extensionCommands;
    this.textColor = state.currentTheme.colors.text;
    this.showFileBrowser = state.showFileBrowser;
    this.showMarkdownPreview = state.showMarkdownPreview;
    this.callbacks = callbacks;
    this.compact = compact;
  }
}

@Component
struct NativeWorkspaceActionsMenu {
  @Require @Prop params: WorkspaceMenuParams;

  @Builder
  fileMenu() {
    Menu() {
      MenuItem({ content: '新建文件' }).onClick(() => this.params.callbacks.onNewFile())
      MenuItem({ content: '打开文件' }).onClick(() => this.params.callbacks.onOpenFile())
      MenuItem({ content: '打开工作区' }).onClick(() => this.params.callbacks.onOpenWorkspace())
      MenuItem({ content: '导入到工作区' }).onClick(() => this.params.callbacks.onImportFile())
      MenuItem({ content: '另存为 / 导出' }).onClick(() => this.params.callbacks.onExportFile())
    }
  }

  @Builder
  extensionMenu() {
    Menu() {
      ForEach(this.params.extensionCommands, (command: CommandDescriptor) => {
        MenuItem({ content: command.title }).onClick(() => this.params.callbacks.onExecuteExtensionCommand(command.id))
      }, (command: CommandDescriptor) => command.id)
    }
  }

  build() {
    Menu() {
      MenuItem({ content: '命令面板' }).onClick(() => this.params.callbacks.onToggleCommandPalette())
      MenuItem({ content: '文件操作', builder: this.fileMenu })
      if (!this.params.compact) {
        MenuItem({ content: this.params.showFileBrowser ? '收起文件列表' : '显示文件列表' })
          .onClick(() => this.params.callbacks.onToggleFileBrowser())
      }
      MenuItem({ content: '查找与替换' }).onClick(() => this.params.callbacks.onToggleSearchBar())
      MenuItem({ content: '项目搜索' }).onClick(() => this.params.callbacks.onToggleWorkspaceSearchPanel())
      MenuItem({ content: this.params.showMarkdownPreview ? '关闭 Markdown 预览' : 'Markdown 预览' })
        .onClick(() => this.params.callbacks.onToggleMarkdownPreview())
      MenuItem({ content: '格式化代码' }).onClick(() => this.params.callbacks.onFormatCode())
      MenuItem({ content: '扩展命令', builder: this.extensionMenu })
      MenuItem({ content: '插件管理' }).onClick(() => this.params.callbacks.onOpenPlugins())
      MenuItem({ content: '构建 / 打包' }).onClick(() => this.params.callbacks.onBuildCode())
      MenuItem({ content: '导出编译产物' }).onClick(() => this.params.callbacks.onOpenBuildArtifacts())
      MenuItem({ content: '从模板创建' }).onClick(() => this.params.callbacks.onOpenTemplateDialog())
      MenuItem({ content: '运行配置' }).onClick(() => this.params.callbacks.onToggleRunConfigPanel())
      MenuItem({ content: '设置' }).onClick(() => this.params.callbacks.onOpenSettings())
    }
    .fontColor(this.params.textColor)
  }
}

@Builder
export function workspaceActionsMenu(params: WorkspaceMenuParams) {
  NativeWorkspaceActionsMenu({ params: params })
}
