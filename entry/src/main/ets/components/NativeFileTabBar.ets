import { curves } from '@kit.ArkUI';
import { accessibility } from '@kit.AccessibilityKit';
import { deviceInfo } from '@kit.BasicServicesKit';
import { Theme } from '../services/ThemeService';
import { NativePanelMaterial } from '../services/NativeUIService';

// Keep document contents out of the UI props; headers need only these three fields.
export interface NativeFileTab {
  id: string;
  fileName: string;
  isModified: boolean;
}

class FileTabAccessibility implements AttributeModifier<ButtonAttribute> {
  private selected: boolean;
  constructor(selected: boolean) { this.selected = selected; }
  applyNormalAttribute(button: ButtonAttribute): void {
    if (deviceInfo.sdkApiVersion >= 13) { button.accessibilitySelected(this.selected); }
  }
}

@Component
export struct NativeFileTabBar {
  @Prop @Watch('onTabsChange') tabs: NativeFileTab[] = [];
  @Prop @Watch('onTabsChange') currentTabId: string = '';
  @Prop theme: Theme;
  @Prop immersive: boolean = false;
  onTabClick: (tabId: string) => void = () => {};
  onTabClose: (tabId: string) => void = () => {};
  onNewTab: () => void = () => {};

  @State private pressedId: string = '';
  @State private menuTabId: string = '';
  @State private reduceMotion: boolean = false;
  private scroller: Scroller = new Scroller();
  private spring: ICurve = curves.springMotion(0.32, 0.68);
  private revealTimer: number = -1;
  private listReady: boolean = false;
  private lastSelection: string = '';
  private lastTabLayout: string = '';
  private reduceMotionListener = (enabled: boolean): void => {
    this.reduceMotion = enabled;
    this.pressedId = '';
  };

  aboutToAppear(): void {
    if (deviceInfo.sdkApiVersion >= 23) {
      this.reduceMotion = accessibility.isAnimationReduceEnabledSync();
      accessibility.onAnimationReduceStateChange(this.reduceMotionListener);
    }
  }

  aboutToDisappear(): void {
    if (this.revealTimer !== -1) { clearTimeout(this.revealTimer); }
    if (deviceInfo.sdkApiVersion >= 23) {
      accessibility.offAnimationReduceStateChange(this.reduceMotionListener);
    }
  }

  onDidBuild(): void {
    this.revealSelection();
  }

  private onTabsChange(): void {
    this.revealSelection();
  }

  private revealSelection(force: boolean = false): void {
    const layout = this.tabs.map((tab: NativeFileTab) => `${tab.id}:${tab.fileName}`).join('|');
    // Editing a document must not pull the strip away from where the user scrolled.
    if (!this.listReady || (!force && this.lastSelection === this.currentTabId && this.lastTabLayout === layout)) {
      return;
    }
    this.lastSelection = this.currentTabId;
    this.lastTabLayout = layout;
    if (this.revealTimer !== -1) { clearTimeout(this.revealTimer); }
    // Wait for new/removed ListItems to be laid out before addressing their index.
    this.revealTimer = setTimeout((): void => {
      this.revealTimer = -1;
      const index = this.tabs.findIndex((tab: NativeFileTab) => tab.id === this.currentTabId);
      if (index >= 0) {
        this.scroller.scrollToIndex(index, !this.reduceMotion, ScrollAlign.AUTO);
      }
    }, 16);
  }

