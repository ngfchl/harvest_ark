import { AccessControl } from '../common/AccessControl';
import { AppTheme } from '../common/AppTheme';
import { LengthMetrics } from '@kit.ArkUI';
import { SafeArea } from '../common/SafeArea';
import { Http, HttpError } from '../common/Http';
import { RssService } from '../common/RssService';
import { RSS_LABELS, RSS_STATES, RssEntry, RssKind, RssRunResult, RssRunSummary, TAG_LABELS } from '../model/Rss';
import { redactLog } from '../model/Redaction';
import { API } from '../common/Api';
import { Downloader, SiteInfo } from '../model/Models';
import { searchRows } from '../model/SearchModels';
import { FormHeader } from '../components/FormControls';
import { PageBar, ActionLink, TabStrip, RetryPanel, confirmAction } from '../components/PageControls';
import { RssEditor } from '../components/RssEditor';
import { EmptyView, LoadingView, formatSize } from '../components/Widgets';
import { ListRefresh, ListSwipeAction, performSwipeAction } from '../components/ListInteractions';

@Entry
@Component
struct RssPage {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  @State kind: RssKind = RssKind.Subscription;
  @State rows: RssEntry[] = [];
  @State loading: boolean = false;
  @State busy: boolean = false;
  @State error: string = '';
  @State query: string = '';
  @State sheet: boolean = false;
  @State editing: boolean = false;
  private listScroller: ListScroller = new ListScroller();
  @State results: RssEntry[] = [];
  @State runResults: RssRunResult[] = [];
  @State runSummary: RssRunSummary = new RssRunSummary([]);
  @State runMode: boolean = false;
  @State historyDetail: boolean = false;
  @State detailItem: RssEntry = new RssEntry();
  @State historyFilter: number = 0;
  @State subscriptions: RssEntry[] = [];
  @State plans: RssEntry[] = [];
  @State feeds: RssEntry[] = [];
  @State downloaders: Downloader[] = [];
  @State sites: SiteInfo[] = [];
  @State resultTitle: string = '';
  private selected: RssEntry = new RssEntry();
  private revision: number = 0;
  private relationRevision: number = 0;
  @State version: number = 0;

  private alive: boolean = true;
  private leave: () => void = () => {
    this.alive = false;
    this.revision++;
    this.relationRevision++;
    this.sheet = false;
    this.rows = [];
    this.plans = [];
    this.feeds = [];
    this.subscriptions = [];
    this.downloaders = [];
    this.sites = [];
    this.results = [];
    this.runResults = [];
  };

  aboutToAppear(): void {
    if (!AccessControl.enterPage(this.getUIContext())) return;
    Http.addSessionCleanup(this.leave);
    this.load();
  }

  aboutToDisappear(): void {
    this.alive = false;
    this.revision++;
    this.relationRevision++;
    Http.removeSessionCleanup(this.leave);
  }

  private async loadRelations(kind: RssKind): Promise<void> {
    const revision = ++this.relationRevision;
    try {
      if (kind === RssKind.Subscription) {
        const plans = await RssService.list(RssKind.Plan);
        if (revision === this.relationRevision) this.plans = plans;
      } else if (kind === RssKind.Feed) {
        const raw = await Http.get<Object>(API.MYSITE_LIST, { 'cached': 'true' });
        if (revision === this.relationRevision) this.sites = searchRows(raw).map(SiteInfo.fromJson);
      } else if (kind === RssKind.Plan || kind === RssKind.History) {
        const feeds = RssService.list(RssKind.Feed).then(rows => {
          if (revision === this.relationRevision) this.feeds = rows;
        }).catch(() => {});
        const related = kind === RssKind.Plan ? Http.get<Object>(API.DOWNLOADER_LIST).then(raw => {
          if (revision === this.relationRevision) this.downloaders = searchRows(raw).map(Downloader.fromJson);
        }) : RssService.list(RssKind.Subscription).then(rows => {
          if (revision === this.relationRevision) this.subscriptions = rows;
        });
        await Promise.all([feeds, related.catch(() => {})]);
      }
      if (revision === this.relationRevision) this.version++;
    } catch {
      // 旧服务可能没有关联查询，列表仍可浏览并使用带类型的编号。
    }
  }

