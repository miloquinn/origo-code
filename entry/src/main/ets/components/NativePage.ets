import { router } from '@kit.ArkUI';
import {
  HdsNavigation, HdsNavigationTitleMode, HdsNavigationTitleBarOptions,
  HdsNavigationMenuItemOptions, HdsNavigationTitle, TitleSize, ScrollEffectType, hdsMaterial
} from '@kit.UIDesignKit';
import { Theme, ThemeService } from '../services/ThemeService';
import { NativeUIService, NativeFullViewport } from '../services/NativeUIService';
import { SystemBarService } from '../services/SystemBarService';

// HDS MINI's single-title area, excluding the window's measured status-bar inset.
export const NATIVE_MINI_TITLE_HEIGHT: number = 56;

export function nativeTitleTopInset(uiContext: UIContext, topRectHeightPx: number): number {
  return NativeUIService.hasDesignKit() ?
    NATIVE_MINI_TITLE_HEIGHT + uiContext.px2vp(topRectHeightPx) : 0;
}

export function nativeBottomInset(uiContext: UIContext, bottomRectHeightPx: number): number {
  return uiContext.px2vp(bottomRectHeightPx);
}

@Component
export struct NativePage {
  @Prop title: ResourceStr = '元代码';
  @Prop subtitle: ResourceStr = '';
  @Prop showBack: boolean = true;
  @Prop pageBackground: ResourceColor | undefined = undefined;
  @Prop @Watch('updateSystemBars') theme: Theme = ThemeService.getInstance().getCurrentTheme();
  @StorageProp('topRectHeight') topRectHeight: number = 0;
  @Prop menus: HdsNavigationMenuItemOptions[] = [];
  scrollControllers: () => Scroller[] = () => [];
  @BuilderParam content: () => void = this.emptyContent;
  @BuilderParam legacyActions: () => void = this.emptyContent;

  @Builder
  emptyContent() {}

  aboutToAppear(): void { this.updateSystemBars(); }

  private updateSystemBars(): void {
    const dark = this.theme.id !== 'light' && this.theme.id !== 'harmony-light';
    if (dark) { SystemBarService.getInstance().setDarkStatusBar(); }
    else { SystemBarService.getInstance().setLightStatusBar(); }
  }

  @Builder
  legacyTitle() {
    Row({ space: 12 }) {
      if (this.showBack) {
        Button('返回').fontColor(this.theme.colors.primary).backgroundColor(Color.Transparent)
          .onClick(() => router.back())
      }
      Text(this.title).fontSize(20).fontWeight(FontWeight.Medium).fontColor(this.theme.colors.text)
    }
  }

  private titleOptions(): HdsNavigationTitleBarOptions {
    // HDS needs plain menu descriptors rather than the @Prop array's observed proxies.
    const menuItems: HdsNavigationMenuItemOptions[] = this.menus.map((item: HdsNavigationMenuItemOptions): HdsNavigationMenuItemOptions => {
      return { content: {
        icon: item.content?.icon, label: item.content?.label, isEnabled: item.content?.isEnabled,
        action: item.content?.action, componentId: item.content?.componentId, type: item.content?.type
      }, badge: item.badge };
    });
    const title: HdsNavigationTitle = { mainTitle: this.title };
    if (this.subtitle) { title.subTitle = this.subtitle; }
    if (NativeUIService.hasSmallNavigationTitle()) { title.mainTitleSize = TitleSize.TITLE_S; }
    const options: HdsNavigationTitleBarOptions = {
      content: {
        title: title,
        menu: { value: menuItems, maxCount: 3 },
        backIcon: { action: () => router.back(), label: '返回' }
      },
      style: {
        scrollEffectOpts: {
          enableScrollEffect: this.scrollControllers().length > 0,
          scrollEffectType: NativeUIService.hasFloatingTabs() ? ScrollEffectType.GRADIENT_BLUR : ScrollEffectType.COMMON_BLUR
        },
        originalStyle: {
          // Use the system material's tint and blur instead of an opaque page-color backplate.
          backgroundStyle: { maskExtraHeight: 0 },
          contentStyle: {
            titleStyle: {
              mainTitleColor: this.theme.colors.text,
              subTitleColor: this.theme.colors.textSecondary
            },
            menuStyle: { iconColor: this.theme.colors.text, textColor: this.theme.colors.primary },
            backIconStyle: { backgroundColor: Color.Transparent, iconColor: this.theme.colors.text }
          }
        }
      }
    };
    // Keep application theme colors as the native backdrop changes during scrolling.
    options.style!.scrollEffectStyle = {
      backgroundStyle: { maskExtraHeight: 0 },
      contentStyle: options.style!.originalStyle!.contentStyle
    };
    if (!NativeUIService.hasFloatingTabs()) {
      // Older HDS follows system colors; tint its native blur for an application-selected theme.
      options.style!.originalStyle!.backgroundStyle!.backgroundColor =
        this.pageBackground ?? this.theme.colors.background;
      options.style!.scrollEffectStyle.backgroundStyle = {
        backgroundColor: '#E6' + this.theme.colors.background.slice(1), maskExtraHeight: 0
      };
    }
    if (NativeUIService.hasComponentSafeArea()) {
      options.avoidLayoutSafeArea = true;
      options.enableComponentSafeArea = true;
    }
    if (NativeUIService.hasFloatingTabs()) {
      // Keep native glass visible at rest, then soften it as content scrolls underneath.
      options.style!.originalStyle!.backgroundStyle!.blurRadius = 12;
      options.style!.scrollEffectStyle.backgroundStyle!.blurRadius = 20;
      options.style!.systemMaterialEffect = {
        materialType: NativeUIService.materialType(), materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
      };
    }
    return options;
  }

