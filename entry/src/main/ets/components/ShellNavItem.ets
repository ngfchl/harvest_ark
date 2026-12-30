import { AppTheme } from '../common/AppTheme';

@Component
export struct ShellNavItem {
  @Prop label: string = '';
  @Prop icon: Resource = $r('app.media.nav_dash_mask');
  @Prop selected: boolean = false;
  @Prop accent: string = AppTheme.accent;
  action: () => void = () => {};
  @State pressed: boolean = false;
  @State hovered: boolean = false;

  private setPressed(value: boolean): void {
    animateTo({ duration: 140, curve: Curve.EaseOut }, () => this.pressed = value);
  }

  private setHovered(value: boolean): void {
    animateTo({ duration: 180, curve: Curve.EaseOut }, () => this.hovered = value);
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('88%')
        .height(42)
        .borderRadius(AppTheme.radiusButton)
        .clip(true)
        .backgroundColor(AppTheme.tint(this.accent, this.selected ? '12' : '20'))
        .border({ width: 0.7, color: AppTheme.tint(this.accent, '35') })
        .opacity(this.pressed ? 1 : (this.hovered && !this.selected ? 0.55 : 0))
      Column({ space: 4 }) {
        Image(this.icon)
          .width(this.selected ? 24 : 22)
          .height(this.selected ? 24 : 22)
          .objectFit(ImageFit.Contain)
          .colorFilter(AppTheme.iconColorFilter(this.selected ? this.accent : AppTheme.navigationInactiveColor))
        Text(this.label)
          .fontSize(11)
          .lineHeight(14)
          .fontColor(this.selected ? this.accent : AppTheme.navigationInactiveColor)
          .fontWeight(this.selected ? FontWeight.Medium : FontWeight.Normal)
          .maxLines(1)
      }
      .justifyContent(FlexAlign.Center)
      .translate({ y: this.selected ? -1 : 0 })
    }
    .layoutWeight(1)
    .height('100%')
    .scale({ x: this.pressed ? 0.96 : 1, y: this.pressed ? 0.96 : 1 })
    .animation({ duration: 180, curve: Curve.EaseOut })
    .onHover((value: boolean) => this.setHovered(value))
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) this.setPressed(true);
      else if (event.type === TouchType.Up || event.type === TouchType.Cancel) this.setPressed(false);
    })
    .onClick(this.action)
    .accessibilityText(this.label)
    .accessibilitySelected(this.selected)
    .focusable(true)
    .focusOnTouch(false)
  }
}