  private handleTouch(id: string, event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      this.pressedId = id;
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel || event.type === TouchType.Move) {
      // Let List handle swipes; a cancelled press must never leave a pill compressed.
      this.pressedId = '';
    }
  }

  @Builder
  private tabMenu() {
    Menu() {
      MenuItem({ content: '关闭标签' }).onClick(() => {
        const tabId = this.menuTabId;
        this.menuTabId = '';
        if (tabId) { this.onTabClose(tabId); }
      })
    }
  }

  @Builder
  private fileTab(tab: NativeFileTab) {
    Row() {
      Button({ type: ButtonType.Capsule }) {
        Row({ space: 6 }) {
          Text(tab.fileName)
            .fontSize(13)
            .fontWeight(tab.id === this.currentTabId ? FontWeight.Medium : FontWeight.Regular)
            .fontColor(tab.id === this.currentTabId ? this.theme.colors.primary : this.theme.colors.textSecondary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: 180 })
          if (tab.isModified) {
            Row().width(6).height(6).borderRadius(3).backgroundColor(this.theme.colors.primary)
              .accessibilityLevel('no')
          }
        }
      }
      .id(`file-tab-${tab.id}`)
      .height(44)
      .constraintSize({ minWidth: 72 })
      .padding({ left: 14, right: tab.id === this.currentTabId ? 2 : 14 })
      .backgroundColor(Color.Transparent)
      .stateEffect(true)
      .hoverEffect(HoverEffect.Auto)
      .onTouch((event: TouchEvent) => this.handleTouch(tab.id, event))
      .onClick(() => {
        if (tab.id !== this.currentTabId && this.menuTabId !== tab.id) { this.onTabClick(tab.id); }
      })
      .priorityGesture(LongPressGesture({ repeat: false, duration: 500 }).onAction(() => {
        this.pressedId = '';
        this.menuTabId = tab.id;
      }))
      .accessibilityText(`${tab.fileName}${tab.id === this.currentTabId ? '，已选中' : ''}${tab.isModified ? '，未保存' : ''}`)
      .accessibilityDescription('点击切换文件，长按关闭标签')
      .attributeModifier(new FileTabAccessibility(tab.id === this.currentTabId))

      if (tab.id === this.currentTabId) {
        Button({ type: ButtonType.Circle }) {
          SymbolGlyph($r('sys.symbol.xmark')).fontSize(16).fontColor([this.theme.colors.textSecondary])
        }
        .id(`close-file-tab-${tab.id}`)
        .width(44).height(44)
        .backgroundColor(Color.Transparent)
        .stateEffect(true)
        .hoverEffect(HoverEffect.Auto)
        .onTouch((event: TouchEvent) => this.handleTouch(tab.id, event))
        .onClick(() => this.onTabClose(tab.id))
        .accessibilityText(`关闭标签 ${tab.fileName}`)
        .accessibilityDescription(tab.isModified ? '有未保存的更改，关闭前会询问是否保存' : '关闭标签，保留已保存的文件')
      }
    }
    .height(44)
    .borderRadius(22)
    .backgroundColor(tab.id === this.currentTabId ? this.theme.colors.surface : Color.Transparent)
    .scale({
      x: !this.reduceMotion && this.pressedId === tab.id ? 0.94 : 1,
      y: !this.reduceMotion && this.pressedId === tab.id ? 0.9 : 1
    })
    .animation(this.reduceMotion ? { duration: 0 } : { curve: this.spring })
  }

  build() {
    Row({ space: 4 }) {
      List({ space: 4, scroller: this.scroller }) {
        // Refresh cached headers when their names or dirty markers change.
        ForEach(this.tabs, (tab: NativeFileTab) => {
          ListItem() { this.fileTab(tab) }.height(44)
        }, (tab: NativeFileTab) => `${tab.id}:${tab.fileName}:${tab.isModified}`)
      }
      .id('file-tab-strip')
      .listDirection(Axis.Horizontal)
      .scrollBar(BarState.Off)
      .edgeEffect(this.reduceMotion ? EdgeEffect.None : EdgeEffect.Spring, { alwaysEnabled: true })
      .chainAnimation(!this.reduceMotion)
      .contentStartOffset(12)
      .contentEndOffset(8)
      .layoutWeight(1)
      .height(52)
      .alignListItem(ListItemAlign.Center)
      .onAreaChange((oldArea: Area, newArea: Area) => {
        this.listReady = true;
        if (oldArea.width !== newArea.width) { this.revealSelection(true); }
      })
      .accessibilityDescription('打开的文件标签，可左右滑动')
      .bindContextMenu(this.menuTabId !== '', this.tabMenu, {
        placement: Placement.BottomLeft,
        onDisappear: () => { this.menuTabId = ''; }
      })

      Button({ type: ButtonType.Circle }) {
        SymbolGlyph($r('sys.symbol.plus')).fontSize(20).fontColor([this.theme.colors.primary])
      }
        .id('new-file-tab')
        .width(44).height(44)
        .backgroundColor(Color.Transparent)
        .margin({ right: 8 })
        .scale({
          x: !this.reduceMotion && this.pressedId === 'new' ? 0.94 : 1,
          y: !this.reduceMotion && this.pressedId === 'new' ? 0.9 : 1
        })
        .animation(this.reduceMotion ? { duration: 0 } : { curve: this.spring })
        .stateEffect(true)
        .hoverEffect(HoverEffect.Auto)
        .onTouch((event: TouchEvent) => this.handleTouch('new', event))
        .onClick(() => this.onNewTab())
        .accessibilityText('新建文件标签')
    }
    .width('100%').height(52)
    .border({ width: { bottom: 0.5 }, color: this.theme.colors.border })
    .attributeModifier(new NativePanelMaterial(this.theme.colors.background, this.immersive))
  }
}
