import { curves } from '@kit.ArkUI';
import { Theme } from '../services/ThemeService';

export type NativeButtonRole = 'primary' | 'secondary' | 'destructive';

export function nativeSpringCurve(): curves.ICurve {
  return curves.responsiveSpringMotion(0.32, 0.90);
}

export function isLightTheme(theme: Theme): boolean {
  return theme.id === 'light' || theme.id === 'harmony-light';
}

export function neutralPillBackground(theme: Theme): string {
  return isLightTheme(theme) ? '#0F000000' : '#1FFFFFFF';
}

@Component
export struct NativeActionButton {
  @Prop label: string = '';
  @Prop role: NativeButtonRole = 'secondary';
  @Prop theme: Theme;
  @Prop buttonEnabled: boolean = true;
  @Prop fullWidth: boolean = false;
  @Prop controlHeight: number = 32;
  onTap: () => void = () => {};

  private buttonBg(): ResourceColor {
    if (this.role === 'primary') {
      return this.theme.colors.primary;
    }
    if (this.role === 'destructive') {
      return '#16E84026';
    }
    return neutralPillBackground(this.theme);
  }

  private buttonTextColor(): ResourceColor {
    if (this.role === 'primary') {
      return '#FFFFFF';
    }
    if (this.role === 'destructive') {
      return '#E84026';
    }
    return this.theme.colors.text;
  }

  build() {
    Button(this.label)
      .height(this.controlHeight)
      .width(this.fullWidth ? '100%' : undefined)
      .padding({ left: 14, right: 14 })
      .fontSize(13)
      .fontWeight(FontWeight.Medium)
      .borderRadius(this.controlHeight / 2)
      .fontColor(this.buttonTextColor())
      .backgroundColor(this.buttonBg())
      .enabled(this.buttonEnabled)
      .onClick(() => this.onTap())
  }
}

@Component
export struct NativeSegmentedControl {
  @Prop theme: Theme;
  @Prop labels: string[] = [];
  @Prop selectedIndex: number = 0;
  onSelect: (index: number) => void = () => {};

  private activeBackground(): ResourceColor {
    return isLightTheme(this.theme) ? '#FFFFFF' : this.theme.colors.surface;
  }

  build() {
    Row({ space: 4 }) {
      ForEach(this.labels, (label: string, index: number) => {
        Row() {
          Text(label)
            .fontSize(13)
            .fontWeight(this.selectedIndex === index ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.selectedIndex === index ? this.theme.colors.text : this.theme.colors.textSecondary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .id('segment-tab-' + index)
        .layoutWeight(1)
        .height(34)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .borderRadius(17)
        .backgroundColor(this.selectedIndex === index ? this.activeBackground() : Color.Transparent)
        .border(this.selectedIndex === index
          ? { width: 0.5, color: this.theme.colors.border }
          : { width: 0, color: Color.Transparent })
        .shadow(this.selectedIndex === index
          ? { radius: 6, color: isLightTheme(this.theme) ? '#14000000' : '#33000000', offsetY: 1 }
          : { radius: 0, color: Color.Transparent })
        .onClick(() => {
          if (this.selectedIndex !== index) {
            this.getUIContext().animateTo({ curve: nativeSpringCurve() }, () => {
              this.onSelect(index);
            });
          }
        })
      }, (label: string, index: number) => `${index}:${label}`)
    }
    .width('100%')
    .height(40)
    .padding(3)
    .borderRadius(20)
    .backgroundColor(neutralPillBackground(this.theme))
  }
}

@Component
export struct NativeSectionHeader {
  @Prop title: string = '';
  @Prop theme: Theme;
  @BuilderParam trailing: () => void = this.emptyTrailing;

  @Builder
  emptyTrailing() {}

  build() {
    Row({ space: 8 }) {
      Text(this.title)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.theme.colors.textSecondary)
      Blank()
      this.trailing()
    }
    .width('100%')
    .padding({ left: 4, right: 4 })
    .alignItems(VerticalAlign.Center)
  }
}

@Component
export struct NativeGroupedCard {
  @Prop theme: Theme;
  @BuilderParam content: () => void = this.emptyContent;

  @Builder
  emptyContent() {}

  build() {
    Column() {
      this.content()
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(this.theme.colors.surface)
    .borderRadius(16)
    .clip(true)
  }
}

@Component
export struct NativeListDivider {
  @Prop theme: Theme;

  build() {
    Divider()
      .strokeWidth(0.5)
      .color(this.theme.colors.border)
      .margin({ left: 16, right: 16 })
  }
}
