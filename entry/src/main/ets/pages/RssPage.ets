import { AccessControl } from '../common/AccessControl';
import { AppTheme } from '../common/AppTheme';
import { LengthMetrics } from '@kit.ArkUI';
import { SafeArea } from '../common/SafeArea';
import { Http, HttpError } from '../common/Http';
import { RssService } from '../common/RssService';
import { RSS_LABELS, RssEntry, RssKind, RssRunResult, RssRunSummary, TAG_LABELS } from '../model/Rss';
import { API } from '../common/Api';
import { Downloader, SiteInfo } from '../model/Models';
import { searchRows } from '../model/SearchModels';
import { FormHeader } from '../components/FormControls';
import { PageBar, ActionLink, TabStrip, RetryPanel, confirmAction } from '../components/PageControls';
import { RssEditor } from '../components/RssEditor';
import { EmptyView, LoadingView, formatSize } from '../components/Widgets';

@Entry
@Component
struct RssPage {
  @State kind: RssKind = RssKind.Subscription;
  @State rows: RssEntry[] = [];
  @State loading: boolean = false;
  @State busy: boolean = false;
  @State error: string = '';
  @State query: string = '';
  @State sheet: boolean = false;
  @State editing: boolean = false;
  @State results: RssEntry[] = [];
  @State runResults: RssRunResult[] = [];
  @State runSummary: RssRunSummary = new RssRunSummary([]);
  @State runMode: boolean = false;
  @State historyDetail: boolean = false;
  @State detailItem: RssEntry = new RssEntry();
  @State historyFilter: number = 0;
  @State plans: RssEntry[] = [];
  @State feeds: RssEntry[] = [];
  @State downloaders: Downloader[] = [];
  @State sites: SiteInfo[] = [];
  @State resultTitle: string = '';
  private selected: RssEntry = new RssEntry();
  private revision: number = 0;
  private relationRevision: number = 0;
  @State version: number = 0;

  aboutToAppear(): void {
    if (!AccessControl.enterPage(this.getUIContext())) return;
    this.loadRelations();
    this.load();
  }

  aboutToDisappear(): void {
    this.revision++;
    this.relationRevision++;
  }

  private async loadRelations(): Promise<void> {
    const revision = ++this.relationRevision;
    await Promise.all([
      RssService.list(RssKind.Plan).then(rows => { if (revision === this.revision) this.plans = rows; }).catch(() => {}),
      RssService.list(RssKind.Feed).then(rows => { if (revision === this.revision) this.feeds = rows; }).catch(() => {}),
      Http.get<Object>(API.DOWNLOADER_LIST).then(raw => {
        if (revision === this.revision) this.downloaders = searchRows(raw).map(Downloader.fromJson);
      }).catch(() => {}),
      Http.get<Object>(API.MYSITE_LIST, { 'cached': 'true' }).then(raw => {
        if (revision === this.revision) this.sites = searchRows(raw).map(SiteInfo.fromJson);
      }).catch(() => {})
    ]);
  }

