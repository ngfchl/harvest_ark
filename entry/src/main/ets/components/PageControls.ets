import { SafeArea } from '../common/SafeArea';
import { AppTheme } from '../common/AppTheme';

@Component
export struct PageBar {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  @Prop title: string = '';
  @Prop actionLabel: string = '';
  @Prop busy: boolean = false;
  @Prop statusCount: string = '';
  @Prop statusLabel: string = '';
  @Prop secondaryActionLabel: string = '';
  @Prop compactActions: boolean = false;
  secondaryAction: () => void = () => {};
  action: () => void = () => {};

  build() {
    Row({ space: 6 }) {
      Button('‹').type(ButtonType.Circle).height(44).width(44).fontSize(28)
        .fontColor(AppTheme.currentTextPrimary).backgroundColor(Color.Transparent)
        .accessibilityText('返回').onClick(() => this.getUIContext().getRouter().back())

        Text(this.title).fontSize(20).fontWeight(FontWeight.Bold).fontColor(AppTheme.currentTextPrimary)
        .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      if (this.statusCount || this.statusLabel) {
        Column({ space: 2 }) {
          Text(this.statusCount).fontSize(12).fontColor(AppTheme.currentTextPrimary).maxLines(1)
          Text(this.statusLabel).fontSize(12).fontColor(AppTheme.currentTextMuted).maxLines(1)
        }.alignItems(HorizontalAlign.End)
      }
      if (this.secondaryActionLabel) {
        Button(this.secondaryActionLabel, { type: ButtonType.Normal })
          .fontSize(this.compactActions ? 12 : 13).height(this.compactActions ? 30 : 40).width('auto')
          .padding({ left: 10, right: 10 }).constraintSize({ minWidth: 44 })
          .fontColor(AppTheme.currentAccent).backgroundColor(AppTheme.accentLight)
          .responseRegion(AppTheme.touchRegion(this.compactActions ? 30 : 40)).onClick(this.secondaryAction)
          .borderRadius(AppTheme.radiusButton)
      }
      if (this.busy) {
        LoadingProgress().width(24).height(24).margin({ right: 12 })
      } else if (this.actionLabel) {
        if (this.compactActions) {
          Button(this.actionLabel, { type: ButtonType.Normal })
            .fontSize(12).height(30).width('auto').constraintSize({ minWidth: 44 })
            .padding({ left: 10, right: 10 })
            .fontColor(AppTheme.currentAccent).backgroundColor(AppTheme.accentLight)
            .responseRegion(AppTheme.touchRegion(30)).onClick(this.action)
            .borderRadius(AppTheme.radiusButton)
        } else {
          Button(this.actionLabel).fontSize(14).height(40).width('auto').fontColor(AppTheme.currentAccent)
            .backgroundColor(AppTheme.accentLight).responseRegion(AppTheme.touchRegion(40)).onClick(this.action)
            .type(ButtonType.Normal)
            .borderRadius(AppTheme.radiusButton)
        }
      }
    }.width('100%').padding({ top: SafeArea.topPadding, bottom: 8, left: 6, right: 16 })
  }
}

@Component
export struct TabStrip {
  @Prop labels: string[] = [];
  @Prop active: number = 0;
  select: (index: number) => void = () => {};

  build() {
    Scroll() {
      Row({ space: 8 }) {
        ForEach(this.labels, (label: string, index: number) => {
          Button(label).height(40).fontSize(14).width('auto').padding({ left: 16, right: 16 })
            .fontWeight(this.active === index ? FontWeight.Bold : FontWeight.Normal)
            .fontColor(this.active === index ? AppTheme.onAccent : AppTheme.currentTextSecondary)
            .backgroundColor(this.active === index ? AppTheme.currentAccent : AppTheme.currentSurface)
            .responseRegion(AppTheme.touchRegion(40))
            .onClick(() => this.select(index))
            .type(ButtonType.Normal)
            .borderRadius(AppTheme.radiusButton)
        }, (label: string) => label)
      }.padding({ left: 16, right: 16 })
    }.width('100%').scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).align(Alignment.Start)
    .margin({ bottom: 10 })
  }
}

@Component
export struct ActionLink {
  @Prop label: string = '';
  @Prop danger: boolean = false;
  @Prop selected: boolean = false;
  @Prop inline: boolean = false;
  @Prop compact: boolean = false;
  @Prop grow: boolean = false;
  @Prop disabled: boolean = false;
  action: () => void = () => {};

  build() {
    Button(this.label)
      .height(this.compact ? 28 : 36)
      .responseRegion(AppTheme.touchRegion(this.compact ? 28 : 36))
      .fontSize(this.compact ? 11 : 13)
      .width(this.inline ? 'auto' : '100%')
      .padding(this.compact ? { left: 8, right: 8 } : { left: 12, right: 12 })
      .fontColor(this.danger ? AppTheme.danger : (this.selected ? AppTheme.onAccent : AppTheme.currentAccent))
      .backgroundColor(this.danger ? AppTheme.dangerLight : (this.selected ? AppTheme.currentAccent : AppTheme.accentLight))
      .enabled(!this.disabled)
      .opacity(this.disabled ? 0.45 : 1)
      .onClick(this.action)
      .type(ButtonType.Normal)
      .borderRadius(AppTheme.radiusButton)
  }
}


@Component
export struct MoreIconButton {
  @Prop label: string = '更多操作';
  @Prop buttonSize: number = 44;
  @Prop buttonBackground: ResourceColor = Color.Transparent;
  @Prop buttonForeground: ResourceColor = AppTheme.textSecondary;
  action: () => void = () => {};

  @Builder
  private dot() {
    Column()
      .width(3.5)
      .height(3.5)
      .borderRadius(2)
      .backgroundColor(this.buttonForeground)
  }

  build() {
    Button({ type: ButtonType.Normal }) {
      Column({ space: 2.5 }) {
        this.dot()
        this.dot()
        this.dot()
      }
      .width(16)
      .height(16)
      .justifyContent(FlexAlign.Center)
    }
    .width(this.buttonSize)
    .height(this.buttonSize)
    .padding(0)
    .backgroundColor(this.buttonBackground)
    .responseRegion(AppTheme.touchRegion(this.buttonSize, this.buttonSize))
    .accessibilityText(this.label)
    .onClick(this.action)
    .borderRadius(AppTheme.radiusButton)
  }
}

@Component
export struct RetryPanel {
  @Prop message: string = '';
  retry: () => void = () => {};

  build() {
    Column({ space: 16 }) {
      Text(this.message).fontSize(14).fontColor(AppTheme.currentTextSecondary).textAlign(TextAlign.Center)
      Button('重新加载').width('100%').backgroundColor(AppTheme.currentAccent).onClick(this.retry)
        .type(ButtonType.Normal)
        .borderRadius(AppTheme.radiusButton)
    }.width('100%').padding(32)
  }
}

export async function confirmAction(context: UIContext, title: string, message: string,
  destructive: boolean = false): Promise<boolean> {
  try {
    const result = await context.getPromptAction().showDialog({
      title: title, message: message, buttons: [
        { text: '取消', color: AppTheme.currentTextMuted },
        { text: '确定', color: destructive ? AppTheme.danger : AppTheme.currentAccent }
      ]
    });
    return result.index === 1;
  } catch {
    return false;
  }
}
