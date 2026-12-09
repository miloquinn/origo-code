import { router } from '@kit.ArkUI';
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { NativePage, nativeTitleTopInset, nativeBottomInset } from '../components/NativePage';
import { NativeFullViewport } from '../services/NativeUIService';

@Entry
@Component
struct Index {
  @State starting: boolean = false;
  @StorageProp('topRectHeight') topRectHeight: number = 0;
  @StorageProp('bottomRectHeight') bottomRectHeight: number = 0;

  private async startEditing(): Promise<void> {
    if (this.starting) { return; }
    this.starting = true;
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const store = await preferences.getPreferences(context, 'user_settings');
      await store.put('welcome_shown', true);
      await store.flush();
      await router.replaceUrl({ url: 'pages/CodeEditor' });
    } finally {
      this.starting = false;
    }
  }

  @Builder
  welcomeContent() {
    Column({ space: 24 }) {
      Blank()
      Image($r('app.media.app_logo')).width(88).height(88).borderRadius(22)
      Column({ space: 8 }) {
        Text('元代码').fontSize(36).fontWeight(FontWeight.Bold)
          .fontColor($r('sys.color.ohos_id_color_text_primary'))
        Text('从一行代码开始').fontSize(18).fontColor($r('sys.color.ohos_id_color_text_secondary'))
      }
      Column({ space: 16 }) {
        this.feature('编写', '原生编辑、实时高亮与多文件标签')
        this.feature('管理', '打开工作区，随时查找和保存文件')
        this.feature('运行', '配置输入与参数，在控制台查看结果')
      }.width('100%').constraintSize({ maxWidth: 440 }).padding(20).borderRadius(20)
        .backgroundColor($r('sys.color.ohos_id_color_background'))
      Blank()
      Button(this.starting ? '正在打开…' : '开始编写').height(48).width('100%')
        .constraintSize({ maxWidth: 440 }).enabled(!this.starting).onClick(() => this.startEditing())
      Text('origo-code · 鸿蒙原生开源代码编辑器').fontSize(12).fontColor($r('sys.color.ohos_id_color_text_secondary'))
    }.width('100%').attributeModifier(new NativeFullViewport()).padding({
      left: 24,
      right: 24,
      top: 16 + nativeTitleTopInset(this.getUIContext(), this.topRectHeight),
      bottom: 24 + nativeBottomInset(this.getUIContext(), this.bottomRectHeight)
    })
      .backgroundColor($r('sys.color.ohos_id_color_background'))
  }

  @Builder
  feature(title: string, description: string) {
    Row({ space: 16 }) {
      Text(title).fontSize(15).fontWeight(FontWeight.Medium).width(40)
        .fontColor($r('sys.color.ohos_id_color_emphasize'))
      Text(description).fontSize(14).layoutWeight(1)
        .fontColor($r('sys.color.ohos_id_color_text_secondary'))
    }.width('100%')
  }

  build() {
    Stack() {
      NativePage({ title: '欢迎', showBack: false, content: () => { this.welcomeContent(); } })
    }.width('100%').height('100%')
  }
}