  private async load(): Promise<void> {
    if (!this.alive) return;
    const serial = ++this.revision;
    this.loadRelations(this.kind);
    this.loading = true;
    this.error = '';
    try {
      const rows = await RssService.list(this.kind);
      if (serial !== this.revision) return;
      this.rows = rows;
      if (this.sheet && this.historyDetail && this.kind === RssKind.History) {
        const current = rows.find(item => item.id === this.detailItem.id);
        if (current) this.detailItem = current;
        else this.sheet = false;
      }
      this.version++;
    } catch (e) {
      if (serial === this.revision) this.error = e instanceof HttpError ? e.detail : '订阅列表加载失败';
    } finally {
      if (serial === this.revision) this.loading = false;
    }
  }

  private changeTab(index: number): void {
    if (this.busy || this.kind === index) return;
    this.rows = [];
    this.query = '';
    this.kind = index;
    this.load();
  }

  @Builder
  private rssSwipeStart(item: RssEntry) {
    ListSwipeAction(this.kind === RssKind.History ? '详情' : '编辑', false, this.busy,
      () => performSwipeAction(this.listScroller, () => this.kind === RssKind.History ? this.openHistoryDetail(item) : this.edit(item)))
  }

  @Builder
  private rssSwipeEnd(item: RssEntry) {
    ListSwipeAction('删除', true, this.busy || item.id <= 0,
      () => performSwipeAction(this.listScroller, () => this.remove(item)))
  }

  private edit(item: RssEntry = new RssEntry()): void {
    this.selected = item;
    this.editing = true;
    this.sheet = true;
  }

  private showResults(title: string, data: RssEntry[]): void {
    if (!this.alive) return;
    this.editing = false;
    this.runMode = false;
    this.historyDetail = false;
    this.resultTitle = `${title} · ${data.length} 条`;
    this.results = data;
    this.sheet = true;
  }

  private showRunResults(title: string, data: RssRunResult[]): void {
    if (!this.alive) return;
    this.editing = false;
    this.historyDetail = false;
    this.runMode = true;
    this.runResults = data;
    this.runSummary = new RssRunSummary(data);
    this.resultTitle = title;
    this.sheet = true;
  }

  private openHistoryDetail(item: RssEntry): void {
    if (!this.alive) return;
    this.editing = false;
    this.runMode = false;
    this.historyDetail = true;
    this.detailItem = item;
    this.resultTitle = item.title || '历史详情';
    this.sheet = true;
  }

  private async perform(action: () => Promise<string>, refresh: boolean = true): Promise<void> {
    if (this.busy || this.loading || !this.alive) return;
    this.busy = true;
    try {
      const msg = await action();
      if (!this.alive) return;
      if (msg) this.getUIContext().getPromptAction().showToast({ message: msg });
      if (refresh) await this.load();
    } catch (e) {
      if (this.alive) this.getUIContext().getPromptAction().showToast({
        message: e instanceof HttpError ? redactLog(e.detail) : '操作失败，请重试' });
    } finally {
      if (this.alive) this.busy = false;
    }
  }

  private async remove(item?: RssEntry): Promise<void> {
    if ((!item && this.kind !== RssKind.History) || (item && item.id <= 0)) return;
    if (!await confirmAction(this.getUIContext(), item ? '确认删除' : '清空订阅历史',
      item ? `确定删除「${item.name || item.title}」？` : '全部历史记录将被删除，无法恢复。', true)) return;
    this.perform(async () => {
      await Http.delete<Object>(RssService.path(this.kind, item?.id ?? 0));
      return '已删除';
    });
  }

