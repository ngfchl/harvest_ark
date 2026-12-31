import { API } from '../common/Api';
import { AppConfig } from '../common/AppConfig';
import { AppTheme } from '../common/AppTheme';
import { Http } from '../common/Http';
import { ImageProxy } from '../common/ImageProxy';
import { SafeArea } from '../common/SafeArea';
import { ScreenshotService, ScreenshotTarget } from '../common/Screenshot';
import { MediaDetailSheet, MediaPoster } from '../components/MediaDetailSheet';
import { ActionLink } from '../components/PageControls';
import { MediaSummary, uniqueMedia } from '../model/Media';
import { DoubanItem, MediaItem } from '../model/Models';
import { searchRows } from '../model/SearchModels';
import { AppState } from '../state/AppState';
import { ListSwipeAction } from '../components/ListInteractions';

type DoubanParser = (row: Record<string, Object>) => DoubanItem;

class Feed {
  title: string;
  path: string;
  query: Record<string, string>;
  parser: DoubanParser | null;
  pageSize: number;
  paginated: boolean;

  constructor(title: string, path: string, parser: DoubanParser | null = null,
    query: Record<string, string> = { 'page': '1' }, pageSize: number = 20, paginated: boolean = true) {
    this.title = title;
    this.path = path;
    this.query = query;
    this.parser = parser;
    this.pageSize = pageSize;
    this.paginated = paginated;
  }

  cacheKey(): string {
    return `${this.path}?${Object.keys(this.query).sort().map(key => `${key}=${this.query[key]}`).join('&')}`;
  }

  async fetch(page: number = 1): Promise<MediaSummary[]> {
    const query: Record<string, string> = {};
    Object.keys(this.query).forEach(key => query[key] = this.query[key]);
    if (this.paginated && page > 1) {
      if (this.path === API.DOUBAN_HOT) {
        query['page_start'] = String((page - 1) * this.pageSize);
      } else if (this.path === API.DOUBAN_RANK) {
        query['start'] = String((page - 1) * this.pageSize);
      } else {
        query['page'] = String(page);
      }
    }
    const path = this.path === API.DOUBAN_TOP250 ? `${this.path}/${(page - 1) * this.pageSize}` : this.path;
    const rows = searchRows(await Http.get<Object>(path, this.path === API.DOUBAN_TOP250 ? {} : query));
    if (this.parser) {
      return rows.map(this.parser).filter(item => !!item.title).map(MediaSummary.douban);
    }
    const kind = this.path.endsWith('/tvs') ? 'tv' : 'movie';
    return MediaItem.fromList(rows).filter(item => !!item.title).map(item => MediaSummary.tmdb(item, kind));
  }
}

const TMDB_FEEDS: Feed[] = [
  new Feed('正在热映', API.TMDB_PLAYING_MOVIES),
  new Feed('热门电影', API.TMDB_POPULAR_MOVIES),
  new Feed('即将上映', API.TMDB_UPCOMING_MOVIES),
  new Feed('高分电影', API.TMDB_TOP_MOVIES),
  new Feed('今日播出', API.TMDB_AIRING_TODAY),
  new Feed('正在播出', API.TMDB_ON_THE_AIR),
  new Feed('热门剧集', API.TMDB_POPULAR_TVS),
  new Feed('高分剧集', API.TMDB_TOP_TVS)
];

class Shelf {
  private static nextId: number = 0;
  id: number = ++Shelf.nextId;
  items: MediaSummary[] = [];
  failed: boolean = false;
  error: string = '';
  loading: boolean = true;
  loadingMore: boolean = false;
  page: number = 1;
  hasMore: boolean = false;
}

const DOUBAN_TAGS: string[] = ['热门', '豆瓣高分', '最新', '动作', '喜剧'];
const DOUBAN_RANKS: Record<string, string> = { '1': '电影榜', '2': '剧集榜' };

@Component
export struct NewsPage {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  @StorageLink('tmdbEnabled') @Watch('sourcesChanged') tmdbEnabled: boolean = false;
  @StorageLink('doubanEnabled') @Watch('sourcesChanged') doubanEnabled: boolean = false;
  @State currentTab: number = 0;
  @State tmdb: Shelf[] = [];
  @State douban: Shelf[] = [];
  @State showDetail: boolean = false;
  @State refreshing: boolean = false;
  @State doubanTag: string = DOUBAN_TAGS[0];
  @State doubanRankType: string = '1';
  private selected: MediaSummary = new MediaSummary();
  private static sourceKey: string = '';
  private static cached: Map<string, MediaSummary[]> = new Map();
  private tmdbScroller: Scroller = new Scroller();
  private doubanScroller: Scroller = new Scroller();
  private screenshotTarget: ScreenshotTarget = new ScreenshotTarget('harvest-news-content', this.tmdbScroller);
  private loadSerial: number = 0;
  private disposed: boolean = false;
  private sessionRevision: number = AppState.I.sessionRevision;

