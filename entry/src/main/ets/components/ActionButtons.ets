import { AppTheme } from '../common/AppTheme';

export class ActionSpec {
  label: string;
  action: () => void;
  danger: boolean;
  selected: boolean;
  disabled: boolean;

  constructor(label: string, action: () => void, danger: boolean = false,
    selected: boolean = false, disabled: boolean = false) {
    this.label = label;
    this.action = action;
    this.danger = danger;
    this.selected = selected;
    this.disabled = disabled;
  }
}

@Component
export struct ActionButton {
  @Prop label: string = '';
  @Prop danger: boolean = false;
  @Prop selected: boolean = false;
  @Prop disabled: boolean = false;
  @Prop inline: boolean = false;
  @Prop grow: boolean = false;
  action: () => void = () => {};

  build() {
    Button(this.label)
      .type(ButtonType.Normal)
      .height(36)
      .responseRegion(AppTheme.touchRegion(36))
      .width(this.inline ? 'auto' : '100%')
      .fontSize(13)
      .fontColor(this.selected ? AppTheme.onAccent : this.danger ? AppTheme.danger : AppTheme.currentAccent)
      .backgroundColor(this.selected ? AppTheme.currentAccent : this.danger ? AppTheme.dangerLight : AppTheme.accentLight)
      .padding({ left: 12, right: 12 })
      .enabled(!this.disabled)
      .opacity(this.disabled ? 0.45 : 1)
      .onClick(this.action)
      .borderRadius(AppTheme.radiusButton)
  }
}

@Component
export struct ActionGroup {
  @Prop actions: ActionSpec[] = [];

  build() {
    Row({ space: 8 }) {
      ForEach(this.actions, (item: ActionSpec) => {
        ActionButton({ label: item.label, action: item.action, danger: item.danger,
          selected: item.selected, disabled: item.disabled }).layoutWeight(1).width('100%')
      }, (item: ActionSpec) => item.label)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }
}
