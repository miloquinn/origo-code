import { window } from '@kit.ArkUI';

export class SystemBarService {
  private static instance: SystemBarService = new SystemBarService();
  private mainWindow?: window.Window;
  private contentColor: string = '#FFFFFF';
  private constructor() {}

  static getInstance(): SystemBarService { return SystemBarService.instance; }

  attach(mainWindow: window.Window): void {
    this.mainWindow = mainWindow;
    this.apply();
  }

  detach(): void { this.mainWindow = undefined; }

  setDarkStatusBar(): void { this.contentColor = '#FFFFFF'; this.apply(); }
  setLightStatusBar(): void { this.contentColor = '#000000'; this.apply(); }

  setCustomStatusBar(statusBarColor: string, statusBarContentColor: string,
    navigationBarColor: string, navigationBarContentColor: string): void {
    this.mainWindow?.setWindowSystemBarProperties({
      statusBarColor, statusBarContentColor, navigationBarColor, navigationBarContentColor
    }).catch((error: Error) => console.error('System bars:', error.message));
  }

  private apply(): void {
    this.setCustomStatusBar('#00000000', this.contentColor, '#00000000', this.contentColor);
  }
}
