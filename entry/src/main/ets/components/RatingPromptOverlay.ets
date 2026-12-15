import { common } from '@kit.AbilityKit';
import { curves } from '@kit.ArkUI';
import { Theme, ThemeService } from '../services/ThemeService';
import {
  RatingPromptManager,
  RATING_PROMPT_COPY_INDEX_KEY
} from '../services/RatingPromptManager';

const STAR_INDICES: number[] = [0, 1, 2, 3, 4];

@Component
export struct RatingPromptOverlay {
  @Prop theme: Theme = ThemeService.getInstance().getCurrentTheme();
  @StorageProp(RATING_PROMPT_COPY_INDEX_KEY) copyIndex: number = 0;
  @State cardScale: number = 0.92;
  @State cardOpacity: number = 0;

  aboutToAppear(): void {
    try {
      this.getUIContext().animateTo({
        curve: curves.springMotion(0.36, 0.86)
      }, () => {
        this.cardScale = 1;
        this.cardOpacity = 1;
      });
    } catch (_) {
      this.cardScale = 1;
      this.cardOpacity = 1;
    }
  }

  private bodyCopy(): string {
    if (this.copyIndex === 0) {
      return '我是一个大学生，开发「元代码」付出了很多精力。APP 永久免费、开源无广告，你的好评就是我坚持的动力。';
    }
    return 'APP 永久免费开源，没有广告也没有套路。我是独立开发的大学生，你的好评就是我坚持的动力。';
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .opacity(this.cardOpacity)
        .onClick(() => {
          RatingPromptManager.shared.dismissForLater();
        })

      Stack({ alignContent: Alignment.Top }) {
        Column()
          .width('100%')
          .height(128)
          .linearGradient({
            direction: GradientDirection.Bottom,
            colors: [
              ['#24F5A623', 0.0],
              ['#00F5A623', 1.0]
            ]
          })
          .hitTestBehavior(HitTestMode.None)

        Column({ space: 18 }) {
          Row({ space: 14 }) {
            Image($r('app.media.startIcon'))
              .width(56)
              .height(56)
              .borderRadius(15)
              .objectFit(ImageFit.Cover)
              .shadow({
                radius: 14,
                color: '#22000000',
                offsetX: 0,
                offsetY: 4
              })

            Column({ space: 6 }) {
              Text('求求啦，给个好评吧')
                .fontSize(19)
                .fontWeight(FontWeight.Bold)
                .fontColor(this.theme.colors.text)
                .maxLines(1)

              Row({ space: 5 }) {
                ForEach(STAR_INDICES, (_idx: number) => {
                  SymbolGlyph($r('sys.symbol.star_fill'))
                    .fontSize(16)
                    .fontColor(['#F5A623'])
                }, (idx: number) => `star_${idx}`)
              }
              .alignItems(VerticalAlign.Center)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)

          Text(this.bodyCopy())
            .fontSize(14)
            .lineHeight(23)
            .fontColor(this.theme.colors.textSecondary)
            .width('100%')
            .padding({ left: 15, right: 15, top: 14, bottom: 14 })
            .borderRadius(16)
            .backgroundColor(this.theme.colors.background)

          Column({ space: 12 }) {
            Button('去应用市场好评')
              .width('100%')
              .height(46)
              .borderRadius(23)
              .backgroundColor(this.theme.colors.primary)
              .fontColor('#FFFFFF')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .shadow({
                radius: 16,
                color: '#330A59F7',
                offsetX: 0,
                offsetY: 6
              })
              .onClick(() => {
                const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
                void RatingPromptManager.shared.openStoreReview(ctx, this.getUIContext());
              })

            Row({ space: 20 }) {
              Text('下次再说')
                .fontSize(13)
                .fontColor(this.theme.colors.textSecondary)
                .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                .onClick(() => {
                  RatingPromptManager.shared.dismissForLater();
                })

              Divider()
                .vertical(true)
                .height(11)
                .color(this.theme.colors.border)

              Text('不再提示')
                .fontSize(13)
                .fontColor(this.theme.colors.textSecondary)
                .opacity(0.68)
                .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                .onClick(() => {
                  RatingPromptManager.shared.silencePermanently();
                })
            }
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
          }
          .width('100%')
        }
        .width('100%')
        .padding({ left: 22, right: 22, top: 24, bottom: 18 })
      }
      .width('86%')
      .constraintSize({ maxWidth: 360 })
      .borderRadius(26)
      .clip(true)
      .backgroundColor(this.theme.colors.surface)
      .border({ width: 0.5, color: this.theme.colors.border })
      .shadow({
        radius: 36,
        color: '#30000000',
        offsetX: 0,
        offsetY: 14
      })
      .scale({ x: this.cardScale, y: this.cardScale })
      .opacity(this.cardOpacity)
    }
    .width('100%')
    .height('100%')
    .zIndex(999)
  }
}
