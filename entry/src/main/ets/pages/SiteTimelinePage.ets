import { ListSource } from '../common/ListSource';
import { AccessControl } from '../common/AccessControl';
import { LengthMetrics } from '@kit.ArkUI';
import { Http, HttpError } from '../common/Http';
import { API } from '../common/Api';
import { Prefs } from '../common/Prefs';
import { AppTheme } from '../common/AppTheme';
import { SafeArea } from '../common/SafeArea';
import { SiteInfo } from '../model/Models';
import { SiteConfig } from '../model/SiteConfig';
import { TimelineRow, TIMELINE_FIELDS, TIMELINE_INVITES, TIMELINE_OWNERS } from '../model/SiteTimeline';
import { ActionLink, PageBar, RetryPanel, TabStrip } from '../components/PageControls';
import { FormHeader, FormSelect, FormSwitch } from '../components/FormControls';
import { EmptyView, formatCompactBytes, LoadingView } from '../components/Widgets';
import { ListRefresh, ListSwipeAction, performSwipeAction } from '../components/ListInteractions';

type JsonMap = Record<string, Object>;

@Entry
@Component
struct SiteTimelinePage {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  @State loading: boolean = true;
  @State error: string = '';
  @State owner: number = 0;
  @State invite: number = 0;
  @State byInvite: boolean = false;
  @State ascending: boolean = true;
  @State duration: boolean = false;
  @State fields: string[] = TIMELINE_FIELDS.slice();
  @State query: string = '';
  @State count: number = 0;
  private source: ListSource<TimelineRow> = new ListSource<TimelineRow>();
  @State settings: boolean = false;
  @State selection: TimelineRow | null = null;
  private scroller: ListScroller = new ListScroller();
  @State privacy: boolean = false;
  private rows: TimelineRow[] = [];
  private revision: number = 0;

  aboutToAppear(): void {
    if (!AccessControl.enterPage(this.getUIContext())) return;
    this.load();
  }

  aboutToDisappear(): void {
    this.revision++;
  }

  private async load(): Promise<void> {
    const serial = ++this.revision;
    this.loading = true;
    this.error = '';
    try {
      const opts = await Prefs.getJson<JsonMap>('site_timeline');
      this.privacy = await Prefs.getString('privacy_mode') === 'true';
      if (opts) {
        this.duration = opts['duration'] === true;
        if (Array.isArray(opts['fields'])) this.fields = (opts['fields'] as string[]).filter(f => TIMELINE_FIELDS.includes(f));
      }
      const data = await Promise.all([Http.get<JsonMap[]>(API.WEBSITE_LIST), Http.get<JsonMap[]>(API.MYSITE_LIST)]);
      if (serial !== this.revision) return;
      if (!Array.isArray(data[0]) || !Array.isArray(data[1])) throw new Error('站点列表格式错误');
      const accounts = new Map<string, SiteInfo[]>();
      for (const site of data[1].map(SiteInfo.fromJson)) {
        const key = site.site.trim().toLowerCase();
        accounts.set(key, (accounts.get(key) ?? []).concat(site));
      }
      this.rows = [];
      for (const config of data[0].map(item => new SiteConfig(item))) {
        const key = config.name.trim().toLowerCase();
        const sites = accounts.get(key);
        if (sites?.length) {
          for (const site of sites) this.rows.push(new TimelineRow(config.name, config.nickname, config.urls, site));
          accounts.delete(key);
        } else {
          this.rows.push(new TimelineRow(config.name, config.nickname, config.urls));
        }
      }
      accounts.forEach(sites => sites.forEach(site => this.rows.push(new TimelineRow(site.site, site.nickname, [], site))));
      this.filter();
    } catch (e) {
      if (serial === this.revision) this.error = e instanceof HttpError ? e.detail : '时间轴加载失败';
    } finally {
      if (serial === this.revision) this.loading = false;
    }
  }

  private filter(): void {
    const rows = TimelineRow.filter(this.rows, this.owner, this.invite, this.byInvite, this.ascending, this.query);
    if (this.count && !this.loading) this.scroller.scrollEdge(Edge.Top);
    this.source.replace(rows);
    this.count = rows.length;
  }

