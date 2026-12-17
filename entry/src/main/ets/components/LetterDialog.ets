/**
 * 致用户的一封信弹窗
 */
import { curves } from '@kit.ArkUI';
import { Theme, ThemeService } from '../services/ThemeService';
import { isLightTheme } from './NativeUIPrimitives';

@CustomDialog
export struct LetterDialog {
  controller: CustomDialogController;
  @Prop theme: Theme = ThemeService.getInstance().getCurrentTheme();
  @Prop bgColor: ResourceColor = '#1E1E1E';
  @Prop textColor: ResourceColor = '#FFFFFF';
  @Prop accentColor: ResourceColor = '#0A59F7';
  onConfirm?: () => void;

  @State private isVisible: boolean = false;
  private springCurve: ICurve = curves.springMotion(0.6, 0.8);

  private isLight(): boolean {
    return isLightTheme(this.theme);
  }

  private letterTextColor(): ResourceColor {
    return this.isLight() ? '#2F2623' : this.textColor;
  }

  private letterDividerColor(): ResourceColor {
    return this.isLight() ? 'rgba(47, 38, 35, 0.14)' : this.theme.colors.border;
  }

  private letterBorderColor(): ResourceColor {
    return this.isLight() ? 'rgba(47, 38, 35, 0.08)' : this.theme.colors.border;
  }

  aboutToAppear() {
    this.getUIContext().animateTo({
      duration: 350,
      curve: this.springCurve
    }, () => {
      this.isVisible = true;
    });
  }

  build() {
    Column({ space: 12 }) {
      Text('致用户的一封信')
        .fontSize(20)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.letterTextColor())
        .width('100%')
        .textAlign(TextAlign.Center)

      Divider()
        .strokeWidth(0.5)
        .color(this.letterDividerColor())

      Scroll() {
        Column({ space: 10 }) {
          Text('亲爱的用户：')
            .fontSize(16)
            .fontColor(this.letterTextColor())
            .fontFamily('STKaiti, KaiTi, FangSong, serif')

          Text([
            '    您好，非常感谢您的下载。',
            '    我是一名大学学生，这是我的第一个鸿蒙应用。',
            '    高中时期，听闻 Mate60 系列发布的我沸腾不已，自那时，我便觉得，鸿蒙是新的起点，是新的天地，这与我常用名“元”有着近似的意思。',
            '    我很看好鸿蒙的未来，鸿蒙的微内核在我看来，更是面向未来的神来之笔，因此，我很早便有了成为一名鸿蒙开发者的想法，但受制于环境与资源，我迟迟无法实现。',
            '    如今，我的第一款 APP 已经送到了您手上。我会持续不断地学习、更新，这款 APP 也会不断壮大，并且会永久免费。',
            '    如今，这个 APP 已在 GitHub 开源，欢迎更多社区开发者一起交流与共同维护。',
            '    如果您看好这个 APP，或觉得对你有所帮助，请您点赞支持！谢谢您！'
          ].join('\n'))
            .fontSize(15)
            .fontColor(this.letterTextColor())
            .lineHeight(24)
            .fontFamily('STKaiti, KaiTi, FangSong, serif')

          Row() {
            Column() {
              Text('小元 Niki')
                .fontSize(15)
                .fontColor(this.letterTextColor())
                .fontFamily('STKaiti, KaiTi, FangSong, serif')
              Text('敬上')
                .fontSize(13)
                .fontColor(this.letterTextColor())
                .opacity(0.8)
            }
          }
          .width('100%')
          .justifyContent(FlexAlign.End)
          .margin({ top: 6 })
        }
        .alignItems(HorizontalAlign.Start)
        .opacity(this.isVisible ? 1 : 0)
        .animation({
          duration: 450,
          curve: Curve.EaseInOut
        })
      }
      .width('100%')
      .constraintSize({ maxHeight: 320 })
      .flexShrink(1)
      .scrollBar(BarState.Auto)

      Button('我知道了')
        .width('100%')
        .height(42)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .backgroundColor(this.accentColor)
        .fontColor(Color.White)
        .borderRadius(12)
        .onClick(() => {
          if (this.onConfirm) {
            this.onConfirm();
          }
          this.controller.close();
        })
    }
    .width('88%')
    .constraintSize({ maxWidth: 368, maxHeight: '78%' })
    .padding(20)
    .backgroundColor(this.isLight() ? '#F6F0E7' : this.bgColor)
    .linearGradient(this.isLight() ? {
      angle: 135,
      colors: [
        ['#F8F2EA', 0.0],
        ['#F1E6D6', 0.55],
        ['#FBF6EE', 1.0]
      ]
    } : {
      angle: 135,
      colors: [
        [this.theme.colors.surface, 0.0],
        [this.theme.colors.background, 1.0]
      ]
    })
    .borderRadius(18)
    .border({ width: 0.5, color: this.letterBorderColor() })
    .shadow({
      radius: 18,
      color: 'rgba(0, 0, 0, 0.24)',
      offsetX: 0,
      offsetY: 6
    })
    .scale({ x: this.isVisible ? 1 : 0.92, y: this.isVisible ? 1 : 0.92 })
    .opacity(this.isVisible ? 1 : 0)
    .animation({
      duration: 350,
      curve: this.springCurve
    })
  }
}
