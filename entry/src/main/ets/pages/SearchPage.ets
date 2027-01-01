import { LengthMetrics } from '@kit.ArkUI';
import { API } from '../common/Api';
import { AppTheme } from '../common/AppTheme';
import { Http, HttpError, HttpLineStream } from '../common/Http';
import { MediaDetailSheet, MediaPoster } from '../components/MediaDetailSheet';
import { MediaSummary, uniqueMedia } from '../model/Media';
import { Prefs, StorageKeys } from '../common/Prefs';
import { SafeArea } from '../common/SafeArea';
import { PushTorrentSheet } from '../components/PushTorrentSheet';
import { ResourceFilterSheet, SearchChip, SearchSettingsSheet, SheetHeader } from '../components/SearchSheets';
import { formatSize, LoadingView } from '../components/Widgets';
import { ListRefresh, ListSwipeAction, performSwipeAction } from '../components/ListInteractions';
import { DoubanItem, MediaItem, ModelsSafe, SiteInfo } from '../model/Models';
import { MediaDetails } from '../model/Media';
import { SiteConfig } from '../model/SiteConfig';
import { resolveResourceDetail } from '../model/ResourceLink';
import { ResourceFilter, SearchEvent, SearchSettings, SearchTorrent, searchRows, SORT_FIELDS, defaultSortAscending } from '../model/SearchModels';

enum SearchPanel { Settings, Filters, Messages, Push, Media }

@Entry
@Component
struct SearchPage {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  @State ready: boolean = false;
  @State resourceMode: boolean = false;
  @State mediaInput: string = '';
  @State resourceInput: string = '';
  @State history: string[] = [];
  @State settings: SearchSettings = new SearchSettings();
  @State sites: SiteInfo[] = [];
  @State configs: SiteConfig[] = [];
  @State siteStatus: string = '正在加载站点…';
  @State mediaQuery: string = '';
  @State tmdb: MediaSummary[] = [];
  @State douban: MediaSummary[] = [];
  private detail: MediaSummary = new MediaSummary();
  @State mediaLoading: boolean = false;
  @State mediaErrors: string[] = [];
  @State resourceQuery: string = '';
  @State searching: boolean = false;
  @State restoring: boolean = false;
  @State status: string = '';
  @State error: string = '';
  @State messages: string[] = [];
  @State results: SearchTorrent[] = [];
  @State sorted: SearchTorrent[] = [];
  @State limit: number = 50;
  @State filters: ResourceFilter = new ResourceFilter();
  @State sortField: string = '做种';
  @State ascending: boolean = false;
  @State panelVisible: boolean = false;
  @State panel: SearchPanel = SearchPanel.Settings;
  @State selecting: boolean = false;
  @State selectedKeys: string[] = [];
  private batch: SearchTorrent[] = [];
  private stream: HttpLineStream | null = null;
  private mediaSerial: number = 0;
  private resourceSerial: number = 0;
  private sitesSerial: number = 0;
  private disposed: boolean = false;
  private triedRestore: boolean = false;
  private scroller: ListScroller = new ListScroller();

  aboutToAppear(): void {
    const params = this.getUIContext().getRouter().getParams() as Record<string, Object> | undefined;
    const keyword = String(params?.['keyword'] ?? '').trim();
    this.resourceMode = !!keyword && params?.['media'] !== true;
    if (this.resourceMode) this.resourceInput = keyword;
    else this.mediaInput = keyword;
    this.loadPreferences(keyword);
    this.loadSites();
    this.loadConfigs();
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.mediaSerial++;
    this.resourceSerial++;
    this.sitesSerial++;
    this.stream?.cancel();
  }

  private async loadPreferences(keyword: string): Promise<void> {
    try {
      const settings = await Prefs.getJson<Record<string, Object>>(StorageKeys.searchSettings);
      const history = await Prefs.getJson<string[]>(StorageKeys.searchHistory);
      if (this.disposed) {
        return;
      }
      this.settings = SearchSettings.fromJson(settings);
      this.history = Array.isArray(history) ? history.filter(value => typeof value === 'string' && !!value).slice(0, 20) : [];
    } catch {
      this.toast('本地搜索设置读取失败，已使用默认设置');
    }
    if (!this.disposed) {
      this.ready = true;
      if (keyword) {
        this.submit(keyword);
      }
    }
  }

