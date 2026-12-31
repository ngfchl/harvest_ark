import { API } from '../common/Api';
import { AppTheme } from '../common/AppTheme';
import { Http, HttpError } from '../common/Http';
import { SafeArea } from '../common/SafeArea';
import { RssService } from '../common/RssService';
import { Downloader, SiteInfo } from '../model/Models';
import { searchRows } from '../model/SearchModels';
import { DownloadCategory } from '../model/TorrentPush';
import { PLAN_FILTERS, RSS_LABELS, RssEntry, RssKind, rssEditText, rssValues, TAG_LABELS } from '../model/Rss';
import { FormField, FormHeader, FormSelect, FormSwitch } from './FormControls';
import { ActionLink, RetryPanel } from './PageControls';

@Component
export struct RssEditor {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  kind: RssKind = RssKind.Feed;
  initial: RssEntry = new RssEntry();
  close: () => void = () => {};
  saved: () => void = () => {};
  @State draft: RssEntry = new RssEntry();
  @State sites: SiteInfo[] = [];
  @State plans: RssEntry[] = [];
  @State tags: RssEntry[] = [];
  @State feeds: RssEntry[] = [];
  @State downloaders: Downloader[] = [];
  @State categories: DownloadCategory[] = [];
  @State loadError: string = '';
  @State error: string = '';
  @State loading: boolean = true;
  @State saving: boolean = false;
  private tagKeys: string[] = Object.keys(TAG_LABELS).filter(key => key !== 'excludes');
  private sequence: number = 0;
  private revision: number = 0;

  aboutToAppear(): void {
    this.draft = this.initial.copy(this.kind);
    if (this.kind === RssKind.Tag && !this.draft.id) this.draft.category = this.tagKeys[0];
    this.load();
  }

  aboutToDisappear(): void {
    this.revision++;
    this.sequence++;
  }

  private async load(): Promise<void> {
    const revision = ++this.revision;
    this.loading = true;
    this.loadError = '';
    try {
      if (this.kind === RssKind.Feed) {
        const raw = await Http.get<Object>(API.MYSITE_LIST, { 'cached': 'true' });
        if (this.revision === revision) this.sites = searchRows(raw).map(SiteInfo.fromJson);
      } else if (this.kind === RssKind.Subscription) {
        const plans = await RssService.list(RssKind.Plan);
        if (this.revision === revision) this.plans = plans;
      } else if (this.kind === RssKind.Plan) {
        await Promise.all([
          RssService.list(RssKind.Tag).then(list => {
            if (this.revision === revision) this.tags = list.filter(tag => tag.enabled);
          }),
          RssService.list(RssKind.Feed).then(list => { if (this.revision === revision) this.feeds = list; }),
          Http.get<Object>(API.DOWNLOADER_LIST).then(raw => {
            if (this.revision === revision) this.downloaders = searchRows(raw).map(Downloader.fromJson);
          })
        ]);
        if (this.revision === revision) this.loadCategories();
      }
    } catch (e) {
      if (this.revision === revision) this.loadError = e instanceof HttpError ? e.detail : '关联数据加载失败';
    } finally {
      if (this.revision === revision) this.loading = false;
    }
  }

  private async loadCategories(): Promise<void> {
    this.categories = [];
    const serial = ++this.sequence;
    if (!this.draft.downloaderId) return;
    try {
      const raw = await Http.get<Object>(`${API.DOWNLOADER_CATEGORY}/${this.draft.downloaderId}`);
      if (this.sequence === serial) this.categories = DownloadCategory.parse(raw);
    } catch {
      // Transmission 和部分旧版本没有分类接口，仍可手动填写。
    }
  }

