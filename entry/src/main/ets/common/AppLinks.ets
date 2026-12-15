import { common, Want } from '@kit.AbilityKit';

export const OFFICIAL_SITE_URL: string = 'https://code.origo.xin';
export const OFFICIAL_SITE_LABEL: string = 'code.origo.xin';
export const PRIVACY_POLICY_URL: string = 'https://code.origo.xin/privacy';
export const USER_TERMS_URL: string = 'https://code.origo.xin/terms';
export const SUPPORT_EMAIL: string = 'xorigo@outlook.com';

export const GITHUB_REPO_URL: string = 'https://github.com/miloquinn/origo-code';
export const GITHUB_REPO_LABEL: string = 'github.com/miloquinn/origo-code';
export const GITHUB_ISSUES_URL: string = 'https://github.com/miloquinn/origo-code/issues';
export const GITHUB_RELEASES_URL: string = 'https://github.com/miloquinn/origo-code/releases';

export const PLUGIN_CATALOG_URLS: string[] = [
  'https://cdn.jsdelivr.net/gh/miloquinn/origo-code@main/plugins/catalog.json',
  'https://raw.githubusercontent.com/miloquinn/origo-code/main/plugins/catalog.json'
];

export async function openExternalUrl(context: common.UIAbilityContext | null, url: string): Promise<boolean> {
  if (!context || !url) {
    return false;
  }
  try {
    const want: Want = {
      action: 'ohos.want.action.viewData',
      entities: ['entity.system.browsable'],
      uri: url
    };
    await context.startAbility(want);
    return true;
  } catch (error) {
    console.error('打开外部链接失败:', url, String(error));
    return false;
  }
}