  private async loadSites(): Promise<void> {
    const serial = ++this.sitesSerial;
    this.siteStatus = '正在加载站点…';
    try {
      const raw = await Http.get<Object>(API.MYSITE_LIST, { 'cached': 'true' });
      if (serial === this.sitesSerial) {
        this.sites = searchRows(raw).map(SiteInfo.fromJson);
        this.siteStatus = '';
      }
    } catch {
      if (serial === this.sitesSerial) {
        this.siteStatus = '站点加载失败，请刷新重试';
      }
    }
  }

  private async loadConfigs(): Promise<void> {
    try {
      const raw = await Http.get<Object>(API.WEBSITE_LIST);
      if (this.disposed) return;
      if (Array.isArray(raw)) {
        this.configs = (raw as Record<string, Object>[]).filter(row => !!row && typeof row === 'object')
          .map(row => new SiteConfig(row));
      }
    } catch {
      this.configs = [];
    }
  }

  private toast(message: string): void {
    if (!this.disposed) {
      this.getUIContext().getPromptAction().showToast({ message: message });
    }
  }

  private saveHistory(entries: string[]): void {
    this.history = entries;
    Prefs.setJson(StorageKeys.searchHistory, entries).catch(() => this.toast('未能保存搜索历史'));
  }

  private setMode(resource: boolean): void {
    this.resourceMode = resource;
    if (resource && !this.triedRestore && !this.resourceInput) {
      this.restoreLast();
    }
  }

  private changeInput(value: string): void {
    if (this.resourceMode) {
      this.resourceInput = value;
      if (this.restoring) {
        this.resourceSerial++;
        this.restoring = false;
      }
      if (!value.trim()) {
        this.stop();
        this.endSelection();
        this.resourceQuery = '';
        this.results = [];
        this.sorted = [];
      }
    } else {
      this.mediaInput = value;
      if (!value.trim()) {
        this.mediaSerial++;
        this.mediaLoading = false;
        this.mediaQuery = '';
        this.tmdb = [];
        this.douban = [];
      }
    }
  }

  private submit(input: string): void {
    const keyword = input.trim();
    if (!keyword || !this.ready) {
      return;
    }
    this.getUIContext().getFocusController().clearFocus();
    this.saveHistory([keyword].concat(this.history.filter(item => item !== keyword)).slice(0, 20));
    if (this.resourceMode) {
      this.resourceInput = keyword;
      this.searchResources(keyword);
    } else {
      this.mediaInput = keyword;
      this.searchMedia(keyword);
    }
  }

  private async searchMedia(keyword: string): Promise<void> {
    const serial = ++this.mediaSerial;
    this.mediaQuery = keyword;
    this.mediaLoading = true;
    this.mediaErrors = [];
    this.tmdb = [];
    this.douban = [];
    const tmdb = Http.get<Object>(`${API.TMDB_SEARCH}/${encodeURIComponent(keyword)}`).then(raw => {
      if (serial === this.mediaSerial) {
        this.tmdb = uniqueMedia(MediaItem.fromList(searchRows(raw)).filter(item => !!item.title)
          .map(item => MediaSummary.tmdb(item)));
      }
    }).catch(() => {
      if (serial === this.mediaSerial) {
        this.mediaErrors = this.mediaErrors.concat(['TMDB']);
      }
    });
    const douban = Http.get<Object>(API.DOUBAN_SEARCH, { 'q': keyword }).then(raw => {
      if (serial === this.mediaSerial) {
        this.douban = uniqueMedia(searchRows(raw).map(DoubanItem.fromSearch).map(MediaSummary.douban));
      }
    }).catch(() => {
      if (serial === this.mediaSerial) {
        this.mediaErrors = this.mediaErrors.concat(['豆瓣']);
      }
    });
    await Promise.all([tmdb, douban]);
    if (serial === this.mediaSerial) {
      this.mediaLoading = false;
    }
  }

