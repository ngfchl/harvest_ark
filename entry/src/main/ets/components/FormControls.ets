import { AppTheme } from '../common/AppTheme';
import { SafeArea } from '../common/SafeArea';

@Component
export struct FormField {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  @Prop label: string = '';
  @Prop value: string = '';
  @Prop hint: string = '';
  @Prop type: InputType = InputType.Normal;
  @Prop multiline: boolean = false;
  @Prop editable: boolean = true;
  change: (value: string) => void = () => {};

  build() {
    Column({ space: 6 }) {
      Text(this.label).fontSize(13).fontColor(AppTheme.currentTextSecondary).maxLines(2)
      if (this.multiline) {
        TextArea({ text: this.value, placeholder: this.hint }).height(96).fontSize(14)
          .fontColor(AppTheme.currentTextPrimary).backgroundColor(AppTheme.currentBackground)
          .borderRadius(10).onChange(this.change)
          .onFocus(() => SafeArea.onInputFocus()).onBlur(() => SafeArea.onInputBlur())
      } else {
        TextInput({ text: this.value, placeholder: this.hint }).type(this.type).fontSize(14).height(42)
          .fontColor(AppTheme.currentTextPrimary).backgroundColor(AppTheme.currentBackground)
          .borderRadius(10).onChange(this.change)
          .onFocus(() => SafeArea.onInputFocus()).onBlur(() => SafeArea.onInputBlur())
      }
    }.width('100%').alignItems(HorizontalAlign.Start).enabled(this.editable)
  }
}

@Component
export struct FormSelect {
  @Prop label: string = '';
  @Prop values: string[] = [];
  @Prop selectedIndex: number = -1;
  @Prop hint: string = '请选择';
  change: (position: number) => void = () => {};

  private options(): SelectOption[] {
    return this.values.map((value: string): SelectOption => {
      const option: SelectOption = { value: value };
      return option;
    });
  }

  build() {
    Column({ space: 6 }) {
      Text(this.label).fontSize(13).fontColor(AppTheme.currentTextSecondary).maxLines(2)
      Select(this.options()).selected(this.selectedIndex)
        .value(this.values[this.selectedIndex] ?? this.hint)
        .font({ size: 14 }).fontColor(AppTheme.currentTextPrimary)
        .backgroundColor(AppTheme.currentBackground).borderRadius(10)
        .width('100%').height(42).enabled(this.values.length > 0)
        .onSelect((position: number) => {
          if (position >= 0 && position < this.values.length) {
            this.change(position);
          }
        })
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}

@Component
export struct FormSwitch {
  @Prop label: string = '';
  @Prop checked: boolean = false;
  change: (value: boolean) => void = () => {};

  build() {
    Row({ space: 10 }) {
      Text(this.label).fontSize(14).fontColor(AppTheme.currentTextPrimary).layoutWeight(1)
        .maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
      Toggle({ type: ToggleType.Switch, isOn: this.checked }).selectedColor(AppTheme.currentAccent).onChange(this.change)
    }.width('100%')
  }
}

@Component
export struct FormHeader {
  @Prop title: string = '';
  @Prop actionLabel: string = '取消';
  @Prop radius: number = AppTheme.radiusButton;
  @Prop foreground: ResourceColor = AppTheme.currentTextPrimary;
  @Prop secondary: ResourceColor = AppTheme.currentTextSecondary;
  close: () => void = () => {};

  build() {
    Row({ space: 8 }) {
      Text(this.title).fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.foreground)
        .layoutWeight(1).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      Button(this.actionLabel).fontSize(14).height(44).fontColor(this.secondary)
        .backgroundColor(Color.Transparent).padding({ left: 10, right: 10 }).onClick(this.close)
        .type(ButtonType.Normal)
        .borderRadius(this.radius)
    }.width('100%')
  }
}

@Component
export struct FormChoices {
  @Prop label: string = '';
  @Prop values: string[] = [];
  @Prop selectedIndex: number = -1;
  change: (position: number) => void = () => {};

  build() {
    Column({ space: 6 }) {
      Text(this.label).fontSize(13).fontColor(AppTheme.currentTextSecondary)
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.values, (value: string, index: number) => {
          Button(value).fontSize(13).height(36).type(ButtonType.Normal)
            .fontColor(this.selectedIndex === index ? AppTheme.onAccent : AppTheme.currentTextPrimary)
            .backgroundColor(this.selectedIndex === index ? AppTheme.currentAccent : AppTheme.currentSurface)
            .borderRadius(AppTheme.radiusButton).margin({ right: 8, bottom: 8 })
            .onClick(() => this.change(index))
        }, (value: string, index: number) => index + ':' + value)
      }.width('100%')
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