  private static clearCache(): void {
    NewsPage.cached.clear();
    NewsPage.sourceKey = '';
  }

  aboutToAppear(): void {
    ScreenshotService.register(0, this.screenshotTarget);
    Http.addSessionCleanup(NewsPage.clearCache);
    const key = JSON.stringify([AppState.I.sessionRevision, AppConfig.baseUrl, AppState.I.auth.user?.username, ImageProxy.getProxy()]);
    if (key !== NewsPage.sourceKey) {
      NewsPage.cached.clear();
      NewsPage.sourceKey = key;
    }
    this.currentTab = this.tmdbEnabled ? 0 : 1;
    if (this.tmdbEnabled || this.doubanEnabled) this.load(this.currentTab);
  }

  private sourcesChanged(): void {
    if (this.currentTab === 0 && !this.tmdbEnabled && this.doubanEnabled) this.switchTab(1);
    if (this.currentTab === 1 && !this.doubanEnabled && this.tmdbEnabled) this.switchTab(0);
  }

  aboutToDisappear(): void {
    ScreenshotService.unregister(0, this.screenshotTarget);
    this.disposed = true;
  }

  private feeds(tab: number): Feed[] {
    if (tab === 0) return TMDB_FEEDS;
    return [
      new Feed('正在热映', API.DOUBAN_NOW_PLAYING, DoubanItem.fromNowPlaying, {}, 20, false),
      new Feed(`${this.doubanTag}电影`, API.DOUBAN_HOT, DoubanItem.fromHot,
        { 'category': 'movie', 'tag': this.doubanTag, 'page_start': '0', 'page_limit': '20' }),
      new Feed(`${this.doubanTag}剧集`, API.DOUBAN_HOT, DoubanItem.fromHot,
        { 'category': 'tv', 'tag': this.doubanTag, 'page_start': '0', 'page_limit': '20' }),
      new Feed('豆瓣 Top250', API.DOUBAN_TOP250, DoubanItem.fromTop, {}, 25),
      new Feed(DOUBAN_RANKS[this.doubanRankType] ?? '豆瓣排行榜', API.DOUBAN_RANK, DoubanItem.fromRank,
        { 'type_id': this.doubanRankType, 'start': '0', 'limit': '100' }, 100)
    ];
  }

  private async load(tab: number): Promise<void> {
    const serial = ++this.loadSerial;
    const feeds = this.feeds(tab);
    const shelves = feeds.map(feed => {
      const shelf = new Shelf();
      shelf.items = NewsPage.cached.get(feed.cacheKey()) ?? [];
      shelf.page = Math.max(1, Math.ceil(shelf.items.length / feed.pageSize));
      shelf.hasMore = feed.paginated && shelf.items.length >= feed.pageSize;
      shelf.loading = false;
      return shelf;
    });
    if (tab === 0) {
      this.tmdb = shelves;
    } else {
      this.douban = shelves;
    }
    await Promise.all(feeds.map((feed, index) => this.fetchShelf(tab, feed, index, 1, false, serial)));
    if (!this.disposed && serial === this.loadSerial && this.currentTab === tab) {
      this.refreshing = false;
    }
  }

  private async fetchShelf(tab: number, feed: Feed, index: number, page: number = 1,
    append: boolean = false, serial: number = this.loadSerial): Promise<void> {
    const target = tab === 0 ? this.tmdb : this.douban;
    const old = target[index];
    if (old && (old.loading || old.loadingMore)) return;
    const pending = new Shelf();
    pending.items = old?.items ?? [];
    pending.loading = !append;
    pending.loadingMore = append;
    target[index] = pending;
    // ArkUI 以行标识复用节点，异步完成时必须提交新的行实例。
    const shelf = new Shelf();
    shelf.items = append && old ? old.items.slice() : [];
    shelf.page = append && old ? old.page : 1;
    shelf.hasMore = append && old ? old.hasMore : false;
    try {
      const rows = await feed.fetch(page);
      if (this.disposed || this.sessionRevision !== AppState.I.sessionRevision || serial !== this.loadSerial || this.currentTab !== tab) return;
      const combined = uniqueMedia(append ? shelf.items.concat(rows) : rows);
      const hasNew = !append || combined.length > shelf.items.length;
      shelf.items = combined;
      shelf.page = page;
      shelf.hasMore = feed.paginated && hasNew && rows.length >= feed.pageSize &&
        (feed.path !== API.DOUBAN_TOP250 || page < 10);
      shelf.error = '';
      NewsPage.cached.set(feed.cacheKey(), combined);
    } catch {
      if (!append) shelf.items = NewsPage.cached.get(feed.cacheKey()) ?? [];
      shelf.failed = !append;
      shelf.error = append ? '加载更多失败，点击重试' : '加载失败 · 重试';
    }
    if (!this.disposed && serial === this.loadSerial && this.currentTab === tab) {
      shelf.loading = false;
      shelf.loadingMore = false;
      target[index] = shelf;
    }
  }

