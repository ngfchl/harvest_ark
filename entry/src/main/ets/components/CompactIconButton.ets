import { AppTheme } from '../common/AppTheme';

/** 小型图标操作，文字仅用于无障碍读屏。 */
@Component
export struct CompactIconButton {
  @Prop label: string = '';
  @Prop symbol: Resource = $r('sys.symbol.gearshape');
  @Prop selected: boolean = false;
  @Prop disabled: boolean = false;
  @Prop busy: boolean = false;
  @Prop buttonSize: number = 34;
  @Prop foreground: ResourceColor = AppTheme.currentAccent;
  @Prop buttonBackground: ResourceColor = AppTheme.accentLight;
  action: () => void = () => {};

  build() {
    Button({ type: ButtonType.Normal }) {
      if (this.busy) {
        LoadingProgress().width(17).height(17).color(this.foreground)
      } else {
        SymbolGlyph(this.symbol).fontSize(this.buttonSize >= 40 ? 20 : 17).fontColor([this.foreground])
      }
    }
    .width(this.buttonSize).height(this.buttonSize).padding(0)
    .borderRadius(AppTheme.radiusButton)
    .backgroundColor(this.selected ? AppTheme.currentAccent : this.buttonBackground)
    .opacity(this.disabled ? 0.45 : 1)
    .enabled(!this.disabled && !this.busy)
    .responseRegion(AppTheme.touchRegion(this.buttonSize))
    .accessibilityText(this.label)
    .accessibilitySelected(this.selected)
    .onClick(this.action)
  }
}