  private async submit(): Promise<void> {
    if (this.saving) return;
    this.error = this.draft.validate(this.kind);
    if (!this.error && this.kind === RssKind.Plan && !this.downloaders.some(d => Number(d.id) === this.draft.downloaderId)) {
      this.error = '关联下载器已不可用，请重新选择';
    }
    if (!this.error && this.kind === RssKind.Subscription && !this.plans.some(plan => plan.id === this.draft.planId)) {
      this.error = '关联方案已不可用，请重新选择';
    }
    if (this.error) return;
    const revision = this.revision;
    this.saving = true;
    try {
      await RssService.save(this.kind, this.draft);
      if (revision === this.revision) this.saved();
    } catch (e) {
      if (revision === this.revision) this.error = e instanceof HttpError ? e.detail : '保存失败，请稍后重试';
    } finally {
      if (revision === this.revision) this.saving = false;
    }
  }

  private updateFilter(key: string, text: string): void {
    const next: Record<string, string> = {};
    for (const name of PLAN_FILTERS) next[name] = name === key ? text : this.draft.filters[name];
    this.draft.filters = next;
  }

  private toggleTag(key: string, value: string): void {
    const current = rssValues(this.draft.filters[key]);
    const next = current.includes(value) ? current.filter(v => v !== value) : current.concat(value);
    this.updateFilter(key, rssEditText(next));
  }

  @Builder
  private feedFields() {
    FormField({ label: 'RSS 地址', hint: 'https://…', value: this.draft.url, change: v => this.draft.url = v })
    FormField({ label: '排序', value: this.draft.sort, type: InputType.Number, change: v => this.draft.sort = v })
    FormSelect({ label: '关联站点', values: ['不关联站点'].concat(this.sites.map(s => s.nickname || s.name || s.site)),
      selectedIndex: this.draft.siteId ? this.sites.findIndex(s => s.id === this.draft.siteId) + 1 : 0,
      change: i => this.draft.siteId = i === 0 ? 0 : this.sites[i - 1].id })
  }

  @Builder
  private subscriptionFields() {
    FormSelect({ label: '订阅方案', values: this.plans.map(p => p.name),
      selectedIndex: this.plans.findIndex(p => p.id === this.draft.planId),
      hint: this.plans.length ? '选择方案' : '请先在「方案」中添加方案', change: i => this.draft.planId = this.plans[i].id })
    FormField({ label: '包含关键词', value: this.draft.keyword, change: v => this.draft.keyword = v })
    FormField({ label: '排除词', hint: '多个词用逗号分隔', value: this.draft.excludes, change: v => this.draft.excludes = v })
    FormField({ label: '季数', hint: 'S01', value: this.draft.season, change: v => this.draft.season = v })
    FormField({ label: '发布年份', hint: '2025, 2026', value: this.draft.years, change: v => this.draft.years = v })
    FormField({ label: '豆瓣 ID', value: this.draft.douban, change: v => this.draft.douban = v })
    FormField({ label: 'IMDb ID', value: this.draft.imdb, change: v => this.draft.imdb = v })
    FormField({ label: 'TMDB ID', value: this.draft.tmdb, change: v => this.draft.tmdb = v })
  }