  private async restoreLast(): Promise<void> {
    const serial = ++this.resourceSerial;
    this.triedRestore = true;
    this.restoring = true;
    try {
      const raw = await Http.get<Object>(API.SEARCH_HISTORY, { 'limit': '1' });
      const batch = searchRows(raw)[0];
      if (serial !== this.resourceSerial || !batch || !batch['keyword']) {
        return;
      }
      const items: SearchTorrent[] = [];
      for (const site of searchRows(batch['sites'])) {
        const siteId = String(site['site'] ?? '');
        searchRows(site['torrents']).forEach(row => items.push(SearchTorrent.fromJson(row, siteId)));
      }
      if (items.length) {
        this.resourceQuery = String(batch['keyword']);
        this.resourceInput = this.resourceQuery;
        this.status = '上次搜索';
        this.results = items;
        this.updateResults();
      }
    } catch {
      return;
    } finally {
      if (serial === this.resourceSerial) {
        this.restoring = false;
      }
    }
  }

  private stop(): void {
    this.resourceSerial++;
    this.stream?.cancel();
    this.stream = null;
    this.searching = false;
    this.restoring = false;
    this.status = '已停止';
  }

  private async searchResources(keyword: string): Promise<void> {
    this.stop();
    this.endSelection();
    const serial = this.resourceSerial;
    const stream = new HttpLineStream();
    this.stream = stream;
    this.triedRestore = true;
    this.searching = true;
    this.resourceQuery = keyword;
    this.results = [];
    this.sorted = [];
    this.filters = new ResourceFilter();
    this.limit = 50;
    this.messages = [];
    this.status = '正在搜索';
    this.error = '';
    let received = false;
    let failures = 0;
    try {
      await Http.postStream(API.WEBSITE_SEARCH, this.settings.request(keyword), stream, line => {
        if (serial !== this.resourceSerial || stream.cancelled) {
          return;
        }
        const event = SearchEvent.parse(line);
        if (!event) {
          return;
        }
        received = true;
        if (event.failed) {
          failures++;
        }
        if (event.message || event.failed) {
          const message = event.failed ? `失败 · ${event.message || '站点无响应'}` : event.message;
          this.messages = this.messages.concat([message]);
        }
        if (event.items.length) {
          this.results = this.results.concat(event.items);
          this.updateResults(false);
        }
        if (event.done) {
          this.searching = false;
          this.status = failures ? `${failures} 个站点失败` : '搜索完成';
        }
      });
      if (serial === this.resourceSerial && !received) {
        this.error = '未收到有效搜索数据，请检查服务端响应';
      }
    } catch (error) {
      if (serial === this.resourceSerial) {
        this.error = error instanceof HttpError ? error.detail : '连接中断，请检查网络后重试';
      }
    } finally {
      if (serial === this.resourceSerial) {
        this.stream = null;
        this.searching = false;
        this.status = this.error ? '搜索中断' : failures ? `${failures} 个站点失败` : '搜索完成';
      }
    }
  }

  private updateResults(reset: boolean = true): void {
    this.sorted = this.filters.apply(this.results, this.sortField, this.ascending);
    if (reset) {
      if (this.selectedKeys.length) {
        const visible = new Set<string>(this.sorted.map(item => item.resourceKey));
        this.selectedKeys = this.selectedKeys.filter(key => visible.has(key));
      }
      this.limit = 50;
      if (this.resourceMode && this.sorted.length) {
        this.scroller.scrollEdge(Edge.Top);
      }
    }
  }

  private sortBy(field: string): void {
    this.ascending = this.sortField === field ? !this.ascending : defaultSortAscending(field);
    this.sortField = field;
    this.updateResults();
  }

  private endSelection(): void {
    this.selecting = false;
    this.selectedKeys = [];
  }

  private toggleSelection(item: SearchTorrent): void {
    const key = item.resourceKey;
    this.selectedKeys = this.selectedKeys.includes(key) ?
      this.selectedKeys.filter(value => value !== key) : this.selectedKeys.concat([key]);
  }

