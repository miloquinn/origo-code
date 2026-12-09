import { deviceInfo } from '@kit.BasicServicesKit';
import { uiMaterial } from '@kit.ArkUI';
import { hdsMaterial } from '@kit.UIDesignKit';

// New material APIs must never be called on an older runtime.
export class NativeUIService {
  static logCapabilities(): void {
    console.info(`origo-native api=${deviceInfo.sdkApiVersion} floating=${NativeUIService.hasFloatingTabs()} interactive=${NativeUIService.hasInteractiveMaterial()}`);
    if (deviceInfo.sdkApiVersion >= 26) {
      console.info(`origo-native material-state=${uiMaterial.getMaterialInfo().state}`);
    }
    if (deviceInfo.sdkApiVersion >= 23) {
      console.info(`origo-native hds-material-types=${hdsMaterial.getSystemMaterialTypes().join(',')}`);
    }
  }
  static hasDesignKit(): boolean {
    // HdsNavigation's component safe-area controls require API 20.
    return deviceInfo.sdkApiVersion >= 20;
  }

  static hasFloatingTabs(): boolean {
    return deviceInfo.sdkApiVersion >= 23;
  }

  static hasSmallNavigationTitle(): boolean { return deviceInfo.sdkApiVersion >= 23; }

  static hasComponentSafeArea(): boolean { return deviceInfo.sdkApiVersion >= 20; }

  static hasListItemCards(): boolean {
    return deviceInfo.sdkApiVersion >= 20 && canIUse('SystemCapability.UIDesign.HDSComponent.Full');
  }

  static materialType(): hdsMaterial.MaterialType {
    if (deviceInfo.sdkApiVersion < 23) {
      return hdsMaterial.MaterialType.NONE;
    }
    const types = hdsMaterial.getSystemMaterialTypes();
    return types.includes(hdsMaterial.MaterialType.IMMERSIVE) ?
      hdsMaterial.MaterialType.IMMERSIVE : hdsMaterial.MaterialType.NONE;
  }

  static hasInteractiveMaterial(): boolean {
    return deviceInfo.sdkApiVersion >= 26 && uiMaterial.isImmersiveMaterialSupported();
  }

  static hasTextBackgroundStyle(): boolean {
    return deviceInfo.sdkApiVersion >= 18;
  }
}

// Expand both the position and size; a percentage height leaves the viewport shortened.
export class NativeFullViewport implements AttributeModifier<CommonAttribute> {
  applyNormalAttribute(component: CommonAttribute): void {
    if (NativeUIService.hasComponentSafeArea()) {
      component.height(LayoutPolicy.matchParent)
        .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM]);
    } else {
      component.height('100%');
    }
  }
}

export class NativeTitleInset implements AttributeModifier<CommonAttribute> {
  private topInset: number;
  constructor(topInset: number) { this.topInset = topInset; }
  applyNormalAttribute(component: CommonAttribute): void {
    if (NativeUIService.hasComponentSafeArea()) {
      component.safeAreaPadding({ top: this.topInset });
    }
  }
}

export class NativeActionMaterial implements AttributeModifier<ButtonAttribute> {
  private textColor: string;
  constructor(textColor: string = '#FFFFFF') { this.textColor = textColor; }
  applyNormalAttribute(button: ButtonAttribute): void {
    if (NativeUIService.hasInteractiveMaterial()) {
      button.systemMaterial(new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.THIN,
        interactive: true,
        applyShadow: true,
        lightEffect: {}
      }));
      button.fontColor(this.textColor);
    }
  }
}

// Keep system material separate from text surfaces. Older runtimes use the theme surface.
export class NativePanelMaterial implements AttributeModifier<CommonAttribute> {
  private fallbackColor: string;
  private enabled: boolean;
  private floating: boolean;

  constructor(fallbackColor: string, enabled: boolean = true, floating: boolean = false) {
    this.fallbackColor = fallbackColor;
    this.enabled = enabled;
    this.floating = floating;
  }

  applyNormalAttribute(panel: CommonAttribute): void {
    if (this.enabled && NativeUIService.hasInteractiveMaterial()) {
      panel.systemMaterial(new uiMaterial.ImmersiveMaterial({
        style: this.floating ? uiMaterial.ImmersiveStyle.THIN : uiMaterial.ImmersiveStyle.REGULAR,
        interactive: false,
        applyShadow: this.floating,
        lightEffect: {}
      }));
    } else {
      if (deviceInfo.sdkApiVersion >= 26) { panel.systemMaterial(undefined); }
      panel.backgroundColor(this.fallbackColor);
    }
  }
}
