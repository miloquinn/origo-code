/**
 * 元代码 用户协议页面
 * 首次启动时显示，同意后不再显示
 */
import { NativePage, nativeTitleTopInset, nativeBottomInset } from '../components/NativePage';
import { NativeFullViewport } from '../services/NativeUIService';
import { Theme, ThemeService } from '../services/ThemeService';
import { router } from '@kit.ArkUI';
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import {
  OFFICIAL_SITE_URL,
  PRIVACY_POLICY_URL,
  USER_TERMS_URL,
  SUPPORT_EMAIL,
  openExternalUrl
} from '../common/AppLinks';

@Entry
@Component
struct Agreement {
  @State isAgreed: boolean = false;
  @State isLoading: boolean = true;
  @State currentTheme: Theme = ThemeService.getInstance().getCurrentTheme();
  @StorageProp('topRectHeight') topRectHeight: number = 0;
  @StorageProp('bottomRectHeight') bottomRectHeight: number = 0;

  private context: common.UIAbilityContext | null = null;
  private dataPreferences: preferences.Preferences | null = null;
  private scroller: Scroller = new Scroller();
  private removeThemeListener?: () => void;

  async aboutToAppear() {
    this.removeThemeListener?.();
    this.removeThemeListener = ThemeService.getInstance().onThemeChange((theme: Theme) => {
      this.currentTheme = theme;
    });
    this.context = this.getUIContext().getHostContext() as common.UIAbilityContext;

    try {
      // 获取首选项存储
      this.dataPreferences = await preferences.getPreferences(this.context, 'user_settings');
      // 检查是否已同意协议
      const agreed = await this.dataPreferences.get('agreement_accepted', false);

      if (agreed) {
        // 已同意，直接跳转到首页
        router.pushUrl({ url: 'pages/Index' }, router.RouterMode.Single);
        return;
      }
    } catch (err) {
      console.error('读取首选项失败:', JSON.stringify(err));
    }

    this.isLoading = false;
  }

  aboutToDisappear() {
    this.removeThemeListener?.();
    this.removeThemeListener = undefined;
  }

  private async acceptAgreement() {
    try {
      if (this.dataPreferences) {
        await this.dataPreferences.put('agreement_accepted', true);
        await this.dataPreferences.flush();
      }
      // 跳转到首页（使用pushUrl触发转场动画）
      router.pushUrl({ url: 'pages/Index' }, router.RouterMode.Single);
    } catch (err) {
      console.error('保存首选项失败:', JSON.stringify(err));
    }
  }

  build() {
    Stack() {
      NativePage({
        title: '用户协议与隐私政策',
        showBack: false,
        theme: this.currentTheme,
        scrollControllers: () => [this.scroller],
        content: () => { this.agreementContent(); }
      })
    }.width('100%').height('100%')
  }

