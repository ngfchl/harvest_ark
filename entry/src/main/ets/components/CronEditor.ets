import { AppTheme } from '../common/AppTheme';
import { describeCron } from '../model/Models';
import { ActionLink } from './PageControls';

const LABELS: string[] = ['分钟', '小时', '日期', '月份', '星期'];
const PRESETS: string[] = ['每小时', '每日零点', '工作日 8 点'];

@ComponentV2
export struct CronEditor {
  @Require @Param expression: string;
  @Event change: (expression: string) => void = () => {};
  @Local expanded: number = -1;
  @Local advanced: boolean = false;

  private parts(): string[] {
    const parts = this.expression.trim().split(/\s+/);
    return parts.length === 5 ? parts : ['*', '*', '*', '*', '*'];
  }

  private update(index: number, value: string): void {
    const parts = this.parts();
    parts[index] = value;
    this.change(parts.join(' '));
  }

  private values(index: number): string[] {
    if (index === 0 || index === 1) {
      const count = index === 0 ? 60 : 24;
      return ['*'].concat(Array.from({ length: count }, (_: void, i: number) => String(i)));
    }
    if (index === 3) return ['*'].concat(Array.from({ length: 12 }, (_: void, i: number) => String(i + 1)));
    const count = index === 2 ? 31 : 7;
    return ['*'].concat(Array.from({ length: count }, (_: void, i: number) => String(index === 2 ? i + 1 : i)));
  }

  build() {
    Column({ space: 10 }) {
      Text('运行规律：' + describeCron(this.expression)).fontSize(13).fontColor(AppTheme.currentTextPrimary)
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(['0 * * * *', '0 0 * * *', '0 8 * * 1-5'], (value: string, index: number) => {
          ActionLink({ label: PRESETS[index], inline: true, selected: this.expression === value,
            action: () => { this.expanded = -1; this.change(value); } }).margin({ right: 8, bottom: 6 })
        }, (value: string) => value)
      }.width('100%')
      Row({ space: 8 }) {
        Button('分钟 · ' + this.parts()[0]).fontSize(12).height(40).layoutWeight(1)
          .type(ButtonType.Normal).borderRadius(AppTheme.radiusButton)
          .fontColor(this.expanded === 0 ? AppTheme.onAccent : AppTheme.currentTextPrimary)
          .backgroundColor(this.expanded === 0 ? AppTheme.currentAccent : AppTheme.currentSurface)
          .onClick(() => this.expanded = this.expanded === 0 ? -1 : 0)
        Button('小时 · ' + this.parts()[1]).fontSize(12).height(40).layoutWeight(1)
          .type(ButtonType.Normal).borderRadius(AppTheme.radiusButton)
          .fontColor(this.expanded === 1 ? AppTheme.onAccent : AppTheme.currentTextPrimary)
          .backgroundColor(this.expanded === 1 ? AppTheme.currentAccent : AppTheme.currentSurface)
          .onClick(() => this.expanded = this.expanded === 1 ? -1 : 1)
        Button('高级').fontSize(12).height(40).layoutWeight(1)
          .type(ButtonType.Normal).borderRadius(AppTheme.radiusButton)
          .fontColor(this.advanced ? AppTheme.onAccent : AppTheme.currentTextPrimary)
          .backgroundColor(this.advanced ? AppTheme.currentAccent : AppTheme.currentSurface)
          .onClick(() => { this.advanced = !this.advanced; this.expanded = -1; })
      }.width('100%').alignItems(VerticalAlign.Center)
      if (this.advanced) {
        GridRow({ columns: { xs: 3, sm: 3, md: 3 }, gutter: { x: 8, y: 8 } }) {
          ForEach(LABELS.slice(2), (label: string, index: number) => {
            GridCol() {
              Button(label + ' · ' + this.parts()[index + 2]).fontSize(12).height(40).width('100%')
                .type(ButtonType.Normal).borderRadius(AppTheme.radiusButton)
                .fontColor(this.expanded === index + 2 ? AppTheme.onAccent : AppTheme.currentTextPrimary)
                .backgroundColor(this.expanded === index + 2 ? AppTheme.currentAccent : AppTheme.currentSurface)
                .onClick(() => this.expanded = this.expanded === index + 2 ? -1 : index + 2)
            }
          }, (label: string) => label)
        }.width('100%')
      }
      if (this.expanded >= 0) {
        Text('选择' + LABELS[this.expanded] + '，或在下方表达式中输入列表、范围和步长。')
          .fontSize(12).fontColor(AppTheme.currentTextMuted)
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.values(this.expanded), (value: string) => {
            ActionLink({ label: value === '*' ? '每' + LABELS[this.expanded] :
              (this.expanded === 4 && value === '0' ? '周日' : value),
              inline: true, selected: this.parts()[this.expanded] === value, action: () => this.update(this.expanded, value) })
              .margin({ right: 5, bottom: 5 })
          }, (value: string) => value)
        }.width('100%')
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}