  private switchTab(index: number): void {
    if (this.currentTab !== index) {
      this.loadSerial++;
      this.currentTab = index;
      this.screenshotTarget.scroller = index === 0 ? this.tmdbScroller : this.doubanScroller;
      this.refreshing = false;
      const shelves = index === 0 ? this.tmdb : this.douban;
      if (!shelves.length || shelves.some(shelf => shelf.loading || shelf.loadingMore)) {
        this.load(index);
      }
    }
  }

  private changeDoubanTag(tag: string): void {
    if (this.doubanTag === tag) return;
    this.doubanTag = tag;
    this.douban = [];
    if (this.currentTab === 1) this.load(1);
  }

  private changeDoubanRank(type: string): void {
    if (this.doubanRankType === type) return;
    this.doubanRankType = type;
    this.douban = [];
    if (this.currentTab === 1) this.load(1);
  }

  @Builder
  private tabItem(label: string, index: number) {
    Text(label).fontSize(14).fontWeight(this.currentTab === index ? FontWeight.Bold : FontWeight.Medium)
      .fontColor(this.currentTab === index ? AppTheme.currentAccent : AppTheme.currentTextMuted)
      .textAlign(TextAlign.Center).layoutWeight(1).height('100%').borderRadius(AppTheme.radiusButton)
      .backgroundColor(this.currentTab === index ? AppTheme.currentCardBackground : Color.Transparent)
      .onClick(() => this.switchTab(index))
  }

  @Builder
  private posterSwipeStart(item: MediaSummary) {
    ListSwipeAction('详情', false, false, () => {
      this.selected = item;
      this.showDetail = true;
    })
  }

  @Builder
  private posterSwipeEnd(item: MediaSummary) {
    ListSwipeAction('搜资源', false, false, () => {
      this.showDetail = false;
      this.getUIContext().getRouter().pushUrl({ url: 'pages/SearchPage', params: { 'keyword': item.title } as Record<string, Object> });
    })
  }

