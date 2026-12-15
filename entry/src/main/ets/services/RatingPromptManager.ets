import { common, Want } from '@kit.AbilityKit';
import { commentManager, productViewManager } from '@kit.AppGalleryKit';
import { preferences } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { UIContext } from '@kit.ArkUI';

const PREF_FILE = 'origo_code_rating_prefs';
const KEY_FIRST_LAUNCH_AT = 'first_launch_at';
const KEY_LAUNCH_COUNT = 'launch_count';
const KEY_POSITIVE_ACTIONS = 'positive_actions';
const KEY_DISMISS_COUNT = 'dismiss_count';
const KEY_LAST_PROMPT_AT = 'last_prompt_at';
const KEY_PERMANENTLY_SILENCED = 'permanently_silenced';

export const RATING_PROMPT_VISIBLE_KEY = 'ratingPromptVisible';
export const RATING_PROMPT_COPY_INDEX_KEY = 'ratingPromptCopyIndex';

const BUNDLE_NAME = 'com.niki.xxcode';
const MIN_DAYS_SINCE_INSTALL = 3;
const MIN_LAUNCH_COUNT = 3;
const MIN_POSITIVE_ACTIONS = 2;
const COOLDOWN_MS = 14 * 24 * 60 * 60 * 1000;
const MAX_DISMISS_COUNT = 3;
const FIRST_PROMPT_PROBABILITY = 0.25;
const REPEAT_PROMPT_PROBABILITY = 0.15;

export class RatingPromptManager {
  private static instance: RatingPromptManager | undefined = undefined;

  static get shared(): RatingPromptManager {
    if (!RatingPromptManager.instance) {
      RatingPromptManager.instance = new RatingPromptManager();
    }
    return RatingPromptManager.instance;
  }

  private prefs: preferences.Preferences | undefined = undefined;
  private initialized: boolean = false;
  private visible: boolean = false;
  private firstLaunchAt: number = 0;
  private launchCount: number = 0;
  private positiveActions: number = 0;
  private dismissCount: number = 0;
  private lastPromptAt: number = 0;
  private permanentlySilenced: boolean = false;
  private checkedThisSession: boolean = false;
  private delayTimerId: number = -1;

  private constructor() {
    AppStorage.setOrCreate(RATING_PROMPT_VISIBLE_KEY, false);
    AppStorage.setOrCreate(RATING_PROMPT_COPY_INDEX_KEY, 0);
  }

  async initialize(context: common.UIAbilityContext): Promise<void> {
    if (this.initialized) {
      return;
    }
    try {
      this.prefs = await preferences.getPreferences(context, { name: PREF_FILE });
      const now = Date.now();
      const storedFirst = Number(await this.prefs.get(KEY_FIRST_LAUNCH_AT, 0));
      if (storedFirst <= 0) {
        this.firstLaunchAt = now;
        await this.putValue(KEY_FIRST_LAUNCH_AT, now);
      } else {
        this.firstLaunchAt = storedFirst;
      }
      this.launchCount = Number(await this.prefs.get(KEY_LAUNCH_COUNT, 0)) + 1;
      await this.putValue(KEY_LAUNCH_COUNT, this.launchCount);

      this.positiveActions = Number(await this.prefs.get(KEY_POSITIVE_ACTIONS, 0));
      this.dismissCount = Number(await this.prefs.get(KEY_DISMISS_COUNT, 0));
      this.lastPromptAt = Number(await this.prefs.get(KEY_LAST_PROMPT_AT, 0));
      this.permanentlySilenced = Boolean(await this.prefs.get(KEY_PERMANENTLY_SILENCED, false));
      this.initialized = true;
    } catch (_) {
      this.initialized = false;
    }
  }

  recordPositiveAction(): void {
    this.positiveActions += 1;
    void this.putValue(KEY_POSITIVE_ACTIONS, this.positiveActions);
  }

  schedulePostActionCheck(existingFileCount: number = 0): void {
    this.scheduleCheck(existingFileCount, 900);
  }

  scheduleColdLaunchCheck(existingFileCount: number = 0): void {
    this.scheduleCheck(existingFileCount, 1800);
  }

  private scheduleCheck(existingFileCount: number, delayMs: number): void {
    if (this.delayTimerId !== -1) {
      clearTimeout(this.delayTimerId);
      this.delayTimerId = -1;
    }
    this.delayTimerId = setTimeout(() => {
      this.delayTimerId = -1;
      this.tryTriggerProbabilistic(existingFileCount);
    }, delayMs);
  }