  private async openSearchMedia(item: MediaSummary): Promise<void> {
    if (item.kind === 'person') {
      this.detail = item;
      this.openPanel(SearchPanel.Media);
      return;
    }
    let target = item;
    if (!target.imdbId && target.endpoint) {
      try {
        const raw = await Http.get<Record<string, Object>>(target.endpoint);
        if (this.disposed) return;
        MediaDetails.fromJson(raw, target);
      } catch {
        // IMDb 读取失败时继续使用标题搜索。
      }
    }
    if (!target.imdbId && target.source === 'TMDB' && ['movie', 'tv', 'season', 'episode'].includes(target.kind) && target.id) {
      try {
        const mediaType = target.kind === 'tv' ? 'tv' : 'movie';
        const raw = await Http.get<Record<string, Object>>(API.TMDB_EXTERNAL_IDS,
          { 'media_type': mediaType, 'id': target.id });
        if (this.disposed) return;
        target.imdbId = ModelsSafe.str(raw, ['imdb_id', 'imdbId', 'imdb']);
      } catch {
        // 部分条目没有 IMDb ID，继续按标题搜索。
      }
    }
    this.resourceMode = true;
    this.submit(target.resourceKeyword);
  }

  private pushSingle(item: SearchTorrent): void {
    this.batch = [item];
    this.openPanel(SearchPanel.Push);
  }

  @Builder
  private searchSwipeStart(item: SearchTorrent) {
    ListSwipeAction('详情', false, false,
      () => performSwipeAction(this.scroller, () => this.openDetail(item)))
  }

  @Builder
  private searchSwipeEnd(item: SearchTorrent) {
    ListSwipeAction(this.selecting ? '选择' : '推送', false, false,
      () => performSwipeAction(this.scroller, () => this.selecting ? this.toggleSelection(item) : this.pushSingle(item)))
  }

  @Builder
  private mediaSwipeStart(item: MediaSummary) {
    ListSwipeAction('详情', false, false, () => performSwipeAction(this.scroller, () => {
      this.detail = item;
      this.openPanel(SearchPanel.Media);
    }))
  }

  @Builder
  private mediaSwipeEnd(item: MediaSummary) {
    ListSwipeAction(item.kind === 'person' ? '查看' : '搜资源', false, false,
      () => performSwipeAction(this.scroller, () => this.openSearchMedia(item)))
  }

  private openBatch(): void {
    const keys = new Set<string>(this.selectedKeys);
    this.batch = this.sorted.filter(item => keys.delete(item.resourceKey));
    if (this.batch.length) this.openPanel(SearchPanel.Push);
  }

  private siteLabel(id: string, fallback: string = ''): string {
    const site = this.sites.find(value => String(value.id) === id || value.site === id);
    return site?.nickname || site?.site || fallback || id || '未知站点';
  }

  private detailLink(item: SearchTorrent): string {
    const site = item.siteFor(this.sites);
    if (!site) return resolveResourceDetail(item.detailUrl, '', '', '');
    const config = SiteConfig.forBrowser(site, this.configs);
    if (config) return config.detailAddress(site, item.tid, item.detailUrl);
    return resolveResourceDetail(item.detailUrl, site.mirror || site.url, '', item.tid);
  }

  private openDetail(item: SearchTorrent): void {
    const address = this.detailLink(item);
    if (!address) {
      this.toast('该资源没有可用的详情链接');
      return;
    }
    const site = item.siteFor(this.sites);
    this.getUIContext().getRouter().pushUrl({ url: 'pages/SiteBrowserPage',
      params: { 'url': address, 'name': item.title, 'siteId': site?.site || item.siteId, 'siteNumericId': site?.id ?? 0, 'siteRecord': site ? site.toJson() : new Map<string, Object>(),
        'cookie': site?.cookie || item.cookie, 'localStorage': site?.localStorage || '',
        'userAgent': site?.userAgent || '' } as Record<string, Object> });
  }

  private openPanel(panel: SearchPanel): void {
    this.panel = panel;
    this.panelVisible = true;
  }