  private save(): void {
    this.filter();
    Prefs.setJson('site_timeline', { 'duration': this.duration, 'fields': this.fields } as JsonMap)
      .catch(() => this.getUIContext().getPromptAction().showToast({ message: '显示选项保存失败' }));
  }

  private openTimeline(row: TimelineRow): void {
    if (row.urls.length === 1) this.open(row, row.urls[0]);
    else this.selection = row;
  }

  @Builder
  private timelineSwipeStart(row: TimelineRow) {
    ListSwipeAction('打开', false, !row.urls.length,
      () => performSwipeAction(this.scroller, () => this.openTimeline(row)))
  }

  @Builder
  private timelineSwipeEnd(row: TimelineRow) {
    ListSwipeAction('详情', false, false,
      () => performSwipeAction(this.scroller, () => this.selection = row))
  }

  private open(row: TimelineRow, address: string): void {
    this.selection = null;
    this.getUIContext().getRouter().pushUrl({ url: 'pages/SiteBrowserPage',
      params: { 'url': address, 'name': row.title, 'siteId': row.site?.site ?? '',
        'cookie': row.site?.cookie ?? '', 'localStorage': row.site?.localStorage ?? '',
        'userAgent': row.site?.userAgent ?? '' } as JsonMap });
  }

  private meta(row: TimelineRow): string[] {
    const fields: string[] = [];
    if (!row.site) return fields;
    const values = [this.duration ? row.date() : row.duration(), formatCompactBytes(row.site.upload),
      formatCompactBytes(row.site.download), String(row.invites), row.site.username, row.site.email, row.site.userId];
    TIMELINE_FIELDS.forEach((label, index) => {
      if (!this.fields.includes(label) || !values[index] || (index >= 4 && this.privacy)) return;
      fields.push((index === 0 && this.duration ? '注册日期' : label) + ' ' + values[index]);
    });
    return fields;
  }

