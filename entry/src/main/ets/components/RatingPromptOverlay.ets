import { common } from '@kit.AbilityKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { curves } from '@kit.ArkUI';
import { SUPPORT_EMAIL } from '../common/AppLinks';
import { Theme, ThemeService, withAlpha } from '../services/ThemeService';
import { neutralPillBackground } from './NativeUIPrimitives';
import {
  RatingPromptManager,
  RATING_PROMPT_COPY_INDEX_KEY
} from '../services/RatingPromptManager';

const STAR_VALUES: number[] = [1, 2, 3, 4, 5];

@Component
export struct RatingPromptOverlay {
  @Prop theme: Theme = ThemeService.getInstance().getCurrentTheme();
  @StorageProp(RATING_PROMPT_COPY_INDEX_KEY) copyIndex: number = 0;
  @State cardScale: number = 0.92;
  @State cardOpacity: number = 0;
  @State selectedStars: number = 5;
  @State litCount: number = 0;
  @State starScales: number[] = [0.7, 0.7, 0.7, 0.7, 0.7];

  private starTimers: number[] = [];

  aboutToAppear(): void {
    try {
      this.getUIContext().animateTo({
        curve: curves.springMotion(0.34, 0.82)
      }, () => {
        this.cardScale = 1;
        this.cardOpacity = 1;
      });
    } catch (_) {
      this.cardScale = 1;
      this.cardOpacity = 1;
    }
    this.playEntranceStars();
  }

  aboutToDisappear(): void {
    for (let i = 0; i < this.starTimers.length; i++) {
      clearTimeout(this.starTimers[i]);
    }
    this.starTimers = [];
  }

  private playEntranceStars(): void {
    for (let i = 0; i < STAR_VALUES.length; i++) {
      const idx = i;
      const timerId = setTimeout(() => {
        this.litCount = Math.max(this.litCount, idx + 1);
        this.bounceStar(idx);
      }, 90 + idx * 60);
      this.starTimers.push(timerId);
    }
  }

  private bounceStar(index: number): void {
    const next = [...this.starScales];
    next[index] = 1.2;
    this.starScales = next;
    try {
      this.getUIContext().animateTo({
        curve: curves.springMotion(0.28, 0.65)
      }, () => {
        const settled = [...this.starScales];
        settled[index] = 1;
        this.starScales = settled;
      });
    } catch (_) {
      const settled = [...this.starScales];
      settled[index] = 1;
      this.starScales = settled;
    }
  }

  private pickStar(value: number): void {
    this.selectedStars = value;
    this.litCount = value;
    for (let i = 0; i < value; i++) {
      this.bounceStar(i);
    }
  }

  private isHighRating(): boolean {
    return this.selectedStars >= 4;
  }

  private headerTitle(): string {
    if (this.selectedStars === 5) {
      return '求求啦，给个好评吧';
    }
    if (this.selectedStars === 4) {
      return '谢谢认可，求个好评支持';
    }
    return '抱歉没能让你满意';
  }

  private headerSubtitle(): string {
    if (this.isHighRating()) {
      return '点亮小星星鼓励开源作者';
    }
    return '告诉我哪里不顺手，我尽快改好';
  }

  private bodyCopy(): string {
    if (!this.isHighRating()) {
      return `我是独立开发的大学生，「元代码」永久免费开源。欢迎复制邮箱 ${SUPPORT_EMAIL} 反馈任何问题，我会认真改进！`;
    }
    if (this.copyIndex === 0) {
      return '我是一个大学生，开发「元代码」付出了很多精力。APP 永久免费、开源无广告，你的好评就是我坚持的动力。';
    }
    return 'APP 永久免费开源，没有广告也没有套路。我是独立开发的大学生，你的好评就是我坚持的动力。';
  }

  private copyFeedbackEmail(): void {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, SUPPORT_EMAIL);
      void pasteboard.getSystemPasteboard().setData(data);
      this.getUIContext().getPromptAction().showToast({ message: `已复制开发者邮箱 ${SUPPORT_EMAIL}，欢迎随时反馈`, duration: 2400 });
    } catch (_) {
      try {
        this.getUIContext().getPromptAction().showToast({ message: `反馈邮箱：${SUPPORT_EMAIL}`, duration: 2400 });
      } catch (_e) {
      }
    }
    RatingPromptManager.shared.silencePermanently();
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
          .height(132)
          .linearGradient({
            direction: GradientDirection.Bottom,
            colors: [
              ['#24F5A623', 0.0],
              ['#00F5A623', 1.0]
            ]
          })
          .hitTestBehavior(HitTestMode.None)

        Scroll() {
          Column({ space: 16 }) {
            Row({ space: 14 }) {
              Image($r('app.media.startIcon'))
                .width(54)
                .height(54)
                .borderRadius(14)
                .objectFit(ImageFit.Cover)
                .shadow({
                  radius: 14,
                  color: '#22000000',
                  offsetX: 0,
                  offsetY: 4
                })

              Column({ space: 4 }) {
                Text(this.headerTitle())
                  .fontSize(18)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.theme.colors.text)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })

                Text(this.headerSubtitle())
                  .fontSize(12.5)
                  .fontColor(this.theme.colors.textSecondary)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
            }
            .width('100%')
            .alignItems(VerticalAlign.Center)

            Row({ space: 10 }) {
              ForEach(STAR_VALUES, (val: number, idx: number) => {
                Stack({ alignContent: Alignment.Center }) {
                  SymbolGlyph($r('sys.symbol.star_fill'))
                    .fontSize(30)
                    .fontColor([val <= this.selectedStars && val <= this.litCount ? '#F5A623' : withAlpha(this.theme.colors.textSecondary, '4D')])
                    .scale({ x: this.starScales[idx], y: this.starScales[idx] })
                }
                .width(40)
                .height(40)
                .onClick(() => this.pickStar(val))
              }, (val: number) => `star_${val}`)
            }
            .width('100%')
            .padding({ top: 10, bottom: 10 })
            .borderRadius(16)
            .backgroundColor(this.theme.colors.background)
            .justifyContent(FlexAlign.Center)

            Text(this.bodyCopy())
              .fontSize(13.5)
              .lineHeight(22)
              .fontColor(this.theme.colors.textSecondary)
              .width('100%')

            Column({ space: 12 }) {
              if (this.isHighRating()) {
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
                    color: withAlpha(this.theme.colors.primary, '33'),
                    offsetX: 0,
                    offsetY: 6
                  })
                  .onClick(() => {
                    const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
                    void RatingPromptManager.shared.openStoreReview(ctx, this.getUIContext());
                  })
              } else {
                Button('复制开发者邮箱反馈建议')
                  .width('100%')
                  .height(46)
                  .borderRadius(23)
                  .backgroundColor(neutralPillBackground(this.theme))
                  .fontColor(this.theme.colors.text)
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .onClick(() => this.copyFeedbackEmail())
              }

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
          .padding({ left: 22, right: 22, top: 22, bottom: 18 })
        }
        .width('100%')
        .scrollBar(BarState.Off)
      }
      .width('86%')
      .constraintSize({ maxWidth: 368, maxHeight: '86%' })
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
