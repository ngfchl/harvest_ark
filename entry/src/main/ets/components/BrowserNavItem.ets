import { AppTheme } from '../common/AppTheme';

@Component
export struct BrowserNavItem {
  @Prop label: string = '';
  @Prop symbol: Resource = $r('sys.symbol.chevron_left');
  @Prop selected: boolean = false;
  @Prop disabled: boolean = false;
  action: () => void = () => {};
  @State pressed: boolean = false;
  @State hovered: boolean = false;

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('88%')
        .height(42)
        .borderRadius(AppTheme.radiusButton)
        .clip(true)
        .backgroundColor(AppTheme.tint(AppTheme.navigationAccent, this.selected ? '12' : '20'))
        .border({ width: 0.7, color: AppTheme.tint(AppTheme.navigationAccent, '35') })
        .opacity(this.pressed ? 1 : (this.hovered && !this.selected ? 0.55 : 0))
      Column({ space: 4 }) {
        SymbolGlyph(this.symbol)
          .fontSize(this.selected ? 24 : 22)
          .fontColor([this.disabled ? AppTheme.textDisabled :
            (this.selected ? AppTheme.navigationAccent : AppTheme.navigationInactiveColor)])
        Text(this.label)
          .fontSize(11)
          .lineHeight(14)
          .fontColor(this.disabled ? AppTheme.textDisabled :
            (this.selected ? AppTheme.navigationAccent : AppTheme.navigationInactiveColor))
          .fontWeight(this.selected ? FontWeight.Medium : FontWeight.Normal)
          .maxLines(1)
      }.justifyContent(FlexAlign.Center)
        .translate({ y: this.selected ? -1 : 0 })
    }.layoutWeight(1).height('100%')
      .scale({ x: this.pressed ? 0.96 : 1, y: this.pressed ? 0.96 : 1 })
      .animation({ duration: 180, curve: Curve.EaseOut })
      .enabled(!this.disabled)
      .onHover((value: boolean) => this.hovered = value)
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) this.pressed = true;
        else if (event.type === TouchType.Up || event.type === TouchType.Cancel) this.pressed = false;
      })
      .onClick(this.action)
      .accessibilityText(this.label)
      .accessibilitySelected(this.selected)
      .focusable(true)
      .focusOnTouch(false)
  }
}
