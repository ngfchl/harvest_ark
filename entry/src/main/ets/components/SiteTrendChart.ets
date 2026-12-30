import { AppTheme } from '../common/AppTheme';
import { SiteInfo, SiteDailyStatus } from '../model/Models';
import { SITE_METRICS, SiteTrend } from '../model/SiteProgress';
import { formatCompactBytes, formatRatio } from './Widgets';

@ComponentV2
export struct SiteTrendChart {
  @Param site: SiteInfo = new SiteInfo();
  @Local metric: number = 0;
  @Local limit: number = 30;
  @Local cursor: number = 0;
  @Local trend: SiteTrend = new SiteTrend(new SiteInfo(), 0, 30);

  aboutToAppear(): void {
    this.select(0, 30);
  }

  private select(metric: number, limit: number): void {
    this.metric = metric;
    this.limit = limit;
    this.trend = new SiteTrend(this.site, metric, limit);
    this.cursor = Math.max(0, this.trend.days.length - 1);
  }

  private caption(index: number): string {
    const day = this.trend.days[index];
    if (!day) return '暂无历史记录';
    const value = this.trend.values[index];
    return day.date + '  ' + (this.trend.bytes ? formatCompactBytes(value) : formatRatio(value));
  }

  build() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text('历史趋势').fontWeight(FontWeight.Medium).fontColor(AppTheme.currentTextPrimary).layoutWeight(1)
        ForEach([7, 30, 90], (limit: number) => {
          Button(`${limit} 条`).height(40).fontSize(13).padding({ left: 10, right: 10 })
            .backgroundColor(this.limit === limit ? AppTheme.currentAccent : AppTheme.currentSurface)
            .fontColor(this.limit === limit ? AppTheme.onAccent : AppTheme.currentTextSecondary)
            .responseRegion(AppTheme.touchRegion(40))
            .onClick(() => this.select(this.metric, limit))
            .type(ButtonType.Normal)
            .borderRadius(AppTheme.radiusButton)
        })
      }.width('100%')
      Scroll() {
        Row({ space: 8 }) {
          ForEach(SITE_METRICS, (name: string, i: number) => {
            Text(name).fontSize(14).height(40).padding(6)
              .fontColor(this.metric === i ? AppTheme.currentAccent : AppTheme.currentTextMuted)
              .fontWeight(this.metric === i ? FontWeight.Bold : FontWeight.Normal)
              .responseRegion(AppTheme.touchRegion(40))
              .onClick(() => this.select(i, this.limit))
          })
        }
      }.width('100%').scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).align(Alignment.Start)
      Row({ space: 1 }) {
        ForEach(this.trend.days, (day: SiteDailyStatus, i: number) => {
          Column() {
            Column().width('100%').borderRadius(3)
              .height(this.trend.max > 0 && this.trend.values[i] > 0 ? Math.max(2, 100 * this.trend.values[i] / this.trend.max) : 0)
              .backgroundColor(AppTheme.currentAccent).opacity(this.cursor === i ? 1 : 0.45)
          }.height(100).layoutWeight(1).justifyContent(FlexAlign.End).onClick(() => this.cursor = i)
          .accessibilityText(this.caption(i))
        }, (day: SiteDailyStatus) => `${day.date}-${this.metric}-${this.limit}`)
      }.height(100).width('100%').backgroundColor(AppTheme.currentSurface)
      Row({ space: 4 }) {
        Button('‹').width(44).height(44).accessibilityText('上一条').enabled(this.cursor > 0).onClick(() => this.cursor--)
          .type(ButtonType.Normal)
          .borderRadius(AppTheme.radiusButton)
          Text(this.caption(this.cursor)).fontSize(14).fontColor(AppTheme.currentTextPrimary)
          .layoutWeight(1).textAlign(TextAlign.Center)
        Button('›').width(44).height(44).accessibilityText('下一条')
          .enabled(this.cursor + 1 < this.trend.days.length).onClick(() => this.cursor++)
          .type(ButtonType.Normal)
          .borderRadius(AppTheme.radiusButton)
      }.width('100%')
    }.width('100%').padding(12).backgroundColor(AppTheme.currentCardBackground).borderRadius(AppTheme.radiusCard)
  }
}