  @Builder
  private filterField(key: string) {
    FormField({ label: TAG_LABELS[key], hint: '多个条件用逗号分隔', value: this.draft.filters[key],
      change: v => this.updateFilter(key, v) })
    if (this.tags.some(t => t.category === key)) {
      Scroll() {
        Row({ space: 8 }) {
          ForEach(this.tags.filter(t => t.category === key), (tag: RssEntry) => {
            ActionLink({ label: tag.name, inline: true, selected: rssValues(this.draft.filters[key]).includes(tag.name),
              action: () => this.toggleTag(key, tag.name) })
          }, (tag: RssEntry) => String(tag.id))
        }
      }.width('100%').align(Alignment.Start).scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off)
    }
  }

  @Builder
  private planFields() {
    FormSelect({ label: '下载器', values: this.downloaders.map(d => d.name + ' · ' + d.category),
      hint: this.downloaders.length ? '选择下载器' : '请先添加下载器',
      selectedIndex: this.downloaders.findIndex(d => Number(d.id) === this.draft.downloaderId),
      change: i => {
        const d = this.downloaders[i];
        if (Number(d.id) === this.draft.downloaderId) return;
        this.draft.downloaderId = Number(d.id);
        this.draft.downloadCategory = '';
        this.draft.savePath = d.savePath;
        this.loadCategories();
      } })
    if (this.categories.length) {
      FormSelect({ label: '从下载器选取分类', values: this.categories.map(c => c.name),
        selectedIndex: this.categories.findIndex(c => c.name === this.draft.downloadCategory),
        change: i => {
          this.draft.downloadCategory = this.categories[i].name;
          if (this.categories[i].path) this.draft.savePath = this.categories[i].path;
        } })
    }
    FormField({ label: '下载器分类', value: this.draft.downloadCategory, change: v => this.draft.downloadCategory = v })
    FormField({ label: '保存路径', value: this.draft.savePath, change: v => this.draft.savePath = v })
    FormSwitch({ label: '推送后立即下载', checked: this.draft.start, change: v => this.draft.start = v })
    Text(`关联 RSS 源 · 已选 ${this.draft.feedIds.length}`).fontSize(14).fontColor(AppTheme.currentTextPrimary)
    if (!this.feeds.length) {
      Text('暂无 RSS 源，可在「源」中添加').fontSize(13).fontColor(AppTheme.currentTextMuted)
    }
    ForEach(this.feeds, (feed: RssEntry) => {
      FormSwitch({ label: feed.name, checked: this.draft.feedIds.includes(feed.id), change: checked => {
        const rest = this.draft.feedIds.filter(id => id !== feed.id);
        this.draft.feedIds = checked ? rest.concat(feed.id) : rest;
      } })
    }, (feed: RssEntry) => String(feed.id))
    FormField({ label: '最小大小（MB）', type: InputType.Number, value: this.draft.minSize, change: v => this.draft.minSize = v })
    FormField({ label: '最大大小（MB）', type: InputType.Number, value: this.draft.maxSize, change: v => this.draft.maxSize = v })
    FormField({ label: '资源分类', value: this.draft.category, change: v => this.draft.category = v })
    ForEach(PLAN_FILTERS, (key: string) => {
      this.filterField(key)
    }, (key: string) => key)
  }

  build() {
    Column({ space: 12 }) {
      FormHeader({ title: (this.initial.id ? '编辑' : '新增') + RSS_LABELS[this.kind], close: this.close })
      if (this.loading) {
        LoadingProgress().height(40).width(40)
      } else if (this.loadError) {
        RetryPanel({ message: this.loadError, retry: () => this.load() })
      } else {
        Scroll() {
          Column({ space: 12 }) {
            FormField({ label: '名称', value: this.draft.name, change: v => this.draft.name = v })
            FormSwitch({ label: '启用', checked: this.draft.enabled, change: v => this.draft.enabled = v })
            if (this.kind === RssKind.Subscription) {
              this.subscriptionFields()
            } else if (this.kind === RssKind.Feed) {
              this.feedFields()
            } else if (this.kind === RssKind.Tag) {
              FormSelect({ label: '标签分类', values: this.tagKeys.map(key => TAG_LABELS[key]),
                selectedIndex: this.tagKeys.indexOf(this.draft.category), hint: this.draft.category || '未分类',
                change: i => this.draft.category = this.tagKeys[i] })
            } else {
              this.planFields()
            }
          }.width('100%').alignItems(HorizontalAlign.Start).padding({ bottom: 16 })
        }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(228) }).align(Alignment.Top)
        if (this.error) {
          Text(this.error).fontSize(13).fontColor(AppTheme.danger)
        }
        Button(this.saving ? '保存中…' : '保存').width('100%').height(44)
          .backgroundColor(AppTheme.currentAccent).onClick(() => this.submit())
          .type(ButtonType.Normal)
          .borderRadius(AppTheme.radiusButton)
      }
    }.padding({ left: 20, right: 20, top: 8, bottom: SafeArea.bottomPadding + 12 })
    .width('100%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).backgroundColor(AppTheme.currentCardBackground).enabled(!this.saving)
  }
}
