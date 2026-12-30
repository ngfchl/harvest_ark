import { AppTheme } from '../common/AppTheme';

@Component
export struct MenuToggle {
  @Prop open: boolean = false;
  action: () => void = () => {};
  @State pressed: boolean = false;

  private setPressed(value: boolean): void {
    animateTo({ duration: 120, curve: Curve.EaseOut }, () => this.pressed = value);
  }

  @Builder
  private line(offset: number, angle: number, visible: boolean) {
    Column()
      .width(20)
      .height(2)
      .borderRadius(1)
      .backgroundColor(AppTheme.currentTextPrimary)
      .translate({ y: offset })
      .rotate({ angle: angle })
      .opacity(visible ? 1 : 0)
  }

  build() {
    Button({ type: ButtonType.Normal }) {
      Stack({ alignContent: Alignment.Center }) {
        this.line(this.open ? 0 : -6, this.open ? 45 : 0, true)
        this.line(0, 0, !this.open)
        this.line(this.open ? 0 : 6, this.open ? -45 : 0, true)
      }
      .width(24)
      .height(24)
    }
    .width(40)
    .height(44)
    .padding(0)
    .backgroundColor(this.open ? AppTheme.accentLight : Color.Transparent)
    .scale({ x: this.pressed ? 0.94 : 1, y: this.pressed ? 0.94 : 1 })
    .animation({ duration: 180, curve: Curve.EaseOut })
    .accessibilityText(this.open ? '关闭导航菜单' : '打开导航菜单')
    .focusable(true)
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) this.setPressed(true);
      else if (event.type === TouchType.Up || event.type === TouchType.Cancel) this.setPressed(false);
    })
    .onClick(this.action)
    .borderRadius(AppTheme.radiusButton)
  }
}