  @Builder
  agreementContent() {
    Column() {
      if (this.isLoading) {
        Column() {
          LoadingProgress().width(40).height(40)
        }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Center)
      } else {
        Scroll(this.scroller) {
          Column() {
            Text(this.getAgreementText()).fontSize(15).lineHeight(26)
              .fontColor(this.currentTheme.colors.text).width('100%')
          }
          .width('100%')
          .constraintSize({ maxWidth: 760 })
          .padding({
            left: 24,
            right: 24,
            top: 16 + nativeTitleTopInset(this.getUIContext(), this.topRectHeight),
            bottom: 24
          })
        }
        .width('100%')
        .layoutWeight(1)
        .align(Alignment.Top)
        .scrollBar(BarState.Auto)
        .edgeEffect(EdgeEffect.Spring)

        Divider().strokeWidth(0.5).color(this.currentTheme.colors.border)

        Column() {
          Column({ space: 12 }) {
            Row({ space: 16 }) {
              Text('查看完整用户协议')
                .fontSize(13)
                .fontColor(this.currentTheme.colors.primary)
                .onClick(() => {
                  void openExternalUrl(this.context, USER_TERMS_URL);
                })
              Text('·')
                .fontSize(13)
                .fontColor(this.currentTheme.colors.textSecondary)
              Text('查看完整隐私政策')
                .fontSize(13)
                .fontColor(this.currentTheme.colors.primary)
                .onClick(() => {
                  void openExternalUrl(this.context, PRIVACY_POLICY_URL);
                })
            }.width('100%')

            Row({ space: 12 }) {
              Checkbox().select(this.isAgreed)
                .selectedColor(this.currentTheme.colors.primary)
                .onChange((value: boolean) => { this.isAgreed = value; })
              Text('我已阅读并同意以上协议').fontSize(14)
                .fontColor(this.currentTheme.colors.text).layoutWeight(1)
                .onClick(() => { this.isAgreed = !this.isAgreed; })
            }.width('100%').alignItems(VerticalAlign.Center)
            Button('同意并继续').width('100%').height(48).enabled(this.isAgreed)
              .backgroundColor(this.currentTheme.colors.primary).fontColor('#FFFFFF')
              .onClick(() => this.acceptAgreement())
            Text('不同意并退出')
              .width('100%')
              .height(36)
              .textAlign(TextAlign.Center)
              .fontSize(14)
              .fontColor(this.currentTheme.colors.textSecondary)
              .onClick(() => { void this.context?.terminateSelf(); })
          }
          .width('100%')
          .constraintSize({ maxWidth: 760 })
          .padding({
            left: 24,
            right: 24,
            top: 12,
            bottom: 16 + nativeBottomInset(this.getUIContext(), this.bottomRectHeight)
          })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
        .backgroundColor(this.currentTheme.colors.background)
      }
    }
    .width('100%')
    .attributeModifier(new NativeFullViewport())
    .backgroundColor(this.currentTheme.colors.background)
  }

  private getAgreementText(): string {
    return `元代码 用户协议与隐私政策

更新日期：2026年12月15日

欢迎使用元代码！在使用本应用之前，请您仔细阅读以下条款。

一、服务说明

元代码是一款运行在 HarmonyOS 系统上的代码编辑器应用，为用户提供代码编写、文件管理、预览与运行等功能。

二、用户权利与义务

1. 您有权免费使用本应用的功能。
2. 您应当合法使用本应用，不得利用本应用从事任何违法活动。
3. 您对使用本应用编写与运行的内容负全部责任。

三、隐私与数据处理

1. 本应用无需注册账号，在设备本地保存编辑偏好、最近文件记录和运行历史。
2. 编辑内容与文件在本地处理；JavaScript、TypeScript、Python、Lua 与 SQL 使用安装包内置的运行环境在设备本地执行，无需联网。
3. 本应用不提供远程代码执行，不会将代码、标准输入或命令行参数上传至第三方运行服务。
4. 代码运行环境中的文件仅在本次运行期间保留，不会直接读写您的工作区；如需保存编辑内容，请使用应用的保存功能。
5. 您可以从在线插件市场下载插件，也可以从本地安装第三方插件，安装前会展示其声明的能力。在线市场仅从 GitHub / jsDelivr 获取公开的插件目录与插件包，不会上传您的代码、草稿或设备标识。获准读取或修改文档的插件可以处理当前文档；修改须通过宿主的文档版本校验。插件只能访问自身包内资源，插件接口当前不提供联网、系统文件或工作区目录访问接口。
6. 插件生成的编译产物保存在应用内部，导出由您选择系统文件位置。插件包和发布者名称由作者提供，请自行确认来源；包内哈希用于完整性检查，不代表发布者认证。
7. 打开、导入与导出文件通过系统文件选择器获取您所选文件的访问权限；应用内文件用于保存您创建的代码。

四、免责声明

1. 本应用按"现状"提供，不提供任何明示或暗示的保证。
2. 对于因使用本应用而导致的任何直接或间接损失，开发者不承担责任。
3. 本应用可能会不定期更新，届时可能会修改部分功能。

五、知识产权

1. 本应用的所有权利归开发者所有。
2. 您使用本应用编写的代码归您所有。

六、协议修改

开发者保留随时修改本协议的权利。修改后的协议将在应用内公布，继续使用本应用即表示您接受修改后的协议。

七、联系方式

如有任何问题或建议，欢迎通过应用内反馈功能联系我们，或发送邮件至 ${SUPPORT_EMAIL}。
官方网站：${OFFICIAL_SITE_URL}
隐私政策：${PRIVACY_POLICY_URL}
用户协议：${USER_TERMS_URL}

感谢您选择元代码！`;
  }
}