  private tryTriggerProbabilistic(existingFileCount: number): void {
    if (!this.initialized || this.visible || this.checkedThisSession || this.permanentlySilenced) {
      return;
    }
    if (this.dismissCount >= MAX_DISMISS_COUNT) {
      this.permanentlySilenced = true;
      void this.putValue(KEY_PERMANENTLY_SILENCED, true);
      return;
    }
    const now = Date.now();
    const daysSinceFirst = (now - this.firstLaunchAt) / (24 * 60 * 60 * 1000);
    const meetsTenure = daysSinceFirst >= MIN_DAYS_SINCE_INSTALL || this.launchCount >= MIN_LAUNCH_COUNT;
    const totalPositives = Math.max(this.positiveActions, existingFileCount);
    if (!meetsTenure || totalPositives < MIN_POSITIVE_ACTIONS) {
      return;
    }
    if (this.lastPromptAt > 0 && (now - this.lastPromptAt) < COOLDOWN_MS) {
      return;
    }

    // 单次会话最多判定一次，避免反复打扰
    this.checkedThisSession = true;
    const probability = this.dismissCount === 0 ? FIRST_PROMPT_PROBABILITY : REPEAT_PROMPT_PROBABILITY;
    if (Math.random() >= probability) {
      return;
    }

    this.lastPromptAt = now;
    void this.putValue(KEY_LAST_PROMPT_AT, now);
    this.showOverlay();
  }

  openManually(): void {
    this.showOverlay();
  }

  private showOverlay(): void {
    const nextCopyIndex = Math.random() < 0.5 ? 0 : 1;
    AppStorage.setOrCreate(RATING_PROMPT_COPY_INDEX_KEY, nextCopyIndex);
    this.visible = true;
    AppStorage.setOrCreate(RATING_PROMPT_VISIBLE_KEY, true);
  }

  private hideOverlay(): void {
    this.visible = false;
    AppStorage.setOrCreate(RATING_PROMPT_VISIBLE_KEY, false);
  }

  dismissForLater(): void {
    this.hideOverlay();
    this.dismissCount += 1;
    this.lastPromptAt = Date.now();
    void this.putValue(KEY_DISMISS_COUNT, this.dismissCount);
    void this.putValue(KEY_LAST_PROMPT_AT, this.lastPromptAt);
    if (this.dismissCount >= MAX_DISMISS_COUNT) {
      this.permanentlySilenced = true;
      void this.putValue(KEY_PERMANENTLY_SILENCED, true);
    }
  }

  silencePermanently(): void {
    this.hideOverlay();
    this.permanentlySilenced = true;
    void this.putValue(KEY_PERMANENTLY_SILENCED, true);
  }

  async openStoreReview(context: common.UIAbilityContext | undefined, uiContext: UIContext): Promise<void> {
    this.hideOverlay();
    this.permanentlySilenced = true;
    void this.putValue(KEY_PERMANENTLY_SILENCED, true);

    if (!context) {
      this.showToast(uiContext, '感谢支持，可前往华为应用市场搜索「元代码」好评');
      return;
    }

    if (canIUse('SystemCapability.AppGalleryService.Distribution.Comment')) {
      try {
        await commentManager.showCommentDialog(context);
        return;
      } catch (err) {
        const bizErr = err as BusinessError;
        if (bizErr && (bizErr.code === 1021500007 || bizErr.code === 1021500009)) {
          this.showToast(uiContext, '感谢你之前的好评支持，祝使用愉快');
          return;
        }
      }
    }

    this.fallbackOpenAppGallery(context, uiContext);
  }

  private fallbackOpenAppGallery(context: common.UIAbilityContext, uiContext: UIContext): void {
    try {
      const want: Want = {
        parameters: {
          bundleName: BUNDLE_NAME
        }
      };
      productViewManager.loadProduct(context, want, {
        onError: () => {
          this.showToast(uiContext, '感谢支持，可前往华为应用市场搜索「元代码」好评');
        }
      });
    } catch (_) {
      this.showToast(uiContext, '感谢支持，可前往华为应用市场搜索「元代码」好评');
    }
  }

  private showToast(uiContext: UIContext, message: string): void {
    try {
      uiContext.getPromptAction().showToast({ message, duration: 2200 });
    } catch (_) {
    }
  }

  private async putValue(key: string, value: preferences.ValueType): Promise<void> {
    if (!this.prefs) {
      return;
    }
    try {
      await this.prefs.put(key, value);
      await this.prefs.flush();
    } catch (_) {
    }
  }
}