  @Builder
  private sheet() {
    if (this.panel === SearchPanel.Settings) {
      SearchSettingsSheet({
        settings: this.settings, sites: this.sites, siteStatus: this.siteStatus,
        reload: () => this.loadSites(), close: () => this.panelVisible = false,
        save: (settings: SearchSettings) => {
          this.settings = settings;
          this.panelVisible = false;
          Prefs.setJson(StorageKeys.searchSettings, settings).catch(() => this.toast('设置仅本次有效，未能写入本地'));
        }
      })
    } else if (this.panel === SearchPanel.Filters) {
      ResourceFilterSheet({
        filter: this.filters, items: this.results, siteLabel: (id: string) => this.siteLabel(id),
        close: () => this.panelVisible = false,
        apply: (filter: ResourceFilter) => {
          this.filters = filter;
          this.updateResults();
          this.panelVisible = false;
        }
      })
    } else if (this.panel === SearchPanel.Media) {
      MediaDetailSheet({
        find: (name: string) => {
          this.panelVisible = false;
          this.resourceMode = false;
          this.submit(name);
        },
        media: this.detail, close: () => this.panelVisible = false,
        search: (_keyword: string) => {
          this.panelVisible = false;
          this.openSearchMedia(this.detail);
        }
      })
    } else if (this.panel === SearchPanel.Push) {
      PushTorrentSheet({ resources: this.batch, sites: this.sites, confirmed: keys => {
        if (!this.selecting) return;
        const done = new Set<string>(keys);
        this.selectedKeys = this.selectedKeys.filter(key => !done.has(key));
        if (!this.selectedKeys.length) this.endSelection();
      },
        close: () => this.panelVisible = false })
    } else {
      Column({ space: 12 }) {
        SheetHeader('搜索记录', () => this.panelVisible = false)
        List({ space: 10 }) {
          ForEach(this.messages, (message: string, index: number) => {
            ListItem() {
              Text(message).fontSize(14).fontColor(message.startsWith('失败 ·') ? AppTheme.danger : AppTheme.currentTextSecondary)
            }
          }, (message: string, index: number) => `${index}:${message}`)
        }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(106) }).width('100%')
      }.width('100%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).padding({ left: 20, right: 20, top: 12, bottom: SafeArea.bottomPadding + 12 })
      .backgroundColor(AppTheme.currentCardBackground)
    }
  }

  @Builder
  private modeTab(label: string, resource: boolean) {
    Text(label).fontSize(14).fontWeight(FontWeight.Medium).textAlign(TextAlign.Center)
      .fontColor(this.resourceMode === resource ? Color.White : AppTheme.currentTextSecondary)
      .backgroundColor(this.resourceMode === resource ? AppTheme.currentAccent : Color.Transparent)
      .borderRadius(AppTheme.radiusButton).width(68).height(34).onClick(() => this.setMode(resource))
  }

  @Builder
  private header() {
    Row() {
      Text('‹ 返回').fontSize(15).fontColor(AppTheme.currentTextSecondary).width(64).height(40)
        .onClick(() => this.getUIContext().getRouter().back())
      Blank()
      Row() {
        this.modeTab('影视', false)
        this.modeTab('资源', true)
      }.padding(3).backgroundColor(AppTheme.currentCardBackground).borderRadius(AppTheme.radiusButton)
      Blank()
      Text(this.resourceMode ? '设置' : '').fontSize(15).fontColor(AppTheme.currentAccent)
        .width(64).height(40).textAlign(TextAlign.End).enabled(this.resourceMode)
        .onClick(() => this.openPanel(SearchPanel.Settings))
    }.width('100%')
    Row({ space: 8 }) {
      TextInput({ text: this.resourceMode ? this.resourceInput : this.mediaInput,
        placeholder: this.resourceMode ? '搜索种子资源…' : '搜索电影、剧集…' })
        .layoutWeight(1).height(44).fontSize(15).borderRadius(14).backgroundColor(AppTheme.currentCardBackground)
        .fontColor(AppTheme.currentTextPrimary).enterKeyType(EnterKeyType.Search)
        .cancelButton({ style: CancelButtonStyle.INPUT })
        .onChange(value => this.changeInput(value))
        .onSubmit(() => this.submit(this.resourceMode ? this.resourceInput : this.mediaInput))
      Button('搜索').height(44).width('auto').fontSize(15).backgroundColor(AppTheme.currentAccent)
        .enabled(!!(this.resourceMode ? this.resourceInput : this.mediaInput).trim())
        .onClick(() => this.submit(this.resourceMode ? this.resourceInput : this.mediaInput))
        .type(ButtonType.Normal)
        .borderRadius(AppTheme.radiusButton)
    }.width('100%')
  }

  @Builder
  private historyView() {
    Scroll() {
      Column({ space: 14 }) {
        if (this.resourceMode) {
          Text(`最多搜索 ${this.settings.maxCount || '全部'} 个站点 · ${this.settings.sitesEnabled && this.settings.sites.length ?
            `已指定 ${this.settings.sites.length} 个` : '服务器选择'} ›`).fontColor(AppTheme.currentTextSecondary)
            .fontSize(13).onClick(() => this.openPanel(SearchPanel.Settings))
        }
        if (this.history.length) {
          Row() {
            Text('搜索历史').fontSize(15).fontWeight(FontWeight.Medium).fontColor(AppTheme.currentTextPrimary)
            Blank()
            Text('清空').fontSize(13).fontColor(AppTheme.currentTextMuted).padding(8).onClick(() => this.saveHistory([]))
          }.width('100%')
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
            ForEach(this.history, (word: string) => {
              Row() {
                Text(word).fontSize(14).fontColor(AppTheme.currentTextPrimary).constraintSize({ maxWidth: 200 })
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).padding({ left: 12, top: 9, bottom: 9 })
                  .onClick(() => this.submit(word))
                Text('×').fontSize(15).fontColor(AppTheme.currentTextMuted).padding(10)
                  .accessibilityText(`删除历史 ${word}`).onClick(() => this.saveHistory(this.history.filter(item => item !== word)))
              }.backgroundColor(AppTheme.currentCardBackground).borderRadius(20)
            }, (word: string) => word)
          }.width('100%')
        } else {
          Text(this.resourceMode ? '输入关键词，从已配置站点搜索资源' : '输入片名，同时搜索 TMDB 和豆瓣')
            .width('100%').textAlign(TextAlign.Center).fontSize(14).fontColor(AppTheme.currentTextMuted).margin({ top: 64 })
        }
      }.width('100%').alignItems(HorizontalAlign.Start).padding({ top: 8 })
    }.layoutWeight(1).align(Alignment.TopStart)
  }

  @Builder
  private mediaCard(item: MediaSummary) {
    Row({ space: 12 }) {
      MediaPoster({ url: item.poster, douban: item.source === '豆瓣', cookie: item.cookie, w: 76, h: 112 })
      Column({ space: 6 }) {
        Text(item.title).fontSize(16).fontWeight(FontWeight.Bold).fontColor(AppTheme.currentTextPrimary)
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`${item.label}  ${item.date.substring(0, 4)}${item.rating ? `  ★ ${item.rating}` : ''}`)
          .fontSize(12).fontColor(AppTheme.currentTextSecondary)
        if (item.kind === 'person' && item.knownFor.length) {
          Text('代表作品 · ' + item.knownFor.map(work => work.title).join(' / ')).fontSize(13).maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis }).fontColor(AppTheme.currentTextSecondary)
        } else if (item.overview) {
          Text(item.overview).fontSize(12).fontColor(AppTheme.currentTextMuted).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        Text(item.kind === 'person' ? '人物详情 ›' : '搜索资源 ›').fontColor(AppTheme.currentAccent).fontSize(13).fontWeight(FontWeight.Medium)
          .padding({ top: 5, bottom: 5, right: 12 }).onClick(() => {
            if (item.kind === 'person') {
              this.detail = item;
              this.openPanel(SearchPanel.Media);
            } else {
              this.openSearchMedia(item);
            }
          })
      }.layoutWeight(1).alignItems(HorizontalAlign.Start)
    }.width('100%').padding(12).borderRadius(14).backgroundColor(AppTheme.currentCardBackground)
    .onClick(() => {
      this.detail = item;
      this.openPanel(SearchPanel.Media);
    })
  }

  @Builder
  private mediaView() {
    if (this.mediaLoading && !this.tmdb.length && !this.douban.length) {
      LoadingView()
    } else {
      Row({ space: 8 }) {
        Text(`TMDB ${this.tmdb.length}   豆瓣 ${this.douban.length}`).fontSize(13).fontColor(AppTheme.currentTextMuted)
        if (this.mediaLoading) {
          LoadingProgress().width(16).height(16)
        }
        Blank()
        Text('直接搜资源 ›').fontColor(AppTheme.currentAccent).fontSize(13).padding(6).onClick(() => {
          this.resourceMode = true;
          this.submit(this.mediaQuery);
        })
      }.width('100%')
      if (this.mediaErrors.length) {
        Text(`${this.mediaErrors.join('、')} 加载失败，点击重试`).fontColor(AppTheme.danger).fontSize(13)
          .onClick(() => this.searchMedia(this.mediaQuery))
      }
      if (!this.tmdb.length && !this.douban.length && !this.mediaErrors.length) {
        Text('未找到相关影视').fontSize(14).fontColor(AppTheme.currentTextMuted).margin({ top: 48 })
      }
      ListRefresh({ refresh: async (): Promise<void> => { this.searchMedia(this.mediaQuery); } }) {
      List({ space: 10, scroller: this.scroller }) {
        ForEach(this.tmdb, (item: MediaSummary) => {
          ListItem() {
            this.mediaCard(item)
          }.swipeAction({ start: this.mediaSwipeStart(item), end: this.mediaSwipeEnd(item), edgeEffect: SwipeEdgeEffect.Spring })
        }, (item: MediaSummary, index: number) => `tmdb:${this.mediaSerial}:${item.id}:${index}`)
        ForEach(this.douban, (item: MediaSummary) => {
          ListItem() {
            this.mediaCard(item)
          }
        }, (item: MediaSummary, index: number) => `douban:${this.mediaSerial}:${item.id}:${index}`)
      }.layoutWeight(1).width('100%')
      }
    }
  }

  @Builder
  private torrentCard(item: SearchTorrent) {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Text(this.siteLabel(item.siteId, item.siteName)).fontSize(12).fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.currentAccent).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        if (item.hr) {
          Text('H&R').fontSize(12).fontColor(AppTheme.danger)
        }
        if (item.sale !== '无优惠') {
          Text(item.sale + (item.saleExpire ? ' · 至 ' + item.saleExpire : '')).fontSize(12)
            .fontColor(AppTheme.success).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        Text(formatSize(item.size)).fontSize(13).fontColor(AppTheme.currentTextPrimary).fontWeight(FontWeight.Medium)
      }.width('100%')
      Text(item.title || item.subtitle || '未命名资源').fontSize(15).lineHeight(21).fontWeight(FontWeight.Medium)
        .fontColor(AppTheme.currentTextPrimary).maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
      if (item.subtitle && item.title) {
        Text(item.subtitle).fontSize(12).fontColor(AppTheme.currentTextSecondary).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      if (item.category || item.tags.length || item.published) {
        Text([item.category, item.tags.join(' · '), item.published].filter(value => !!value).join('  /  '))
          .fontSize(11).fontColor(AppTheme.currentTextMuted).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      Row({ space: 8 }) {
        Text(`↑ ${item.seeders}`).fontSize(12).fontColor(AppTheme.success)
        Text(`↓ ${item.leechers}`).fontSize(12).fontColor(AppTheme.danger)
        Text(`完成 ${item.completers}`).fontSize(12).fontColor(AppTheme.currentTextMuted).layoutWeight(1).maxLines(1)
        if (this.detailLink(item)) {
          SearchChip({ label: '详情', selected: false, action: () => this.openDetail(item) })
        }
        if (this.selecting) {
          SearchChip({ label: this.selectedKeys.includes(item.resourceKey) ? '已选' : '选择',
            selected: this.selectedKeys.includes(item.resourceKey), action: () => this.toggleSelection(item) })
        } else {
          SearchChip({ label: '推送', selected: true, action: () => {
            this.batch = [item];
            this.openPanel(SearchPanel.Push);
          } })
        }
      }.width('100%')
    }.width('100%').alignItems(HorizontalAlign.Start).padding(14).borderRadius(14).backgroundColor(AppTheme.currentCardBackground)
    .gesture(LongPressGesture().onAction(() => this.openDetail(item)))
  }

  @Builder
  private resourceView() {
    Row({ space: 8 }) {
      if (this.searching) {
        LoadingProgress().width(16).height(16).color(AppTheme.currentAccent)
      }
      Text(`${this.status} · ${this.sorted.length}/${this.results.length} 条`).fontSize(13)
        .fontColor(AppTheme.currentTextSecondary).layoutWeight(1).maxLines(2)
      if (this.messages.length) {
        Text(`记录 ${this.messages.length}`).fontColor(AppTheme.currentAccent).fontSize(13).padding(6)
          .onClick(() => this.openPanel(SearchPanel.Messages))
      }
      if (this.searching) {
        SearchChip({ label: '停止', selected: false, action: () => this.stop() })
      }
      if (this.sorted.length || this.selecting) {
        SearchChip({ label: this.selecting ? '取消多选' : '多选', selected: this.selecting, action: () => {
          if (this.selecting) this.endSelection();
          else this.selecting = true;
        } })
      }
    }.width('100%')
    if (this.error) {
      Text(`${this.error} · 点击重试`).fontSize(13).fontColor(AppTheme.danger).onClick(() => this.submit(this.resourceQuery))
    }
    if (this.results.length) {
      Row({ space: 8 }) {
        Scroll() {
          Row({ space: 8 }) {
            ForEach(SORT_FIELDS, (field: string) => {
              SearchChip({ label: this.sortField === field ? `${field} ${this.ascending ? '↑' : '↓'}` : field, selected: this.sortField === field, action: () => this.sortBy(field) })
            }, (field: string) => field)
          }
        }.layoutWeight(1).scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).align(Alignment.Start)
        SearchChip({ label: this.filters.count ? `筛选 ${this.filters.count}` : '筛选', selected: !!this.filters.count, action: () => this.openPanel(SearchPanel.Filters) })
      }.width('100%')
    }
    if (this.selecting) {
      Row({ space: 8 }) {
        SearchChip({ label: '全选结果', action: () => {
          this.selectedKeys = Array.from(new Set<string>(this.sorted.map(item => item.resourceKey)));
        } })
        SearchChip({ label: '清空', action: () => this.selectedKeys = [] })
        Blank()
        SearchChip({ label: '推送 ' + this.selectedKeys.length + ' 条', selected: true,
          disabled: !this.selectedKeys.length, action: () => this.openBatch() })
      }.width('100%')
    }
    if (!this.sorted.length && !this.searching && !this.error) {
      Text(this.filters.count ? '没有符合筛选条件的资源' : '未找到相关资源').fontColor(AppTheme.currentTextMuted)
        .fontSize(14).margin({ top: 44 })
      if (this.filters.count) {
        SearchChip({ label: '重置筛选', selected: false, action: () => {
          this.filters = new ResourceFilter();
          this.updateResults();
        } })
      }
    }
    ListRefresh({ refresh: async (): Promise<void> => { this.submit(this.resourceQuery); } }) {
    List({ space: 10, scroller: this.scroller }) {
      ForEach(this.sorted.slice(0, this.limit), (item: SearchTorrent) => {
        ListItem() {
          this.torrentCard(item)
        }.swipeAction({ start: this.searchSwipeStart(item), end: this.searchSwipeEnd(item), edgeEffect: SwipeEdgeEffect.Spring })
      }, (item: SearchTorrent, index: number) => `${this.resourceSerial}:${item.siteId}:${item.tid}:${item.title}:${index}`)
    }.width('100%').layoutWeight(1).onReachEnd(() => {
      if (this.limit < this.sorted.length) {
        this.limit += 50;
      }
    })
    }
  }

  build() {
    Column({ space: 12 }) {
      if (!this.ready) {
        LoadingView()
      } else {
        this.header()
        if (this.resourceMode && this.restoring) {
          LoadingView()
        } else if (this.resourceMode && this.resourceQuery) {
          this.resourceView()
        } else if (!this.resourceMode && this.mediaQuery) {
          this.mediaView()
        } else {
          this.historyView()
        }
      }
    }.width('100%').height('100%').backgroundColor(AppTheme.currentBackground)
    .padding({ top: SafeArea.topPadding, left: 16, right: 16, bottom: SafeArea.bottomPadding + 8 })
    .bindSheet(this.panelVisible, this.sheet(), { radius: AppTheme.sheetRadius,
      height: SheetSize.FIT_CONTENT, showClose: false, backgroundColor: AppTheme.currentCardBackground, onDisappear: () => this.panelVisible = false
    })
  }
}
