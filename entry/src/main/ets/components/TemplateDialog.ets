/**
 * 代码模板选择对话框
 */
import { CodeTemplate, CodeTemplateData } from '../models/CodeTemplateModel';
import { Theme, ThemeService } from '../services/ThemeService';
import { neutralPillBackground } from './NativeUIPrimitives';

@CustomDialog
export struct TemplateDialog {
  controller: CustomDialogController;
  @State selectedCategory: string = 'JavaScript';
  @State templates: CodeTemplate[] = [];
  @Prop theme: Theme = ThemeService.getInstance().getCurrentTheme();
  @Prop bgColor: ResourceColor = '#1E1E1E';
  @Prop textColor: ResourceColor = '#FFFFFF';
  @Prop primaryColor: ResourceColor = '#0A59F7';
  @Prop initialLanguage: string = 'javascript';
  onConfirm?: (template: CodeTemplate) => void;
  
  aboutToAppear() {
    const initial = CodeTemplateData.getAllTemplates().find((template: CodeTemplate) =>
      template.language === this.initialLanguage);
    if (initial) { this.selectedCategory = initial.category; }
    this.loadTemplates();
  }
  
  private loadTemplates() {
    this.templates = CodeTemplateData.getTemplatesByCategory(this.selectedCategory);
  }
  
  build() {
    Column() {
      // 标题
      Row() {
        Text($r('app.string.template_dialog_title'))
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.theme.colors.text)
          .layoutWeight(1)
        
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(18)
            .fontColor([this.theme.colors.textSecondary])
        }
        .width(32)
        .height(32)
        .backgroundColor(neutralPillBackground(this.theme))
        .onClick(() => {
          this.controller.close();
        })
      }
      .width('100%')
      .padding({ left: 20, right: 12, top: 16, bottom: 12 })
      
      Divider().strokeWidth(0.5).color(this.theme.colors.border)
      
      // 分类标签
      Scroll() {
        Row({ space: 8 }) {
          ForEach(CodeTemplateData.getCategories(), (category: string) => {
            Button(category)
              .fontSize(14)
              .fontColor(this.selectedCategory === category ? '#FFFFFF' : this.theme.colors.text)
              .backgroundColor(this.selectedCategory === category ? this.theme.colors.primary : neutralPillBackground(this.theme))
              .borderRadius(16)
              .padding({ left: 16, right: 16, top: 6, bottom: 6 })
              .onClick(() => {
                this.selectedCategory = category;
                this.loadTemplates();
              })
          }, (category: string) => category)
        }
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      
      Divider().strokeWidth(0.5).color(this.theme.colors.border)
      
      // 模板列表
      List({ space: 8 }) {
        ForEach(this.templates, (template: CodeTemplate) => {
          ListItem() {
            Column() {
              Row({ space: 8 }) {
                Column({ space: 4 }) {
                  Text(template.name)
                    .fontSize(16)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.theme.colors.text)
                  
                  Text(template.description)
                    .fontSize(13)
                    .fontColor(this.theme.colors.textSecondary)
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                
                SymbolGlyph($r('sys.symbol.chevron_right'))
                  .fontSize(16)
                  .fontColor([this.theme.colors.textSecondary])
              }
              .width('100%')
              .padding(16)
              .backgroundColor(this.theme.colors.background)
              .border({ width: 0.5, color: this.theme.colors.border })
              .borderRadius(12)
              .onClick(() => {
                if (this.onConfirm) {
                  this.onConfirm(template);
                }
                this.controller.close();
              })
            }
          }
        }, (template: CodeTemplate) => template.id)
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 12 })
      
      // 底部按钮
      Row({ space: 12 }) {
        Button($r('app.string.template_dialog_cancel'))
          .fontSize(16)
          .fontColor(this.theme.colors.text)
          .backgroundColor(neutralPillBackground(this.theme))
          .borderRadius(12)
          .layoutWeight(1)
          .onClick(() => {
            this.controller.close();
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 16 })
    }
    .width('90%')
    .constraintSize({ maxWidth: 520, maxHeight: '80%' })
    .backgroundColor(this.theme.colors.surface)
    .border({ width: 0.5, color: this.theme.colors.border })
    .borderRadius(16)
  }
}
