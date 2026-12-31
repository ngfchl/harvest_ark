import { API } from '../common/Api';
import { AppTheme } from '../common/AppTheme';
import { Http, HttpError } from '../common/Http';
import { SafeArea } from '../common/SafeArea';
import { AppState } from '../state/AppState';
import { SiteInfo } from '../model/Models';
import { maskedName } from '../model/Dashboard';
import { searchRows } from '../model/SearchModels';
import { SITE_ACTIONS, bySiteOrder, canRunSiteAction, mismatchedRanks, moveSite, runSiteBatch, siteOrderChanged,
  siteRanks, SiteRank } from '../model/SiteBatch';
import { ActionLink, confirmAction } from './PageControls';
import { FormHeader, FormSelect } from './FormControls';

@Component
export struct SiteBatchSheet {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  all: SiteInfo[] = [];
  filtered: SiteInfo[] = [];
  sorting: boolean = false;
  close: () => void = () => {};
  refresh: (sorted: boolean) => void = () => {};
  @StorageLink('privacyMode') privacy: boolean = false;
  @State items: SiteInfo[] = [];
  @State selected: number[] = [];
  @State errors: string[] = [];
  @State message: string = '';
  @State action: number = 0;
  @State busy: boolean = false;
  @State stopping: boolean = false;
  @State completed: number = 0;
  @State total: number = 0;
  @State dirty: boolean = false;
  private original: SiteInfo[] = [];
  private ranks: SiteRank[] = [];
  private revision: number = AppState.I.sessionRevision;
  private disposed: boolean = false;

  aboutToAppear(): void {
    this.original = bySiteOrder(this.all);
    this.items = this.sorting ? this.original.slice() : this.filtered.slice();
  }

  aboutToDisappear(): void {
    this.disposed = true;
  }

  private current(): boolean {
    return !this.disposed && this.revision === AppState.I.sessionRevision && AppState.I.auth.loggedIn;
  }

  private title(site: SiteInfo): string {
    return maskedName(site.nickname || site.site || site.name, this.privacy);
  }

  private move(i: number, to: number): void {
    this.items = moveSite(this.items, i, to);
    this.dirty = this.items.some((item, n) => item.id !== this.original[n]?.id);
    this.ranks = [];
    this.message = '';
    this.errors = [];
  }

  private eligible(): SiteInfo[] {
    return this.items.filter(site => canRunSiteAction(site, this.action));
  }

  private toggle(id: number): void {
    this.selected = this.selected.includes(id) ? this.selected.filter(n => n !== id) : this.selected.concat(id);
  }

  private async fetch(): Promise<SiteInfo[]> {
    const rows = searchRows(await Http.get<Object>(API.MYSITE_LIST, { 'cached': 'false' }));
    if (!rows.length) throw new Error('未能读取站点，请刷新后核对');
    return rows.map(SiteInfo.fromJson);
  }

  private async execute(): Promise<void> {
    if (this.busy || !this.current()) return;
    this.busy = true;
    this.stopping = false;
    this.total = 0;
    this.completed = 0;
    this.errors = [];
    this.message = '';
    let submitted = false;
    try {
      const ranks = this.sorting ? (this.ranks.length ? this.ranks : siteRanks(this.items)) : [];
      const changed = this.sorting ? mismatchedRanks(ranks, this.original) : [];
      const chosen = this.sorting ? changed.map(item => item.site) : this.eligible().filter(s => this.selected.includes(s.id));
      if (!chosen.length) {
        this.message = this.sorting ? '排序未改变' : '请先选择可操作的站点';
        return;
      }
      const title = this.sorting ? '保存自定义排序' : SITE_ACTIONS[this.action];
      const summary = chosen.slice(0, 5).map(site => this.title(site)).join('、') + (chosen.length > 5 ? ' 等' : '');
      if (!await confirmAction(this.getUIContext(), title, `${summary}，共 ${chosen.length} 个站点。确认${title}？`,
        !this.sorting && this.action === 3) || !this.current()) return;
      if (this.sorting && siteOrderChanged(this.original, await this.fetch())) {
        throw new Error('服务端站点或顺序已变化，请关闭并刷新后重排');
      }
      if (!this.current()) return;
      const planned = new Map<number, number>();
      changed.forEach(rank => planned.set(rank.site.id, rank.rank));
      this.total = chosen.length;
      const report = await runSiteBatch(chosen, async (site: SiteInfo) => {
        submitted = true;
        try {
          if (this.sorting) {
            await Http.put<Object>(API.MYSITE_LIST + '/' + site.id, { 'sort_id': planned.get(site.id)! } as Record<string, Object>);
          } else if (this.action >= 2) {
            await Http.put<Object>(API.MYSITE_LIST + '/' + site.id, { 'available': this.action === 2 } as Record<string, Object>);
          } else {
            await Http.get<Object>(this.action === 1 ? API.siteSignIn(site.id) : API.siteInfo(site.id));
          }
        } catch (e) {
          throw new Error(e instanceof HttpError ? e.detail : '请求失败');
        }
      }, () => this.current() && !this.stopping, n => { if (this.current()) this.completed = n; });
      if (!this.current()) return;
      this.message = report.summary;
      this.errors = report.failed.map((id, i) =>
        this.title(chosen.find(site => site.id === id)!) + ' · ' + report.errors[i]);
      if (this.sorting) {
        const actual = await this.fetch();
        if (!this.current()) return;
        const missing = mismatchedRanks(ranks, actual);
        const ids = new Set<number>(actual.map(site => site.id));
        if (actual.length !== ranks.length || ids.size !== ranks.length || ranks.some(rank => !ids.has(rank.site.id))) {
          this.dirty = false;
          throw new Error('站点列表已变化，请关闭后重新排序');
        }
        const verified = !missing.length &&
          bySiteOrder(actual).every((site, index) => site.id === ranks[index].site.id);
        this.refresh(verified);
        submitted = false;
        if (verified) {
          this.message = '已保存并核对排序';
          this.errors = [];
          this.dirty = false;
          this.original = bySiteOrder(actual);
          this.items = this.original.slice();
          this.ranks = [];
        } else {
          this.original = bySiteOrder(actual);
          this.ranks = ranks;
          this.message = `${report.summary} · ${missing.length} 项顺序未生效`;
          if (!this.errors.length) this.errors = missing.map(rank => this.title(rank.site));
        }
      } else {
        this.selected = report.remaining(chosen);
        if (this.action >= 2) {
          const success = chosen.slice(0, report.done).filter(s => !report.failed.includes(s.id)).map(s => s.id);
          this.items = this.items.map(item => {
            if (!success.includes(item.id)) return item;
            const updated = SiteInfo.fromJson(item.toJson());
            updated.available = this.action === 2;
            return updated;
          });
        }
      }
    } catch (e) {
      if (this.current()) this.message = (submitted ? '提交后核对失败，请刷新。' : '') + (e instanceof Error ? e.message : '请求失败');
    } finally {
      if (submitted && this.revision === AppState.I.sessionRevision) this.refresh(false);
      if (this.current()) this.busy = false;
    }
  }

