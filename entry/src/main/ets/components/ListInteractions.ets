import { AppTheme } from '../common/AppTheme';

@Component
export struct ListRefresh {
  @BuilderParam content: () => void;
  refresh: () => Promise<void> = async () => {};
  @State private running: boolean = false;

  private async run(): Promise<void> {
    if (this.running) return;
    this.running = true;
    try {
      await this.refresh();
    } finally {
      this.running = false;
    }
  }

  build() {
    Refresh({ refreshing: $$this.running }) {
      this.content()
    }
    .onRefreshing(() => this.run())
    .layoutWeight(1)
    .width('100%')
  }
}

@Builder
export function ListSwipeAction(label: string, danger: boolean, disabled: boolean, action: () => void) {
  Column() {
    Button(label, { type: ButtonType.Normal })
      .width(68)
      .height(40)
      .fontSize(12)
      .fontColor(danger ? AppTheme.onAccent : AppTheme.currentAccent)
      .backgroundColor(danger ? AppTheme.danger : AppTheme.accentLight)
      .enabled(!disabled)
      .opacity(disabled ? 0.45 : 1)
      .borderRadius(AppTheme.radiusButton)
      .responseRegion(AppTheme.touchRegion(40))
      .onClick(action)
  }
  .width(76)
  .height('100%')
  .justifyContent(FlexAlign.Center)
}

export function performSwipeAction(scroller: ListScroller, action: () => void): void {
  try {
    scroller.closeAllSwipeActions();
  } catch {
    // 列表尚未绑定或已收起时，仍执行目标操作。
  }
  action();
}
