/**
 * 模板库页 - 液态玻璃设计
 * 浏览与插入代码模板（离线）
 */
import { NativePage } from '../components/NativePage';
import { router } from '@kit.ArkUI';
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { ThemeService, Theme } from '../services/ThemeService';
import { CodeTemplate, CodeTemplateData } from '../models/CodeTemplateModel';

@Entry
@Component
struct Templates {
  pageTransition() {
    PageTransitionEnter({ duration: 240, curve: Curve.EaseOut })
      .slide(SlideEffect.Right)
    PageTransitionExit({ duration: 240, curve: Curve.EaseIn })
      .slide(SlideEffect.Right)
  }
  @State currentTheme: Theme = ThemeService.getInstance().getCurrentTheme();
  @State categories: string[] = [];
  @State activeCategory: string = 'ALL';
  @State selectedTemplateId: string = '';
  @State previewVisible: boolean = false;
  @StorageProp('topRectHeight') topRectHeight: number = 0;
  @StorageProp('bottomRectHeight') bottomRectHeight: number = 0;

  private context: common.UIAbilityContext | null = null;
  private removeThemeListener?: () => void;
  private themeService: ThemeService = ThemeService.getInstance();

  aboutToAppear() {
    this.context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.removeThemeListener?.();
    this.removeThemeListener = this.themeService.onThemeChange((theme: Theme) => {
      this.currentTheme = theme;
    });
    this.categories = ['ALL', ...CodeTemplateData.getCategories()];
    const templates = CodeTemplateData.getAllTemplates();
    if (templates.length > 0) {
      this.selectedTemplateId = templates[0].id;
    }
  }

  private getFilteredTemplates(): CodeTemplate[] {
    if (this.activeCategory === 'ALL') {
      return CodeTemplateData.getAllTemplates();
    }
    return CodeTemplateData.getTemplatesByCategory(this.activeCategory);
  }

  private getSelectedTemplate(): CodeTemplate | undefined {
    return CodeTemplateData.getTemplateById(this.selectedTemplateId);
  }

  private selectCategory(category: string) {
    this.activeCategory = category;
    const list = this.getFilteredTemplates();
    if (list.length > 0) {
      this.selectedTemplateId = list[0].id;
    }
  }

  private insertTemplateToEditor() {
    try {
      if (!this.context) return;
      const selected = this.getSelectedTemplate();
      if (!selected) return;
      const store = preferences.getPreferencesSync(this.context, { name: 'templates' });
      store.putSync('pendingTemplateId', selected.id);
      store.flush();
      try {
        router.back();
      } catch (e) {
        router.pushUrl({ url: 'pages/CodeEditor' });
      }
    } catch (e) {
      console.error('插入模板失败:', JSON.stringify(e));
    }
  }

  aboutToDisappear() {
    this.removeThemeListener?.();
    this.removeThemeListener = undefined;
  }

  private goBack() {
    try {
      router.back();
    } catch (e) {
      console.error('router.back error:', JSON.stringify(e));
    }
  }

  build() {
    Stack() {
      WithTheme({ colorMode: this.currentTheme.id === 'light' || this.currentTheme.id === 'harmony-light' ?
        ThemeColorMode.LIGHT : ThemeColorMode.DARK }) {
        Stack() {
          NativePage({ title: $r('app.string.templates_title'), theme: this.currentTheme,
            content: () => { this.templatesContent(); } })
        }.width('100%').height('100%')
          .bindSheet($$this.previewVisible, this.previewContent, {
            title: { title: '模板预览' }, height: SheetSize.LARGE
          })
      }
    }.width('100%').height('100%')
  }

  @Builder
  templatesContent() {
    Column({ space: 16 }) {
      Select(this.categories.map((category: string): SelectOption => {
        return { value: category === 'ALL' ? '全部分类' : category };
      }))
        .selected(this.categories.indexOf(this.activeCategory))
        .value(this.activeCategory === 'ALL' ? '全部分类' : this.activeCategory)
        .onSelect((index: number) => this.selectCategory(this.categories[index]))
      List({ space: 8 }) {
        ForEach(this.getFilteredTemplates(), (template: CodeTemplate) => {
          ListItem() {
            Row({ space: 12 }) {
              Column({ space: 6 }) {
                Text(template.name).fontSize(16).fontColor(this.currentTheme.colors.text)
                Text(template.description).fontSize(13).fontColor(this.currentTheme.colors.textSecondary)
              }.alignItems(HorizontalAlign.Start).layoutWeight(1)
              Text(template.language.toUpperCase()).fontSize(11).fontColor(this.currentTheme.colors.primary)
            }.width('100%').padding(16).borderRadius(16).backgroundColor(this.currentTheme.colors.surface)
          }.onClick(() => { this.selectedTemplateId = template.id; this.previewVisible = true; })
        }, (template: CodeTemplate) => template.id)
      }.layoutWeight(1).width('100%').scrollBar(BarState.Auto)
    }.padding(16).width('100%').height('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  previewContent() {
    Column({ space: 16 }) {
      if (this.getSelectedTemplate()) {
        Text(this.getSelectedTemplate()!.name).fontSize(20).fontColor(this.currentTheme.colors.text)
        Text(this.getSelectedTemplate()!.description).fontSize(14).fontColor(this.currentTheme.colors.textSecondary)
        Scroll() {
          Text(this.getSelectedTemplate()!.code).fontFamily('monospace').fontSize(14).lineHeight(22)
            .fontColor(this.currentTheme.editor.text).width('100%').padding(16)
        }.layoutWeight(1).width('100%').borderRadius(16).backgroundColor(this.currentTheme.editor.background)
        Button($r('app.string.templates_insert')).width('100%').height(48)
          .onClick(() => { this.previewVisible = false; this.insertTemplateToEditor(); })
      }
    }.width('100%').height('100%').padding(24).alignItems(HorizontalAlign.Start)
      .backgroundColor(this.currentTheme.colors.background)
  }
}