  build() {
    Column({ space: 10 }) {
      FormHeader({ title: this.sorting ? '手动排序' : '批量操作', actionLabel: this.busy ? '停止后续' : '关闭',
        close: () => { if (this.busy) this.stopping = true; else this.close(); } })
      if (this.sorting) {
        Text('包含全部站点。移动后保存，列表会切换为自定义升序。').fontSize(13).fontColor(AppTheme.currentTextSecondary)
      } else {
        FormSelect({ label: '对当前筛选结果执行', values: SITE_ACTIONS, selectedIndex: this.action,
          change: i => { this.action = i; this.selected = []; this.message = ''; this.errors = []; } }).enabled(!this.busy)
        Row({ space: 8 }) {
          Text(`已选 ${this.selected.length} / ${this.items.length}`).fontSize(14).layoutWeight(1).fontColor(AppTheme.currentTextPrimary)
          ActionLink({ label: '全选可操作项', grow: true, action: () => this.selected = this.eligible().map(s => s.id) }).layoutWeight(1).width('100%')
          ActionLink({ label: '清空', grow: true, action: () => this.selected = [] }).layoutWeight(1).width('100%')
        }.width('100%').enabled(!this.busy)
      }
      if (this.message || this.busy) {
        Text(this.busy ? (this.stopping ? '正在停止' : this.total === 0 ? '等待确认或核对站点' : `处理中 ${this.completed} / ${this.total}`) : this.message)
          .fontColor(AppTheme.currentTextPrimary).fontSize(14).width('100%')
      }
      if (this.errors.length) {
        Scroll() {
          Text(this.errors.join('\n')).fontColor(AppTheme.danger).fontSize(13).width('100%')
        }.width('100%').constraintSize({ maxHeight: 110 })
      }
      List({ space: 6 }) {
        ForEach(this.items, (item: SiteInfo, i: number) => {
          ListItem() {
            Row({ space: 6 }) {
              Text(String(i + 1)).fontSize(12).fontColor(AppTheme.currentTextMuted)
              Text(this.title(item)).fontSize(14).fontColor(AppTheme.currentTextPrimary).layoutWeight(1)
                .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
              if (this.sorting) {
                Button('置顶').fontSize(13).height(42).enabled(i > 0).onClick(() => this.move(i, 0))
                  .type(ButtonType.Normal)
                  .borderRadius(AppTheme.radiusButton)
                  Button('↑').height(42).width(42).enabled(i > 0).accessibilityText('上移').onClick(() => this.move(i, i - 1))
                    .type(ButtonType.Normal)
                    .borderRadius(AppTheme.radiusButton)
                  Button('↓').height(42).width(42).enabled(i + 1 < this.items.length).accessibilityText('下移').onClick(() => this.move(i, i + 1))
                    .type(ButtonType.Normal)
                    .borderRadius(AppTheme.radiusButton)
              } else if (canRunSiteAction(item, this.action)) {
                ActionLink({ label: this.selected.includes(item.id) ? '已选' : '选择', inline: true, selected: this.selected.includes(item.id),
                  action: () => this.toggle(item.id) })
              } else {
                Text('不适用').fontSize(13).fontColor(AppTheme.currentTextMuted)
              }
            }.width('100%').padding(6).borderRadius(10).backgroundColor(AppTheme.currentSurface)
          }
        }, (item: SiteInfo, index: number) => `${item.id}:${index}:${item.available}`)
      }.width('100%').constraintSize({ maxHeight: SafeArea.sheetBodyHeight(390) }).enabled(!this.busy)
      Button(this.sorting ? '保存排序' : '执行' + SITE_ACTIONS[this.action])
        .enabled(!this.busy && (this.sorting ? this.dirty : this.selected.length > 0))
        .backgroundColor(AppTheme.currentAccent).height(44).width('100%').onClick(() => this.execute())
        .type(ButtonType.Normal)
        .borderRadius(AppTheme.radiusButton)
    }.width('100%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).padding({ left: 16, right: 16, bottom: SafeArea.bottomPadding + 12 })
  }
}
