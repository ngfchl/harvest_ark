import { LengthMetrics } from '@kit.ArkUI';
import { AppTheme } from '../common/AppTheme';
import { SafeArea } from '../common/SafeArea';
import { SiteInfo } from '../model/Models';
import { SiteConfig } from '../model/SiteConfig';
import { AVAILABILITY, CONDITIONS, SORTS, SiteFilter } from '../model/SiteFilter';
import { FormHeader, FormSelect, FormSwitch } from './FormControls';
import { ActionLink } from './PageControls';

function choices(items: string[]): string[] {
  return Array.from(new Set(items.filter(value => !!value))).sort((a, b) => a.toLowerCase().localeCompare(b.toLowerCase()));
}

@Component
export struct SiteFilterSheet {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  initial: SiteFilter = new SiteFilter();
  sites: SiteInfo[] = [];
  configs: SiteConfig[] = [];
  close: () => void = () => {};
  apply: (value: SiteFilter, clearQuery: boolean) => void = () => {};
  @State draft: SiteFilter = new SiteFilter();
  private tags: string[] = [];
  private types: string[] = [];
  private structures: string[] = [];
  private usernames: string[] = [];
  private emails: string[] = [];
  private reset: boolean = false;

  aboutToAppear(): void {
    this.draft = this.initial.copy();
    const tags: string[] = [];
    this.sites.forEach(s => s.tags.forEach(t => tags.push(t)));
    this.tags = choices(tags);
    this.types = choices(this.configs.map(c => c.type));
    this.structures = choices(this.configs.map(c => c.structure));
    this.usernames = ['不限'].concat(choices(this.sites.map(s => s.username.trim().toLowerCase())));
    this.emails = ['不限'].concat(choices(this.sites.map(s => s.email.trim().toLowerCase())));
  }

  private toggle(items: string[], value: string): string[] {
    return items.includes(value) ? items.filter(t => t !== value) : items.concat([value]);
  }

  @Builder
  private multiple(title: string, options: string[], selected: string[], change: (value: string[]) => void) {
    if (options.length) {
      Text(title).fontSize(14).fontWeight(FontWeight.Medium).fontColor(AppTheme.currentTextPrimary)
      Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
        ForEach(options, (value: string) => {
          ActionLink({ label: value, inline: true, selected: selected.includes(value), action: () => change(this.toggle(selected, value)) })
        }, (value: string) => value + String(selected.includes(value)))
      }
    }
  }

  build() {
    Column({ space: 14 }) {
      FormHeader({ title: '筛选与排序', close: this.close })
      Scroll() {
        Column({ space: 14 }) {
          Row({ space: 8 }) {
            ForEach(AVAILABILITY, (name: string, i: number) => {
              ActionLink({ label: name, inline: true, selected: this.draft.availability === i, action: () => this.draft.availability = i })
            }, (name: string) => name)
          }
          FormSelect({ label: '筛选条件', values: CONDITIONS, selectedIndex: this.draft.condition, change: v => this.draft.condition = v })
          FormSelect({ label: '排序方式', values: SORTS, selectedIndex: this.draft.sort, change: v => {
            this.draft.sort = v;
            this.draft.ascending = v === 0 || v === 18;
          } })
          FormSwitch({ label: '升序排列（有通知的站点优先）', checked: this.draft.ascending, change: v => this.draft.ascending = v })
          this.multiple('站点类型', this.types, this.draft.types, values => this.draft.types = values)
          this.multiple('站点架构', this.structures, this.draft.structures, values => this.draft.structures = values)
          this.multiple('标签', this.tags, this.draft.tags, values => this.draft.tags = values)
          FormSelect({ label: '用户名', values: this.usernames, selectedIndex: Math.max(0, this.usernames.indexOf(this.draft.username)),
            change: i => this.draft.username = i ? this.usernames[i] : '' })
          FormSelect({ label: '邮箱', values: this.emails, selectedIndex: Math.max(0, this.emails.indexOf(this.draft.email)),
            change: i => this.draft.email = i ? this.emails[i] : '' })
        }.width('100%').alignItems(HorizontalAlign.Start).padding({ bottom: 8 })
      }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(158) }).width('100%').align(Alignment.Top)
      Row({ space: 12 }) {
        Button('重置').height(44).layoutWeight(1).fontColor(AppTheme.currentAccent).backgroundColor(AppTheme.accentLight)
          .onClick(() => { this.draft = new SiteFilter(); this.reset = true; })
          .type(ButtonType.Normal)
          .borderRadius(AppTheme.radiusButton)
          Button('应用筛选').height(44).layoutWeight(1).backgroundColor(AppTheme.currentAccent)
          .onClick(() => this.apply(this.draft.copy(), this.reset))
            .type(ButtonType.Normal)
            .borderRadius(AppTheme.radiusButton)
      }.width('100%')
    }.width('100%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).padding({ left: 18, right: 18, top: 8, bottom: SafeArea.bottomPadding + 12 })
  }
}
