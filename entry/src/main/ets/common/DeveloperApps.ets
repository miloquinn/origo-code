import { common, Want } from '@kit.AbilityKit';
import { productViewManager } from '@kit.AppGalleryKit';
import { UIContext } from '@kit.ArkUI';

export interface DeveloperAppItem {
  bundleName: string;
  name: string;
  desc: string;
  icon: Resource;
}

export const DEVELOPER_APPS: DeveloperAppItem[] = [
  {
    bundleName: 'xin.origo.box',
    name: '元来',
    desc: '纯离线媒体与 PDF 工具箱',
    icon: $r('app.media.origo_app_box')
  },
  {
    bundleName: 'xin.origo.auth',
    name: '元契',
    desc: '纯离线 2FA 身份验证器',
    icon: $r('app.media.origo_app_auth')
  },
  {
    bundleName: 'com.niki.xxread',
    name: '元知',
    desc: '纯净优雅的鸿蒙阅读器',
    icon: $r('app.media.origo_app_read')
  }
];

/** 仅由用户显式点击调用官方 AppGalleryKit 拉起同开发者应用详情页。 */
export function openDeveloperAppInStore(
  context: common.UIAbilityContext | null | undefined,
  uiContext: UIContext,
  app: DeveloperAppItem
): void {
  if (!context) {
    try {
      uiContext.getPromptAction().showToast({ message: `可在华为应用市场搜索「${app.name}」查看`, duration: 2200 });
    } catch (_) {
    }
    return;
  }
  try {
    const want: Want = {
      parameters: {
        bundleName: app.bundleName
      }
    };
    productViewManager.loadProduct(context, want, {
      onError: () => {
        try {
          uiContext.getPromptAction().showToast({ message: `可在华为应用市场搜索「${app.name}」查看`, duration: 2200 });
        } catch (_) {
        }
      }
    });
  } catch (_) {
    try {
      uiContext.getPromptAction().showToast({ message: `可在华为应用市场搜索「${app.name}」查看`, duration: 2200 });
    } catch (_) {
    }
  }
}