  @Builder
  private poster(item: MediaSummary) {
    Column({ space: 6 }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        MediaPoster({ url: item.poster, douban: item.source === '豆瓣', cookie: item.cookie, w: 110, h: 160 })
        if (item.rating) {
          Text(`★ ${item.rating}`).fontWeight(FontWeight.Bold).fontSize(11).fontColor(Color.White)
            .backgroundColor('#CC0F172A').borderRadius(6).padding({ left: 6, right: 6, top: 3, bottom: 3 })
            .margin({ top: 6, right: 6 })
        }
      }.width(110).height(160)
      Text(item.title).width(110).fontSize(13).fontWeight(FontWeight.Medium).fontColor(AppTheme.currentTextPrimary)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(item.source === '豆瓣' ? item.overview || item.date : item.date).fontSize(11)
        .fontColor(AppTheme.currentTextMuted).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width(110)
    }.width(110).alignItems(HorizontalAlign.Start)
    .onClick(() => {
      this.selected = item;
      this.showDetail = true;
    })
  }

  @Builder
  private shelfContent(feed: Feed, shelf: Shelf, index: number) {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Column().height(16).width(3).borderRadius(2).backgroundColor(AppTheme.currentAccent)
        Text(feed.title).fontSize(16).fontWeight(FontWeight.Bold).fontColor(AppTheme.currentTextPrimary)
        Blank()
        if (shelf.loading) {
          LoadingProgress().height(20).width(20).color(AppTheme.currentAccent)
        } else if (shelf.loadingMore) {
          LoadingProgress().height(20).width(20).color(AppTheme.currentAccent)
        } else if (shelf.failed || !shelf.items.length) {
          Text(shelf.error || (shelf.failed ? '加载失败 · 重试' : '暂无数据 · 刷新')).fontSize(12).padding(6)
            .fontColor(shelf.failed ? AppTheme.danger : AppTheme.currentTextMuted)
            .onClick(() => {
              this.fetchShelf(this.currentTab, feed, index, 1, false, this.loadSerial);
            })
        } else {
          Text(`${shelf.items.length} 部`).fontSize(12).fontColor(AppTheme.currentTextMuted)
          if (shelf.hasMore) {
            Text('加载更多').fontSize(12).fontColor(AppTheme.currentAccent).padding(6)
              .onClick(() => this.fetchShelf(this.currentTab, feed, index, shelf.page + 1, true, this.loadSerial))
          }
        }
      }.width('100%').padding({ left: 16, right: 16 }).height(32)
      if (shelf.items.length) {
        List({ space: 12 }) {
          ForEach(shelf.items, (item: MediaSummary) => {
            ListItem() {
              this.poster(item)
            }.swipeAction({ start: this.posterSwipeStart(item), end: this.posterSwipeEnd(item), edgeEffect: SwipeEdgeEffect.Spring })
          }, (item: MediaSummary, position: number) => `${item.id}:${position}`)
        }.listDirection(Axis.Horizontal).scrollBar(BarState.Off).padding({ left: 16, right: 16 })
        .height(210).width('100%')
      } else if (shelf.loading) {
        Row({ space: 12 }) {
          ForEach([0, 1, 2], (position: number) => {
            Column().height(160).layoutWeight(1).backgroundColor(AppTheme.currentBorder).borderRadius(10)
          })
        }.width('100%').padding({ left: 16, right: 16 })
      }
      if (shelf.error && shelf.items.length && !shelf.failed) {
        Text(shelf.error).fontSize(12).fontColor(AppTheme.danger).padding({ left: 16, right: 16 })
          .onClick(() => this.fetchShelf(this.currentTab, feed, index, shelf.page + 1, true, this.loadSerial))
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  private shelves(feeds: Feed[], scroller: Scroller) {
    List({ space: 12, scroller: scroller }) {
      ForEach(this.currentTab === 0 ? this.tmdb : this.douban, (shelf: Shelf, index: number) => {
        ListItem() {
          this.shelfContent(feeds[index], shelf, index)
        }
      }, (shelf: Shelf) => String(shelf.id))
    }.id('harvest-news-content').width('100%').layoutWeight(1).scrollBar(BarState.Auto)
    .contentEndOffset(80 + SafeArea.bottomPadding)
  }

  @Builder
  private doubanControls() {
    Column({ space: 8 }) {
      Row({ space: 6 }) {
        Text('标签').fontSize(13).fontColor(AppTheme.currentTextSecondary)
        Scroll() {
          Row({ space: 6 }) {
            ForEach(DOUBAN_TAGS, (tag: string) => {
              ActionLink({ label: tag, inline: true, selected: this.doubanTag === tag, action: () => this.changeDoubanTag(tag) })
            }, (tag: string) => `tag-${tag}`)
          }
        }.layoutWeight(1).scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off)
      }.width('100%')
      Row({ space: 6 }) {
        Text('榜单').fontSize(13).fontColor(AppTheme.currentTextSecondary)
        ForEach(Object.keys(DOUBAN_RANKS), (type: string) => {
          ActionLink({ label: DOUBAN_RANKS[type], grow: true, selected: this.doubanRankType === type,
            action: () => this.changeDoubanRank(type) }).layoutWeight(1).width('100%')
        }, (type: string) => `rank-${type}`)
      }.width('100%')
    }.width('100%').padding({ left: 16, right: 16, top: 4, bottom: 4 })
  }

  @Builder
  private mediaDetailSheet() {
    MediaDetailSheet({
      find: (name: string) => {
        this.showDetail = false;
        this.getUIContext().getRouter().pushUrl({ url: 'pages/SearchPage',
          params: { 'keyword': name, 'media': true } as Record<string, Object> });
      },
      media: this.selected, close: () => this.showDetail = false,
      search: (keyword: string) => {
        this.showDetail = false;
        this.getUIContext().getRouter().pushUrl({
          url: 'pages/SearchPage', params: { 'keyword': keyword } as Record<string, Object>
        });
      }
    })
  }

  build() {
    Column({ space: 8 }) {
      Row() {
        if (this.tmdbEnabled) {
          this.tabItem('TMDB', 0)
        }
        if (this.doubanEnabled) {
          this.tabItem('豆瓣', 1)
        }
      }.width('86%').height(40).padding(3).borderRadius(AppTheme.radiusButton).backgroundColor(AppTheme.currentBorder)
      .margin({ top: 6 })
      Refresh({ refreshing: $$this.refreshing }) {
        if (this.currentTab === 0) {
          this.shelves(TMDB_FEEDS, this.tmdbScroller)
        } else {
          Column() {
            this.doubanControls()
            this.shelves(this.feeds(1), this.doubanScroller)
          }.width('100%').height('100%')
        }
      }.onRefreshing(() => this.load(this.currentTab)).layoutWeight(1).width('100%')
    }.width('100%').height('100%')
    .bindSheet(this.showDetail, this.mediaDetailSheet(), { radius: AppTheme.sheetRadius,
      height: SheetSize.FIT_CONTENT, showClose: false, backgroundColor: AppTheme.currentCardBackground, onDisappear: () => this.showDetail = false
    })
  }
}