  @Builder
  designKitPage() {
    if (NativeUIService.hasFloatingTabs()) {
      HdsNavigation() {
        this.content()
      }
      .titleBar(this.titleOptions())
      // HDS extensions are unavailable on the generic AttributeModifier wrapper.
      .withTheme({ enableThemeColorMode: true })
      .bindToScrollable(this.scrollControllers())
      .titleMode(HdsNavigationTitleMode.MINI)
      .hideBackButton(!this.showBack)
      .mode(NavigationMode.Stack)
      .hideToolBar(true)
      .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
      .width('100%')
      .height('100%')
      .backgroundColor(this.pageBackground ?? this.theme.colors.background)
    } else {
        HdsNavigation() {
          this.content()
        }
        .titleBar(this.titleOptions())
        .bindToScrollable(this.scrollControllers())
        .titleMode(HdsNavigationTitleMode.MINI)
        .hideBackButton(!this.showBack)
        .mode(NavigationMode.Stack)
        .hideToolBar(true)
        .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
        .width('100%')
        .height('100%')
        .backgroundColor(this.pageBackground ?? this.theme.colors.background)
    }
  }

  build() {
    WithTheme({ colorMode: this.theme.id === 'light' || this.theme.id === 'harmony-light' ?
      ThemeColorMode.LIGHT : ThemeColorMode.DARK }) {
      if (NativeUIService.hasDesignKit()) {
        this.designKitPage()
      } else {
        Navigation() {
          this.content()
        }
        .title(this.showBack ? this.legacyTitle : this.title)
        .menus(this.legacyActions)
        .titleMode(NavigationTitleMode.Mini)
        .hideBackButton(true)
        .mode(NavigationMode.Stack)
        .hideToolBar(true)
        .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.BOTTOM])
        .width('100%')
        .height('100%')
        .backgroundColor(this.pageBackground ?? this.theme.colors.background)
        .padding({ top: this.getUIContext().px2vp(this.topRectHeight) })
      }
    }
  }
}

@Component
export struct NativeScrollPage {
  @Prop title: ResourceStr = '元代码';
  @Prop subtitle: ResourceStr = '';
  @Prop showBack: boolean = true;
  @Prop pageBackground: ResourceColor | undefined = undefined;
  @Prop theme: Theme = ThemeService.getInstance().getCurrentTheme();
  @Prop menus: HdsNavigationMenuItemOptions[] = [];
  @Prop maxContentWidth: number = 760;
  @Prop horizontalPadding: number = 16;
  @Prop topSpacing: number = 16;
  @Prop bottomSpacing: number = 24;
  // Pass scroller as a plain field so @Prop never deep-copies the controller identity.
  scroller: Scroller = new Scroller();
  @BuilderParam content: () => void = this.emptyScrollContent;
  @BuilderParam legacyActions: () => void = this.emptyScrollContent;
  @StorageProp('topRectHeight') topRectHeight: number = 0;
  @StorageProp('bottomRectHeight') bottomRectHeight: number = 0;

  @Builder
  emptyScrollContent() {}

  @Builder
  scrollBody() {
    Scroll(this.scroller) {
      Column() {
        this.content()
      }
      .width('100%')
      .constraintSize({ maxWidth: this.maxContentWidth })
      .alignItems(HorizontalAlign.Start)
      .padding({
        left: this.horizontalPadding,
        right: this.horizontalPadding,
        top: this.topSpacing + nativeTitleTopInset(this.getUIContext(), this.topRectHeight),
        bottom: this.bottomSpacing + nativeBottomInset(this.getUIContext(), this.bottomRectHeight)
      })
    }
    .width('100%')
    .align(Alignment.Top)
    .attributeModifier(new NativeFullViewport())
    .scrollBar(BarState.Auto)
    .edgeEffect(EdgeEffect.Spring)
    .backgroundColor(this.pageBackground ?? this.theme.colors.background)
  }

  build() {
    NativePage({
      title: this.title,
      subtitle: this.subtitle,
      showBack: this.showBack,
      pageBackground: this.pageBackground,
      theme: this.theme,
      menus: this.menus,
      scrollControllers: () => [this.scroller],
      legacyActions: () => { this.legacyActions(); },
      content: () => { this.scrollBody(); }
    })
  }
}
