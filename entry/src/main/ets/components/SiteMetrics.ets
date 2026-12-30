import { AppTheme } from '../common/AppTheme';
import { SiteInfo, SiteDailyStatus } from '../model/Models';
import { formatCompact, formatCompactBytes, formatRatio } from './Widgets';

export const SITE_STYLES: string[] = ['经典', '简明', '网格', '面板'];

@Component
export struct SiteMetrics {
  site: SiteInfo = new SiteInfo();
  @Prop variant: number = 0;
  private current: SiteDailyStatus = new SiteDailyStatus();
  private previous: SiteDailyStatus | null = null;

  aboutToAppear(): void {
    this.current = this.site.latestDailyStatus ?? new SiteDailyStatus();
    const rows = this.site.dailyStatus;
    if (rows) {
      const dates = Object.keys(rows).sort();
      if (dates.length >= 2) this.previous = rows[dates[dates.length - 2]];
    }
  }

  private delta(upload: boolean): string {
    if (!this.previous) return '暂无增量';
    const diff = upload ? this.current.uploaded - this.previous.uploaded : this.current.downloaded - this.previous.downloaded;
    return (diff > 0 ? '+' : '') + formatCompactBytes(diff);
  }

  @Builder
  private traffic(upload: boolean) {
    Column({ space: 4 }) {
      Text(upload ? '↑ 上传量' : '↓ 下载量').fontSize(12).fontColor(AppTheme.currentTextSecondary)
      Text(formatCompactBytes(upload ? this.current.uploaded : this.current.downloaded))
        .fontSize(this.variant === 1 ? 19 : 16).fontWeight(FontWeight.Bold).fontColor(AppTheme.currentTextPrimary)
        .maxLines(1).minFontSize(12).maxFontSize(19)
      if (this.variant !== 3) {
        Text(this.delta(upload)).fontSize(12).fontColor(AppTheme.currentTextSecondary)
      }
    }.padding(this.variant === 1 ? 4 : 10).layoutWeight(1)
    .backgroundColor(this.variant === 1 ? Color.Transparent : this.variant === 0 ? AppTheme.currentSurface :
      AppTheme.tint(upload ? AppTheme.success : AppTheme.currentAccent, '19'))
    .borderRadius(10).alignItems(this.variant === 1 ? HorizontalAlign.Center : HorizontalAlign.Start)
  }

  @Builder
  private metric(name: string, value: string) {
    Column({ space: 3 }) {
      Text(name).fontSize(11).fontColor(AppTheme.currentTextSecondary).maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(value).fontSize(13).minFontSize(10).maxFontSize(14).fontWeight(FontWeight.Medium)
        .fontColor(AppTheme.currentTextPrimary).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
    }.layoutWeight(1).padding({ top: 6, bottom: 6, left: 2, right: 2 })
    .backgroundColor(this.variant === 1 ? Color.Transparent : AppTheme.currentSurface)
    .borderRadius(this.variant === 3 ? 0 : 8)
    .accessibilityText(name + ' ' + value)
  }

  build() {
    Column({ space: this.variant === 3 ? 2 : 6 }) {
      if (!this.site.latestDailyStatus) {
        Text('暂未获取站点数据').fontColor(AppTheme.currentTextMuted).fontSize(13).padding(10)
      } else {
        Row({ space: 8 }) {
          this.traffic(true)
          if (this.variant === 1) {
            Divider().vertical(true).height(48).color(AppTheme.currentBorder)
          }
          this.traffic(false)
        }.width('100%')
        if (this.variant === 1) {
          Divider().color(AppTheme.currentBorder)
        }
        Row({ space: this.variant === 3 ? 2 : 6 }) {
          this.metric('做种', formatCompact(this.current.seed))
          this.metric('下载中', formatCompact(this.current.leech))
          this.metric('做种量', formatCompactBytes(this.current.seedVolume))
          if (this.variant === 0 || this.variant === 3) {
            this.metric('分享率', formatRatio(this.current.ratio))
          }
        }.width('100%')
        Row({ space: this.variant === 3 ? 2 : 6 }) {
          this.metric('魔力值', formatCompact(this.current.myBonus))
          this.metric('积分', formatCompact(this.current.myScore))
          this.metric('时魔', formatCompact(this.current.bonusHour))
          if (this.variant === 0 || this.variant === 3) {
            this.metric('发布', formatCompact(this.current.publish))
          }
        }.width('100%')
        if (this.variant === 2 || this.variant === 3) {
          Row({ space: this.variant === 3 ? 2 : 6 }) {
            if (this.variant === 2) {
              this.metric('分享率', formatRatio(this.current.ratio))
              this.metric('发布', formatCompact(this.current.publish))
            } else {
              this.metric('做种天数', formatCompact(this.current.seedDays))
              this.metric('HR', this.current.myHr)
              this.metric('上传增量', this.delta(true))
            }
            this.metric('邀请', formatCompact(this.current.invitation))
          }.width('100%')
        }
      }
    }.width('100%')
  }
}