  private async load(): Promise<void> {
    const serial = ++this.revision;
    this.loading = true;
    this.error = '';
    try {
      const rows = await RssService.list(this.kind);
      if (serial !== this.revision) return;
      this.rows = rows;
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

  private edit(item: RssEntry = new RssEntry()): void {
    this.selected = item;
    this.editing = true;
    this.sheet = true;
  }

  private showResults(title: string, data: RssEntry[]): void {
    this.editing = false;
    this.runMode = false;
    this.historyDetail = false;
    this.resultTitle = `${title} · ${data.length} 条`;
    this.results = data;
    this.sheet = true;
  }

  private showRunResults(title: string, data: RssRunResult[]): void {
    this.editing = false;
    this.historyDetail = false;
    this.runMode = true;
    this.runResults = data;
    this.runSummary = new RssRunSummary(data);
    this.resultTitle = title;
    this.sheet = true;
  }

  private openHistoryDetail(item: RssEntry): void {
    this.editing = false;
    this.runMode = false;
    this.historyDetail = true;
    this.detailItem = item;
    this.resultTitle = item.title || '历史详情';
    this.sheet = true;
  }

  private async perform(action: () => Promise<string>, refresh: boolean = true): Promise<void> {
    if (this.busy || this.loading) return;
    this.busy = true;
    try {
      const msg = await action();
      if (msg) this.getUIContext().getPromptAction().showToast({ message: msg });
      if (refresh) await this.load();
    } catch (e) {
      this.getUIContext().getPromptAction().showToast({ message: e instanceof HttpError ? e.detail : '操作失败，请重试' });
    } finally {
      this.busy = false;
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
    if (!await confirmAction(this.getUIContext(), item ? '执行订阅' : '执行全部订阅',
      `执行${item ? '「' + item.name + '」' : '全部启用的订阅'}，匹配的资源可能会自动推送至下载器。`)) return;
    this.perform(async () => {
      try {
        this.showRunResults('执行结果', await RssService.run(item?.id ?? 0));
      } catch (error) {
        const failed = new RssRunResult();
        failed.name = item?.name ?? '全部订阅';
        failed.failed = true;
        failed.message = error instanceof HttpError ? error.detail : '执行失败，请稍后重试';
        this.showRunResults('执行结果', [failed]);
      }
      return '';
    }, false);
  }

  private async push(item: RssEntry): Promise<void> {
    if (!await confirmAction(this.getUIContext(), '推送至下载器', item.title)) return;
    this.perform(async () => {
      await Http.put<Object>(RssService.path(RssKind.History, item.id) + '/push');
      return '已提交推送';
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
    return this.plans.find(plan => plan.id === id)?.name ?? `方案 #${id}`;
  }

  private feedName(id: number): string {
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
      const subscription = item.subscriptionName || this.rows.find(row => row.id === item.subscriptionId)?.name || '';
      const feed = item.feedName || this.feedName(item.feedId);
      return [subscription, item.feedId ? feed : '', item.time].filter(value => !!value).join(' · ');
    }
    return [this.planName(item.planId), item.keyword, item.season, item.years].filter(value => !!value).join(' · ');
  }

  private historyMatches(item: RssEntry): boolean {
    if (this.historyFilter === 1) return item.pushed && !item.skipped;
    if (this.historyFilter === 2) return !item.pushed && !item.failed;
    if (this.historyFilter === 3) return item.failed;
    return true;
  }

  private filtered(): RssEntry[] {
    const word = this.query.trim().toLowerCase();
    return this.rows.filter(row => (!word || [row.name, row.title, row.message, this.details(row)].join(' ')
      .toLowerCase().includes(word)) && (this.kind !== RssKind.History || this.historyMatches(row)));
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
          EmptyView('暂无匹配条目')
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
          }.layoutWeight(1)
        }
      }.width('100%').height('100%').padding({ left: 18, right: 18, top: 8, bottom: SafeArea.bottomPadding })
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
        Text(`跳过 ${this.runSummary.skipped}`).fontSize(13).fontColor(AppTheme.currentTextSecondary).padding(8)
          .backgroundColor(AppTheme.currentSurface).borderRadius(8)
      }.width('100%')
      if (!this.runResults.length) {
        EmptyView('没有启用或可执行的订阅')
      } else {
        List({ space: 12 }) {
          ForEach(this.runResults, (item: RssRunResult, index: number) => {
            ListItem() {
              Column({ space: 6 }) {
                Text(item.name || `订阅 #${item.subscriptionId}`).fontSize(15).fontWeight(FontWeight.Medium)
                  .fontColor(AppTheme.currentTextPrimary)
                Text(item.failed ? '失败' : item.skipped ? '已跳过' : item.pushed ? '已推送' : '未推送')
                  .fontSize(13).fontColor(item.failed ? AppTheme.danger : item.pushed ? AppTheme.success : AppTheme.currentTextSecondary)
                if (item.title) Text(item.title).fontSize(14).fontColor(AppTheme.currentTextPrimary)
                if (item.message) Text(item.message).fontSize(13).fontColor(item.failed ? AppTheme.danger : AppTheme.currentTextSecondary)
                  .copyOption(CopyOptions.LocalDevice)
                Divider().color(AppTheme.currentBorder)
              }.width('100%').alignItems(HorizontalAlign.Start)
            }
          }, (item: RssRunResult, index: number) => `${item.subscriptionId}-${index}`)
        }.layoutWeight(1)
      }
    }.layoutWeight(1).width('100%')
  }

  @Builder
  private historyDetailPanel() {
    Scroll() {
      Column({ space: 12 }) {
        Text(this.detailItem.pushed ? '已推送' : this.detailItem.failed ? '失败' : '未推送')
          .fontSize(14).fontColor(this.detailItem.pushed ? AppTheme.success : this.detailItem.failed ? AppTheme.danger : AppTheme.currentTextSecondary)
        Text(this.detailItem.title || '无标题').fontSize(17).fontWeight(FontWeight.Medium).fontColor(AppTheme.currentTextPrimary)
          .copyOption(CopyOptions.LocalDevice)
        Text(this.details(this.detailItem)).fontSize(13).fontColor(AppTheme.currentTextSecondary)
        if (this.detailItem.message) {
          Text(this.detailItem.message).fontSize(14).fontColor(AppTheme.currentTextPrimary).copyOption(CopyOptions.LocalDevice)
        }
        if (this.detailItem.torrentUrl || this.detailItem.link) {
          Text(this.detailItem.torrentUrl || this.detailItem.link).fontSize(13).fontColor(AppTheme.currentTextSecondary)
            .copyOption(CopyOptions.LocalDevice)
        }
        Text(`订阅 ID ${this.detailItem.subscriptionId} · 源 ID ${this.detailItem.feedId} · 记录 ID ${this.detailItem.id}`)
          .fontSize(12).fontColor(AppTheme.currentTextMuted)
        ActionLink({ label: this.detailItem.pushed ? '重新推送' : '推送', action: () => this.push(this.detailItem) })
      }.width('100%').alignItems(HorizontalAlign.Start)
    }.layoutWeight(1).width('100%').align(Alignment.TopStart)
  }

  @Builder
  private card(item: RssEntry) {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text(item.name || item.title).fontSize(16).fontWeight(FontWeight.Medium).layoutWeight(1)
          .fontColor(AppTheme.currentTextPrimary).maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.kind === RssKind.History) {
          Text(item.pushed ? '已推送' : '未推送').fontSize(13).fontColor(AppTheme.currentTextMuted)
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
            ActionLink({ label: item.pushed ? '重新推送' : '推送', inline: true, action: () => this.push(item) })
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
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(6), cross: LengthMetrics.vp(6) } }) {
            ForEach(['全部', '已推送', '未推送', '失败'], (label: string, index: number) => {
              ActionLink({ label: label, grow: true, selected: this.historyFilter === index, action: () => this.historyFilter = index }).layoutWeight(1).width('100%')
            }, (label: string) => label)
          }.width('92%').padding({ left: 4, right: 4 })
        }
        if (!this.filtered().length) {
          EmptyView('没有匹配的记录')
        } else {
          List({ space: 10 }) {
            ForEach(this.filtered(), (item: RssEntry) => {
              ListItem() { this.card(item) }
            }, (item: RssEntry) => `${this.kind}-${this.version}-${item.id}`)
          }.width('100%').layoutWeight(1).padding({ left: 14, right: 14, top: 10, bottom: SafeArea.bottomPadding + 12 })
        }
      } else {
        EmptyView('暂无' + RSS_LABELS[this.kind])
        if (this.kind === RssKind.Subscription) {
          Text('先添加 RSS 源和订阅方案，再创建订阅。').fontSize(14).fontColor(AppTheme.currentTextMuted)
          Button('管理 RSS 源').margin({ top: 14 }).backgroundColor(AppTheme.currentAccent)
            .onClick(() => this.changeTab(RssKind.Feed))
            .type(ButtonType.Normal)
            .borderRadius(AppTheme.radiusButton)
        }
      }
    }.width('100%').height('100%').backgroundColor(AppTheme.currentBackground)
    .bindSheet(this.sheet, this.panel(), { radius: AppTheme.sheetRadius, height: SheetSize.LARGE, showClose: false, backgroundColor: AppTheme.currentCardBackground,
      onDisappear: () => this.sheet = false })
  }
}
