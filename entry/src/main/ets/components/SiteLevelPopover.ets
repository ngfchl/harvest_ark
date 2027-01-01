import { AppTheme } from '../common/AppTheme';
import { SiteInfo } from '../model/Models';
import { SiteConfig } from '../model/SiteConfig';
import { SiteLevel, SiteProgress, LevelGoal } from '../model/SiteProgress';
import { FormHeader } from './FormControls';
import { ActionLink } from './PageControls';
import { formatSize } from './Widgets';

@Component
export struct SiteLevelPopover {
  site: SiteInfo = new SiteInfo();
  config: SiteConfig = new SiteConfig({});
  close: () => void = () => {};
  @State expanded: string = '';

  private progress(): SiteProgress {
    return new SiteProgress(this.config.levels, this.site);
  }

  private levelGoal(goal: LevelGoal): string {
    const format = (value: number): string => goal.bytes ? formatSize(value) :
      (goal.suffix === '%' ? (value * 100).toFixed(2) + '%' : String(value) + goal.suffix);
    return format(goal.value) + ' / ' + format(goal.required);
  }

  build() {
    Column({ space: 10 }) {
      FormHeader({ title: '等级信息 · ' + this.site.site, actionLabel: '关闭', close: this.close })
      Scroll() {
        Column({ space: 10 }) {
          Text('当前等级 · ' + (this.site.levelName || '未知')).fontSize(14).fontColor(AppTheme.currentAccent)
          if (this.progress().milestone) Text(this.progress().milestone).fontSize(13).fontColor(AppTheme.success)
          if (!this.config.levels.length) {
            Text('暂无等级配置').fontSize(13).fontColor(AppTheme.currentTextSecondary)
          }
          ForEach(this.progress().ordered, (level: SiteLevel) => {
            Column({ space: 6 }) {
              ActionLink({ label: level.displayName() +
                (level.matches(this.site.levelName.trim()) ? ' · 当前' : ''),
                selected: this.expanded === level.key, action: () => this.expanded = this.expanded === level.key ? '' : level.key })
              if (this.expanded === level.key) {
                if (level.requirements.length) {
                  Text(level.requirements.join(' · ')).fontSize(12).fontColor(AppTheme.currentTextSecondary)
                }
                if (level.rights) {
                  Text('权限 ' + level.rights).fontSize(12).fontColor(AppTheme.currentTextSecondary)
                }
                if (level.id === 0) Text('特殊等级，无升级门槛').fontSize(12).fontColor(AppTheme.currentTextMuted)
                if (level.keep) Text('保号等级').fontSize(12).fontColor(AppTheme.currentTextSecondary)
                if (level.graduation) Text('毕业等级').fontSize(12).fontColor(AppTheme.currentTextSecondary)
              }
            }.width('100%').alignItems(HorizontalAlign.Start)
          }, (level: SiteLevel) => level.key)
          if (this.progress().goals.length) {
            Text(this.progress().title).fontSize(14).fontWeight(FontWeight.Bold).fontColor(AppTheme.currentTextPrimary)
            ForEach(this.progress().goals, (goal: LevelGoal) => {
              Column({ space: 3 }) {
                Text(goal.label + ' · ' + this.levelGoal(goal)).fontSize(12).fontColor(AppTheme.currentTextPrimary)
                Progress({ value: goal.percent, total: 100 }).color(AppTheme.currentAccent).width('100%')
              }.width('100%')
            }, (goal: LevelGoal) => goal.label)
          }
        }.width('100%').alignItems(HorizontalAlign.Start)
      }.constraintSize({ maxHeight: 350 }).width('100%')
    }.width(320).constraintSize({ maxWidth: '92%' }).padding(14)
  }
}
