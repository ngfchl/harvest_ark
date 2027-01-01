import { LengthMetrics } from '@kit.ArkUI';
import { AppTheme } from '../common/AppTheme';
import { SafeArea } from '../common/SafeArea';
import { Prefs } from '../common/Prefs';
import { CARDS, CHART_METRICS, DashboardLayout, OVERVIEW_METRICS } from '../model/DashboardLayout';
import { FormHeader, FormSwitch } from './FormControls';
import { ActionLink } from './PageControls';

@Component
export struct ChartSettings {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  initial: DashboardLayout = new DashboardLayout();
  close: () => void = () => {};
  saved: (layout: DashboardLayout) => void = () => {};
  @State order: string[] = [];
  @State hidden: string[] = [];
  @State metrics: string[] = [];
  @State chartMetrics: string[] = [];
  @State trendDays: number = 7;
  @State count: number = 15;
  @State busy: boolean = false;
  @State error: string = '';

  aboutToAppear(): void {
    this.reset(this.initial);
  }

  private reset(layout: DashboardLayout): void {
    this.order = layout.order.slice();
    this.hidden = layout.hidden.slice();
    this.metrics = layout.metrics.slice();
    this.chartMetrics = layout.chartMetrics.slice();
    this.trendDays = layout.trendDays;
    this.count = layout.count;
  }

  private move(key: string, delta: number): void {
    const index = this.order.indexOf(key);
    const to = index + delta;
    if (index < 0 || to < 0 || to >= this.order.length) return;
    const list = this.order.slice();
    list.splice(index, 1);
    list.splice(to, 0, key);
    this.order = list;
  }

  private async save(): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    try {
      const layout = new DashboardLayout({
        'hidden': this.hidden, 'order': this.order, 'count': this.count,
        'metrics': this.metrics, 'chartMetrics': this.chartMetrics, 'trendDays': this.trendDays
      });
      if (!layout.visible().length) throw new Error('请至少保留一张卡片');
      await Prefs.setJson('dashboard_cards', layout);
      this.saved(layout);
    } catch (e) {
      this.error = e instanceof Error ? e.message : '设置保存失败';
    } finally {
      this.busy = false;
    }
  }

  build() {
    Column({ space: 12 }) {
      FormHeader({ title: '仪表盘卡片设置', close: this.close })
      Scroll() {
        Column({ space: 12 }) {
          Row() {
            Text(`矩形图显示前 ${this.count} 站`).fontSize(14).fontColor(AppTheme.currentTextPrimary).layoutWeight(1)
            ActionLink({ label: '恢复默认', inline: true, action: () => this.reset(new DashboardLayout()) })
          }.width('100%')
          Slider({ value: this.count, min: 10, max: 50, step: 1 }).selectedColor(AppTheme.currentAccent)
            .onChange(v => this.count = Math.round(v))
          Text('趋势默认周期').fontSize(14).fontColor(AppTheme.currentTextPrimary).width('100%')
          Row({ space: 8 }) {
            ForEach([1, 7, 30], (days: number) => {
              Button(days === 1 ? '今日' : days === 7 ? '本周' : '本月')
                .type(ButtonType.Normal).height(36).fontSize(13).layoutWeight(1)
                .fontColor(this.trendDays === days ? AppTheme.onAccent : AppTheme.currentTextPrimary)
                .backgroundColor(this.trendDays === days ? AppTheme.currentAccent : AppTheme.currentSurface)
                .borderRadius(AppTheme.radiusButton).onClick(() => this.trendDays = days)
            }, (days: number) => `trend-${days}`)
          }.width('100%').alignItems(VerticalAlign.Center)
          Text('总览指标').fontSize(14).fontWeight(FontWeight.Bold).fontColor(AppTheme.currentTextPrimary)
            ForEach(Object.keys(OVERVIEW_METRICS), (key: string) => {
                FormSwitch({ label: OVERVIEW_METRICS[key], checked: this.metrics.includes(key), change: enabled => {
                  this.metrics = this.toggleMetric(this.metrics, key, enabled, Object.keys(OVERVIEW_METRICS));
                } })
            }, (key: string) => `metric-${key}`)
          Text('趋势图指标').fontSize(14).fontWeight(FontWeight.Bold).fontColor(AppTheme.currentTextPrimary)
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(6), cross: LengthMetrics.vp(4) } }) {
            ForEach(Object.keys(CHART_METRICS), (key: string) => {
              ActionLink({ label: CHART_METRICS[key], inline: true, selected: this.chartMetrics.includes(key), action: () => {
                this.chartMetrics = this.toggleMetric(this.chartMetrics, key, !this.chartMetrics.includes(key), Object.keys(CHART_METRICS));
              } })
            }, (key: string) => `chart-metric-${key}`)
          }.width('100%')
          Text('卡片显示与顺序').fontSize(14).fontWeight(FontWeight.Bold).fontColor(AppTheme.currentTextPrimary)
            ForEach(this.order, (key: string, index: number) => {
                Row({ space: 6 }) {
                  FormSwitch({ label: CARDS[key], checked: !this.hidden.includes(key), change: enabled => {
                    const other = this.hidden.filter(k => k !== key);
                    this.hidden = enabled ? other : other.concat(key);
                  } }).layoutWeight(1)
                  Button('↑').width(40).height(40).fontColor(AppTheme.currentAccent).backgroundColor(AppTheme.accentLight)
                    .enabled(index > 0).accessibilityText('上移' + CARDS[key]).onClick(() => this.move(key, -1))
                    .type(ButtonType.Normal)
                    .borderRadius(AppTheme.radiusButton)
                    Button('↓').width(40).height(40).fontColor(AppTheme.currentAccent).backgroundColor(AppTheme.accentLight)
                    .enabled(index < this.order.length - 1).accessibilityText('下移' + CARDS[key]).onClick(() => this.move(key, 1))
                      .type(ButtonType.Normal)
                      .borderRadius(AppTheme.radiusButton)
            }.width('100%').height(48)
          }, (key: string, index: number) => key + index)
        }.width('100%').alignItems(HorizontalAlign.Start)
      }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(180) }).width('100%').align(Alignment.Top)
      if (this.error) {
        Text(this.error).fontColor(AppTheme.danger).fontSize(13)
      }
      Button('保存布局').height(44).width('100%').backgroundColor(AppTheme.currentAccent).onClick(() => this.save())
        .type(ButtonType.Normal)
        .borderRadius(AppTheme.radiusButton)
    }.width('100%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).backgroundColor(AppTheme.currentCardBackground).enabled(!this.busy)
    .padding({ left: 18, right: 18, top: 10, bottom: SafeArea.bottomPadding + 12 })
  }

  private toggleMetric(current: string[], key: string, enabled: boolean, all: string[]): string[] {
    const next = current.filter(item => item !== key);
    if (enabled) next.push(key);
    if (next.length === 0) return current.length ? current : [all[0]];
    return next;
  }
}