  private async run(item?: RssEntry): Promise<void> {
    if (item && item.id <= 0) return;
    if (!await confirmAction(this.getUIContext(), item ? '执行订阅' : '执行全部订阅',
      `执行${item ? '「' + item.name + '」' : '全部启用的订阅'}，匹配的资源可能会自动推送至下载器。`)) return;
    this.perform(async () => {
      try {
        this.showRunResults('执行结果', await RssService.run(item?.id ?? 0));
      } catch (error) {
        const failed = new RssRunResult();
        failed.name = item?.name ?? '全部订阅';
        failed.failed = true;
        failed.message = error instanceof HttpError ? redactLog(error.detail) : '执行失败，请稍后重试';
        this.showRunResults('执行结果', [failed]);
      }
      return '';
    });
  }

  private async push(item: RssEntry): Promise<void> {
    if (item.id <= 0 || this.busy) return;
    if (!await confirmAction(this.getUIContext(), '推送至下载器', item.title)) return;
    this.perform(async () => {
      const result = await RssService.pushHistory(item.id);
      if (result.state === 1) return '推送成功';
      return result.message || '未确认推送，请核对历史记录';
    });
  }

  private async importTags(): Promise<void> {
    if (!await confirmAction(this.getUIContext(), '导入默认标签', '将新增缺少的标签并更新匹配的标签。')) return;
    this.perform(async () => {
      const data = await Http.get<Record<string, Object>>(RssService.path(RssKind.Tag) + '/import');
      return `新增 ${data?.['created'] ?? 0} 个，更新 ${data?.['updated'] ?? 0} 个`;
    });
  }

  private planName(id: number): string {
    if (!id) return '未关联方案';
    return this.plans.find(plan => plan.id === id)?.name ?? `方案 #${id}`;
  }

  private feedName(id: number): string {
    if (!id) return '未关联源';
    return this.feeds.find(feed => feed.id === id)?.name ?? `源 #${id}`;
  }

  private details(item: RssEntry): string {
    if (this.kind === RssKind.Feed) {
      const host = item.url.split('/')[2]?.split('@').pop() ?? '';
      const site = this.sites.find(candidate => candidate.id === item.siteId);
      return `${host} · 排序 ${item.sort}` + (item.siteId ? ` · ${site?.nickname || site?.name || site?.site || '#' + item.siteId}` : '');
    }
    if (this.kind === RssKind.Tag) return TAG_LABELS[item.category] || item.category || '未分类';
    if (this.kind === RssKind.Plan) {
      const downloader = this.downloaders.find(candidate => Number(candidate.id) === item.downloaderId);
      const feeds = item.feedIds.map(id => this.feedName(id)).join('、');
      const downloaderName = item.downloaderId ? (downloader?.name || '下载器 #' + item.downloaderId) : '未配置下载器';
      return `${downloaderName} · ${feeds || '未关联源'} · ${item.minSize}–${item.maxSize} MB`;
    }
    if (this.kind === RssKind.History) {
      const subscription = item.subscriptionName || this.subscriptions.find(row => row.id === item.subscriptionId)?.name ||
        (item.subscriptionId ? '订阅 #' + item.subscriptionId : '');
      const feed = item.feedName || (item.feedId ? this.feedName(item.feedId) : '');
      return [subscription, feed, item.time].filter(value => !!value).join(' · ');
    }
    return [this.planName(item.planId), item.keyword, item.season, item.years].filter(value => !!value).join(' · ');
  }

  private filtered(): RssEntry[] {
    const word = this.query.trim().toLowerCase();
    return this.rows.filter(row => (!word || [row.name, row.title, row.message, this.details(row)].join(' ')
      .toLowerCase().includes(word)) && (this.kind !== RssKind.History || !this.historyFilter || row.state === this.historyFilter));
  }

