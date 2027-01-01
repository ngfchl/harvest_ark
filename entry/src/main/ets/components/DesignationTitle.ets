import { AppTheme } from '../common/AppTheme';
import { Designation, designationDetails } from '../model/DashboardLayout';
import { ActionLink } from './PageControls';

const RAINBOW: string[] = ['#F43F5E', '#F97316', '#EAB308', '#22C55E', '#06B6D4', '#6366F1', '#D946EF'];

@ComponentV2
export struct DesignationTitle {
  @Require @Param designation: Designation;
  @Require @Param count: number;
  @Local expanded: boolean = false;
  @Local phase: number = 0;
  private timer: number = -1;

  aboutToAppear(): void {
    this.timer = setInterval(() => this.phase = (this.phase + 1) % (RAINBOW.length * 6), 180);
  }

  aboutToDisappear(): void {
    if (this.timer >= 0) clearInterval(this.timer);
  }

  private characterColor(index: number): string {
    const offset = (index + this.phase / 6) % RAINBOW.length;
    const left = Math.floor(offset);
    const fraction = offset - left;
    return blendHex(RAINBOW[left], RAINBOW[(left + 1) % RAINBOW.length], fraction);
  }

  @Builder
  private details() {
    Column({ space: 10 }) {
      Text(this.designation.title).fontSize(18).fontWeight(FontWeight.Bold).fontColor(AppTheme.currentTextPrimary)
      Text('已加入 ' + this.count + ' 个站点').fontSize(13).fontColor(AppTheme.currentTextSecondary)
      Progress({ value: this.designation.percent, total: 100 }).color(AppTheme.currentAccent)
      Text(this.designation.next).fontSize(13).fontColor(AppTheme.currentTextSecondary)
      Divider().color(AppTheme.currentBorder)
      ForEach(designationDetails(this.count), (line: string) => {
        Text(line).fontSize(13).fontColor(AppTheme.currentTextPrimary).width('100%')
      }, (line: string) => line)
      ActionLink({ label: '关闭', inline: true, action: () => this.expanded = false })
    }.width('100%').alignItems(HorizontalAlign.Start).padding(16)
  }

  build() {
    Row() {
      if (this.designation.title === '天命之子') {
        Row({ space: 0 }) {
          ForEach(this.designation.title.split(''), (character: string, index: number) => {
            Text(character).fontSize(16).fontWeight(FontWeight.Bold).fontColor(this.characterColor(index))
          }, (character: string, index: number) => index + ':' + character)
        }.accessibilityText(this.designation.title)
      } else {
        Text(this.designation.title).fontSize(16).fontWeight(FontWeight.Bold).fontColor(AppTheme.currentTextPrimary)
      }
    }.bindPopup(this.expanded, {
      builder: this.details, placement: Placement.Bottom, popupColor: AppTheme.currentCardBackground,
      autoCancel: true, onStateChange: state => { if (!state.isVisible) this.expanded = false; }
    })
    .onClick(() => this.expanded = true)
  }
}

function blendHex(left: string, right: string, fraction: number): string {
  const a = parseInt(left.substring(1), 16);
  const b = parseInt(right.substring(1), 16);
  const channel = (shift: number): number => {
    const start = (a >> shift) & 255;
    const end = (b >> shift) & 255;
    return Math.round(start + (end - start) * fraction);
  };
  const value = (channel(16) << 16) | (channel(8) << 8) | channel(0);
  return '#' + value.toString(16).padStart(6, '0');
}
