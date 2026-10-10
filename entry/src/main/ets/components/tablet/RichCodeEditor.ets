/**
 * 实时语法高亮编辑器组件
 * 使用 RichEditor 实现 VSCode 风格的实时高亮
 */
import { ThemeColors } from '../../models/EditorModels'
import { SyntaxHighlightService, Token } from '../../services/SyntaxHighlightService'

@Component
export struct RichCodeEditor {
  @Prop content: string = ''
  @Prop language: string = 'typescript'
  @Prop fontSize: number = 14
  @Prop colors: ThemeColors

  onContentChange: (content: string) => void = () => {}
  onCursorChange: (line: number, column: number) => void = () => {}

  @State private currentContent: string = ''
  @State private isInitialized: boolean = false
  @State private needsUpdate: boolean = false
  private controller: RichEditorController = new RichEditorController()
  private syntaxService: SyntaxHighlightService = SyntaxHighlightService.getInstance()
  private isUpdating: boolean = false
  private updateTimer: number = -1

  aboutToAppear() {
    this.currentContent = this.content
    console.info('RichCodeEditor aboutToAppear, content length:', this.content.length)
  }

  aboutToDisappear() {
    if (this.updateTimer >= 0) {
      clearTimeout(this.updateTimer)
    }
  }

  /**
   * 应用语法高亮到富文本编辑器
   */
  private applyHighlighting(text: string): void {
    if (this.isUpdating) return
    this.isUpdating = true

    try {
      // 获取当前光标位置
      const selection = this.controller.getSelection()
      const caretOffset = selection.selection[0]

      // 清空编辑器内容
      const spans = this.controller.getSpans({ start: 0, end: -1 })
      if (spans.length > 0) {
        this.controller.deleteSpans({ start: 0, end: -1 })
      }

      // 如果文本为空，添加一个占位符防止编辑器崩溃
      if (text.length === 0) {
        this.controller.addTextSpan(' ', {
          style: {
            fontColor: this.colors.textPrimary,
            fontSize: this.fontSize,
            fontFamily: 'monospace'
          }
        })
        this.isUpdating = false
        return
      }

      // 按行处理语法高亮
      const lines = text.split('\n')
      let position = 0

      lines.forEach((line, lineIndex) => {
        if (line.length === 0) {
          // 空行：添加一个空格占位，然后换行
          this.controller.addTextSpan(' ', {
            style: {
              fontColor: this.colors.textPrimary,
              fontSize: this.fontSize,
              fontFamily: 'monospace'
            }
          })
          position++

          // 在每行末尾添加换行符（除了最后一行）
          if (lineIndex < lines.length - 1) {
            this.controller.addTextSpan('\n', {
              style: {
                fontColor: this.colors.textPrimary,
                fontSize: this.fontSize,
                fontFamily: 'monospace'
              }
            })
            position++
          }
        } else {
          // 对每一行进行语法高亮
          const tokens = this.syntaxService.tokenize(line, this.language)

          tokens.forEach((token: Token) => {
            const color = this.getTokenColor(token.type)
            this.controller.addTextSpan(token.value, {
              style: {
                fontColor: color,
                fontSize: this.fontSize,
                fontFamily: 'monospace'
              }
            })
            position += token.value.length
          })

          // 在每行末尾添加换行符（除了最后一行）
          if (lineIndex < lines.length - 1) {
            this.controller.addTextSpan('\n', {
              style: {
                fontColor: this.colors.textPrimary,
                fontSize: this.fontSize,
                fontFamily: 'monospace'
              }
            })
            position++
          }
        }
      })

      // 恢复光标位置
      if (caretOffset >= 0 && caretOffset <= position) {
        this.controller.setCaretOffset(caretOffset)
      }

      this.isInitialized = true
    } catch (error) {
      console.error('Apply highlighting error:', JSON.stringify(error))
    } finally {
      this.isUpdating = false
    }
  }

  /**
   * 获取 Token 颜色
   */
  private getTokenColor(type: string): ResourceColor {
    switch (type) {
      case 'keyword':
        return this.colors.syntaxKeyword
      case 'string':
        return this.colors.syntaxString
      case 'number':
        return this.colors.syntaxNumber
      case 'comment':
        return this.colors.syntaxComment
      case 'function':
        return this.colors.syntaxFunction
      case 'class':
      case 'type':
        return this.colors.syntaxClass
      case 'variable':
      case 'property':
        return this.colors.syntaxVariable
      case 'operator':
        return this.colors.syntaxOperator
      case 'decorator':
        return this.colors.syntaxDecorator
      case 'bracket':
      case 'punctuation':
        return this.colors.syntaxPunctuation
      default:
        return this.colors.textPrimary
    }
  }

  /**
   * 从 RichEditor 提取纯文本
   */
  private extractPlainText(): string {
    try {
      const spans = this.controller.getSpans({
        start: 0,
        end: -1
      })

      let text = ''
      spans.forEach((span: RichEditorTextSpanResult | RichEditorImageSpanResult) => {
        // 尝试将 span 转换为 RichEditorTextSpanResult
        const textSpan = span as RichEditorTextSpanResult
        if (textSpan && textSpan.value) {
          text += textSpan.value
        }
      })

      return text
    } catch (error) {
      console.error('Extract text error:', JSON.stringify(error))
      return ''
    }
  }

  build() {
    Column() {
      RichEditor({ controller: this.controller })
        .width('100%')
        .height('100%')
        .backgroundColor(this.colors.editorBg)
        .padding({ left: 16, right: 16, top: 16, bottom: 16 })
        .caretColor(this.colors.primary)
        .enableDataDetector(false)
        .copyOptions(CopyOptions.InApp)
        .onReady(() => {
          console.info('RichCodeEditor onReady, applying initial highlighting')
          // 初始化时应用语法高亮
          if (this.content && this.content.length > 0) {
            this.applyHighlighting(this.content)
          }
        })
        .onIMEInputComplete((value: RichEditorTextSpanResult) => {
          console.info('RichCodeEditor onIMEInputComplete')
          // 输入完成时重新应用语法高亮
          const text = this.extractPlainText()
          if (text !== this.currentContent) {
            this.currentContent = text
            this.onContentChange(text)

            // 清除之前的定时器
            if (this.updateTimer >= 0) {
              clearTimeout(this.updateTimer)
            }

            // 延迟应用高亮，避免频繁更新
            this.updateTimer = setTimeout(() => {
              console.info('RichCodeEditor applying highlighting after input')
              this.applyHighlighting(text)
            }, 200)
          }
        })
        .aboutToIMEInput((value: RichEditorInsertValue) => {
          // 输入时更新内容（不立即高亮，等输入完成）
          return true
        })
        .onSelect((value: RichEditorSelection) => {
          // 光标位置变化
          const text = this.extractPlainText()
          const caretOffset = value.selection[0]
          const beforeCursor = text.substring(0, caretOffset)
          const lines = beforeCursor.split('\n')
          const line = lines.length
          const column = lines[lines.length - 1].length + 1
          this.onCursorChange(line, column)
        })
    }
    .width('100%')
    .height('100%')
  }
}
