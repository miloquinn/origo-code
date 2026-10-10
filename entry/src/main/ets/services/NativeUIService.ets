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