  @Builder
  private panel() {
    if (this.editing) {
      RssEditor({ kind: this.kind, initial: this.selected, close: () => this.sheet = false,
        saved: () => { this.sheet = false; this.load(); } })
    } else {
      Column({ space: 12 }) {
        FormHeader({ title: this.resultTitle, actionLabel: '关闭', close: () => this.sheet = false })
        if (this.runMode) {
          this.runResultPanel()
        } else if (this.historyDetail) {
          this.historyDetailPanel()
        } else if (!this.results.length) {
          Text('暂无匹配条目').fontSize(14).fontColor(AppTheme.currentTextMuted).padding(18)
        } else {
          List({ space: 12 }) {
            ForEach(this.results, (item: RssEntry) => {
              ListItem() {
                Column({ space: 8 }) {
                  Text(item.title || item.name || '无标题').fontColor(AppTheme.currentTextPrimary)
                    .fontSize(15).copyOption(CopyOptions.LocalDevice)
                  Text([item.feedName || (item.feedId ? this.feedName(item.feedId) : ''),
                    item.size ? formatSize(item.size) : '', item.time, item.message].filter(value => !!value).join(' · '))
                    .fontSize(13).fontColor(AppTheme.currentTextSecondary).maxLines(5)
                  Divider().color(AppTheme.currentBorder)
                }.width('100%').alignItems(HorizontalAlign.Start)
              }
            }, (item: RssEntry, index: number) => `${item.id}-${index}`)
          }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(205) })
        }
      }.width('100%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).padding({ left: 18, right: 18, top: 8, bottom: SafeArea.bottomPadding })
      .backgroundColor(AppTheme.currentCardBackground)
    }
  }

  @Builder
  private runResultPanel() {
    Column({ space: 10 }) {
      Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
        Text(`共 ${this.runSummary.total}`).fontSize(13).fontColor(AppTheme.currentTextPrimary).padding(8)
          .backgroundColor(AppTheme.currentSurface).borderRadius(8)
        Text(`推送 ${this.runSummary.pushed}`).fontSize(13).fontColor(AppTheme.success).padding(8)
          .backgroundColor(AppTheme.successLight).borderRadius(8)
        Text(`失败 ${this.runSummary.failed}`).fontSize(13).fontColor(AppTheme.danger).padding(8)
          .backgroundColor(AppTheme.dangerLight).borderRadius(8)
        Text(`未推送 ${this.runSummary.pending}`).fontSize(13).fontColor(AppTheme.currentTextSecondary).padding(8)
          .backgroundColor(AppTheme.currentSurface).borderRadius(8)
        Text(`跳过 ${this.runSummary.skipped}`).fontSize(13).fontColor(AppTheme.currentTextSecondary).padding(8)
          .backgroundColor(AppTheme.currentSurface).borderRadius(8)
      }.width('100%')
      if (!this.runResults.length) {
        Text('没有启用或可执行的订阅').fontSize(14).fontColor(AppTheme.currentTextMuted).padding(18)
      } else {
        List({ space: 12 }) {
          ForEach(this.runResults, (item: RssRunResult, index: number) => {
            ListItem() {
              Column({ space: 6 }) {
                Text(item.name || `订阅 #${item.subscriptionId}`).fontSize(15).fontWeight(FontWeight.Medium)
                  .fontColor(AppTheme.currentTextPrimary)
                Text(item.statusLabel)
                  .fontSize(13).fontColor(item.failed ? AppTheme.danger : item.state === 1 ? AppTheme.success : AppTheme.currentTextSecondary)
                if (item.title) Text(item.title).fontSize(14).fontColor(AppTheme.currentTextPrimary)
                if (item.message) Text(item.message).fontSize(13).fontColor(item.failed ? AppTheme.danger : AppTheme.currentTextSecondary)
                  .copyOption(CopyOptions.LocalDevice)
                Divider().color(AppTheme.currentBorder)
              }.width('100%').alignItems(HorizontalAlign.Start)
            }
          }, (item: RssRunResult, index: number) => `${item.subscriptionId}-${index}`)
        }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(224) })
      }
    }.width('100%')
  }

  @Builder
  private historyDetailPanel() {
    Scroll() {
      Column({ space: 12 }) {
        Text(this.detailItem.statusLabel)
          .fontSize(14).fontColor(this.detailItem.failed ? AppTheme.danger : this.detailItem.state === 1 ? AppTheme.success : AppTheme.currentTextSecondary)
        Text(this.detailItem.title || '无标题').fontSize(17).fontWeight(FontWeight.Medium).fontColor(AppTheme.currentTextPrimary)
          .copyOption(CopyOptions.LocalDevice)
        Text(this.details(this.detailItem)).fontSize(13).fontColor(AppTheme.currentTextSecondary)
        if (this.detailItem.message) {
          Text(this.detailItem.message).fontSize(14).fontColor(AppTheme.currentTextPrimary).copyOption(CopyOptions.LocalDevice)
        }
        if (this.detailItem.torrentUrl || this.detailItem.link) {
          Text(redactLog(this.detailItem.torrentUrl || this.detailItem.link)).fontSize(13).fontColor(AppTheme.currentTextSecondary)
            .copyOption(CopyOptions.LocalDevice)
        }
        Text(`订阅 ID ${this.detailItem.subscriptionId} · 源 ID ${this.detailItem.feedId} · 记录 ID ${this.detailItem.id}`)
          .fontSize(12).fontColor(AppTheme.currentTextMuted)
        ActionLink({ label: this.detailItem.state === 1 ? '重新推送' : '推送', disabled: this.busy || !this.detailItem.id, action: () => this.push(this.detailItem) })
      }.width('100%').alignItems(HorizontalAlign.Start)
    }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(110) }).width('100%').align(Alignment.TopStart)
  }

  @Builder
  private card(item: RssEntry) {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text(item.name || item.title).fontSize(16).fontWeight(FontWeight.Medium).layoutWeight(1)
          .fontColor(AppTheme.currentTextPrimary).maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.kind === RssKind.History) {
          Text(item.statusLabel).fontSize(13)
            .fontColor(item.failed ? AppTheme.danger : item.state === 1 ? AppTheme.success : AppTheme.currentTextMuted)
        } else {
          Text(item.enabled ? '启用中' : '已停用').fontSize(13)
            .fontColor(item.enabled ? AppTheme.currentAccent : AppTheme.currentTextMuted)
        }
      }.width('100%')
      Text(this.details(item)).fontSize(13).fontColor(AppTheme.currentTextSecondary)
      if (item.message) {
        Text(item.message).fontSize(13).fontColor(item.failed ? AppTheme.danger : AppTheme.currentTextMuted)
      }
      Scroll() {
        Row({ space: 8 }) {
          if (this.kind !== RssKind.History) {
            ActionLink({ label: '编辑', inline: true, action: () => this.edit(item) })
            ActionLink({ label: item.enabled ? '停用' : '启用', inline: true, action: () => this.perform(async () => {
              const copy = item.copy(this.kind);
              copy.enabled = !copy.enabled;
              await RssService.save(this.kind, copy);
              return copy.enabled ? '已启用' : '已停用';
            }) })
          }
          if (this.kind === RssKind.Feed || this.kind === RssKind.Subscription) {
            ActionLink({ label: '预览', inline: true, action: () => this.perform(async () => {
              this.showResults(item.name, await RssService.preview(this.kind, item.id));
              return '';
            }, false) })
            if (this.kind === RssKind.Feed) {
              ActionLink({ label: '刷新源', inline: true, action: () => this.perform(async () => {
                const data = await Http.post<Record<string, Object>>(RssService.path(this.kind, item.id) + '/refresh');
                return `已获取 ${data?.['item_count'] ?? 0} 条`;
              }) })
            } else {
              ActionLink({ label: '执行', inline: true, action: () => this.run(item) })
            }
          } else if (this.kind === RssKind.History) {
            ActionLink({ label: '详情', inline: true, action: () => this.openHistoryDetail(item) })
            ActionLink({ label: item.state === 1 ? '重新推送' : '推送', inline: true, disabled: !item.id, action: () => this.push(item) })
          }
          ActionLink({ label: '删除', danger: true, inline: true, action: () => this.remove(item) })
        }
      }.width('100%').scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).align(Alignment.Start)
    }.width('100%').alignItems(HorizontalAlign.Start).padding(AppTheme.spaceInner)
    .backgroundColor(AppTheme.currentCardBackground).borderRadius(AppTheme.radiusCard)
    .border({ width: 0.5, color: AppTheme.currentBorder }).enabled(!this.busy)
  }

  build() {
    Column() {
      PageBar({ title: 'RSS 订阅', actionLabel: '刷新', busy: this.busy || this.loading, action: () => this.load() })
      TabStrip({ labels: ['订阅', '源', '标签', '方案', '历史'], active: this.kind, select: index => this.changeTab(index) })
      Row({ space: 8 }) {
        Text(`${RSS_LABELS[this.kind]} · ${this.rows.length}`).fontSize(14)
          .fontColor(AppTheme.currentTextSecondary).layoutWeight(1)
        if (this.kind === RssKind.Subscription && this.rows.length) {
          ActionLink({ label: '执行全部', inline: true, action: () => this.run() })
        } else if (this.kind === RssKind.Tag) {
          ActionLink({ label: '导入默认', inline: true, action: () => this.importTags() })
        } else if (this.kind === RssKind.History && this.rows.length) {
          ActionLink({ label: '清空历史', danger: true, inline: true, action: () => this.remove() })
        }
        if (this.kind !== RssKind.History) {
          ActionLink({ label: '新增', selected: true, inline: true, action: () => this.edit() })
        }
      }.width('100%').padding({ left: 16, right: 16, bottom: 10 }).enabled(!this.busy && !this.loading)
      if (this.loading) {
        LoadingView()
      } else if (this.error) {
        RetryPanel({ message: this.error, retry: () => this.load() })
      } else if (this.rows.length) {
        TextInput({ text: this.query, placeholder: '筛选名称、关键词或内容' }).height(42).width('92%')
          .fontSize(14).fontColor(AppTheme.currentTextPrimary).backgroundColor(AppTheme.currentCardBackground)
          .onChange(v => this.query = v)
        if (this.kind === RssKind.History) {
          TabStrip({ labels: RSS_STATES, active: this.historyFilter, select: index => this.historyFilter = index })
            .margin({ top: 10 })
        }
        if (!this.filtered().length) {
          EmptyView('没有匹配的记录')
        } else {
          ListRefresh({ refresh: () => this.load() }) {
          List({ space: 10, scroller: this.listScroller }) {
            ForEach(this.filtered(), (item: RssEntry) => {
              ListItem() { this.card(item) }.swipeAction({ start: this.rssSwipeStart(item), end: this.rssSwipeEnd(item), edgeEffect: SwipeEdgeEffect.Spring })
            }, (item: RssEntry, index: number) => `${this.kind}-${this.version}-${item.id}-${index}`)
          }.width('100%').height('100%').padding({ left: 14, right: 14, top: 10, bottom: SafeArea.bottomPadding + 12 })
          }
        }
      } else {
        ListRefresh({ refresh: () => this.load() }) {
          EmptyView('暂无' + RSS_LABELS[this.kind])
        }
        if (this.kind === RssKind.Subscription) {
          Text('先添加 RSS 源和订阅方案，再创建订阅。').fontSize(14).fontColor(AppTheme.currentTextMuted)
          Button('管理 RSS 源').margin({ top: 14 }).backgroundColor(AppTheme.currentAccent)
            .onClick(() => this.changeTab(RssKind.Feed))
            .type(ButtonType.Normal)
            .borderRadius(AppTheme.radiusButton)
        }
      }
    }.width('100%').height('100%').backgroundColor(AppTheme.currentBackground)
    .bindSheet(this.sheet, this.panel(), { radius: AppTheme.sheetRadius, height: SheetSize.FIT_CONTENT, showClose: false, backgroundColor: AppTheme.currentCardBackground,
      onDisappear: () => this.sheet = false })
  }
}