  @Builder
  private options() {
    Column({ space: 12 }) {
      FormHeader({ title: this.selection ? '选择站点地址' : '时间轴设置', actionLabel: '完成',
        close: () => { this.settings = false; this.selection = null; } })
      Scroll() {
        Column({ space: 12 }) {
          if (this.selection) {
            ForEach(this.selection.urls, (address: string) => {
              Text(address).width('100%').padding(14).fontSize(14).fontColor(AppTheme.currentAccent)
                .onClick(() => { if (this.selection) this.open(this.selection, address); })
            }, (address: string) => address)
          } else {
            FormSelect({ label: '邀请筛选', values: TIMELINE_INVITES, selectedIndex: this.invite,
              change: index => { this.invite = index; this.filter(); } })
            FormSwitch({ label: '标题显示注册时长', checked: this.duration, change: v => { this.duration = v; this.save(); } })
            Divider().color(AppTheme.currentBorder)
            Text(this.privacy ? '隐私模式下隐藏账号字段' : '显示字段').fontSize(13).fontColor(AppTheme.currentTextMuted)
            ForEach(TIMELINE_FIELDS, (field: string, i: number) => {
              FormSwitch({ label: i === 0 && this.duration ? '注册日期' : field, checked: this.fields.includes(field),
                change: on => {
                  const rest = this.fields.filter(v => v !== field);
                  this.fields = on ? rest.concat(field) : rest;
                  this.save();
                } })
            }, (field: string) => field)
          }
        }.width('100%')
      }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(104) }).align(Alignment.Top)
    }.constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).width('100%').padding({ left: 18, right: 18, top: 8, bottom: SafeArea.bottomPadding + 12 })
  }

  @Builder
  private item(row: TimelineRow) {
    Row({ space: 10 }) {
      Column({ space: 4 }) {
        Column().width(10).height(10).borderRadius(5).backgroundColor(row.group === 0 ? AppTheme.currentAccent : AppTheme.textDisabled)
        Divider().vertical(true).color(AppTheme.currentBorder).height(50)
      }.padding({ top: 12 })
      Column({ space: 8 }) {
        Row({ space: 8 }) {
          Text(this.privacy && row.site ? '站点 ' + row.site.id : row.title).fontSize(16).fontWeight(FontWeight.Bold)
            .fontColor(AppTheme.currentTextPrimary).layoutWeight(1).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(!row.site ? '未拥有' : this.duration ? row.duration() : row.date()).fontSize(13)
            .fontColor(row.group ? AppTheme.currentTextMuted : AppTheme.currentAccent)
        }.width('100%')
        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(10), cross: LengthMetrics.vp(6) } }) {
          if (row.group === 1) {
            Text('已停用').fontSize(13).fontColor(AppTheme.warning)
          }
          ForEach(this.meta(row), (value: string) => {
            Text(value).fontSize(13).fontColor(AppTheme.currentTextSecondary).copyOption(CopyOptions.LocalDevice)
          }, (value: string) => value)
        }.width('100%')
        if (row.urls.length) {
          ActionLink({ label: row.urls.length > 1 ? '选择地址' : '打开站点', action: () => {
            if (row.urls.length > 1) this.selection = row;
            else this.open(row, row.urls[0]);
          } })
        }
      }.padding(14).layoutWeight(1).alignItems(HorizontalAlign.Start).backgroundColor(AppTheme.currentCardBackground)
      .borderRadius(AppTheme.radiusCard)
    }.width('100%').alignItems(VerticalAlign.Top)
  }

  build() {
    Column() {
      PageBar({ title: '站点时间轴', actionLabel: '刷新', busy: this.loading, action: () => this.load() })
      if (this.loading) {
        LoadingView()
      } else if (this.error) {
        RetryPanel({ message: this.error, retry: () => this.load() })
      } else {
        TabStrip({ labels: TIMELINE_OWNERS, active: this.owner, select: i => { this.owner = i; this.filter(); } })
        TextInput({ text: this.query, placeholder: '搜索站点、用户名、邮箱或 UID' }).height(40).width('92%')
          .fontSize(14).fontColor(AppTheme.currentTextPrimary).backgroundColor(AppTheme.currentCardBackground)
          .onChange(v => { this.query = v; this.filter(); })
        Row({ space: 6 }) {
          Text(`${this.count} 项`).fontSize(13).layoutWeight(1).fontColor(AppTheme.currentTextSecondary)
          ActionLink({ label: this.byInvite ? '邀请数' : '注册时间', grow: true, action: () => { this.byInvite = !this.byInvite; this.filter(); } }).layoutWeight(1).width('100%')
          ActionLink({ label: this.ascending ? '升序' : '降序', grow: true, action: () => { this.ascending = !this.ascending; this.filter(); } }).layoutWeight(1).width('100%')
          ActionLink({ label: this.invite ? TIMELINE_INVITES[this.invite] : '设置', grow: true, action: () => this.settings = true }).layoutWeight(1).width('100%')
        }.width('100%').padding({ left: 14, right: 14, top: 10, bottom: 10 })
        if (this.count) {
          ListRefresh({ refresh: () => this.load() }) {
          List({ space: 10, scroller: this.scroller }) {
            LazyForEach(this.source, (entry: TimelineRow) => {
              ListItem() { this.item(entry) }.swipeAction({ start: this.timelineSwipeStart(entry), end: this.timelineSwipeEnd(entry), edgeEffect: SwipeEdgeEffect.Spring })
            }, (row: TimelineRow, i: number) => `${this.source.version}:${i}:${row.site?.id ?? 0}`)
          }.height('100%').width('100%').padding({ left: 16, right: 16, bottom: SafeArea.bottomPadding + 12 })
          }
        } else {
          ListRefresh({ refresh: () => this.load() }) { EmptyView('没有符合条件的站点') }
        }
      }
    }.width('100%').height('100%').backgroundColor(AppTheme.currentBackground)
    .bindSheet(this.settings || this.selection !== null, this.options(), { radius: AppTheme.sheetRadius,
      height: SheetSize.FIT_CONTENT, showClose: false, backgroundColor: AppTheme.currentCardBackground,
      onDisappear: () => { this.settings = false; this.selection = null; }
    })
  }
}
