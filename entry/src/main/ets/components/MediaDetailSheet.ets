import { FrameCallback } from '@kit.ArkUI';
import { AppTheme } from '../common/AppTheme';
import { Http } from '../common/Http';
import { DoubanImageLoader } from '../common/DoubanImageLoader';
import { SafeArea } from '../common/SafeArea';
import { MediaDetails, MediaSummary } from '../model/Media';
import { ActionLink } from './PageControls';

@Component
export struct MediaPoster {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  @Prop @Watch('reset') url: string = '';
  @Prop @Watch('reset') cookie: string = '';
  @Prop @Watch('reset') douban: boolean = false;
  @Prop w: number = 106;
  @Prop h: number = 156;
  @State failed: boolean = false;
  @State pixel: PixelMap | null = null;
  private serial: number = 0;

  aboutToAppear(): void { this.reset(); }

  aboutToDisappear(): void { this.serial++; }

  private reset(): void {
    const serial = ++this.serial;
    this.failed = false;
    this.pixel = null;
    if (!this.douban || !this.url) return;
    DoubanImageLoader.load(this.url, this.cookie).then(pixel => {
      if (serial !== this.serial) return;
      this.pixel = pixel;
      this.failed = !pixel;
    }).catch(() => {
      if (serial === this.serial) this.failed = true;
    });
  }

  build() {
    Stack() {
      if (this.url && !this.failed && (!this.douban || this.pixel)) {
        if (this.douban && this.pixel) {
          Image(this.pixel).width('100%').height('100%').objectFit(ImageFit.Cover)
        } else {
          Image(this.url).width('100%').height('100%').objectFit(ImageFit.Cover)
            .onError(() => this.failed = true)
        }
      } else if (!this.failed && this.douban && this.url) {
        LoadingProgress().width(Math.min(24, this.w / 3)).height(Math.min(24, this.w / 3))
      } else {
        Text(this.w < 60 ? '—' : '暂无图片').fontSize(12).fontColor(AppTheme.currentTextMuted)
      }
    }.width(this.w).height(this.h).backgroundColor(AppTheme.currentSurface).borderRadius(9).clip(true)
  }
}

class MediaFrame {
  media: MediaSummary;
  details: MediaDetails;
  failed: boolean;
  offset: number;
  limit: number;

  constructor(media: MediaSummary, details: MediaDetails, failed: boolean, offset: number, limit: number) {
    this.media = media;
    this.details = details;
    this.failed = failed;
    this.offset = offset;
    this.limit = limit;
  }
}

@Component
export struct MediaDetailSheet {
  media: MediaSummary = new MediaSummary();
  close: () => void = () => {};
  search: (keyword: string) => void = () => {};
  find: (name: string) => void = () => {};
  @State current: MediaSummary = new MediaSummary();
  @State details: MediaDetails = new MediaDetails();
  @State loading: boolean = false;
  @State failed: boolean = false;
  @State depth: number = 0;
  @State limit: number = 20;
  private history: MediaFrame[] = [];
  private scroller: Scroller = new Scroller();
  private serial: number = 0;

  aboutToAppear(): void {
    this.current = this.media;
    this.load();
  }

  aboutToDisappear(): void {
    this.serial++;
  }

  private async load(): Promise<void> {
    const serial = ++this.serial;
    const item = this.current;
    this.failed = false;
    this.details = MediaDetails.fromJson({}, item);
    this.loading = !!item.endpoint;
    if (!item.endpoint) return;
    try {
      const raw = await Http.get<Record<string, Object>>(item.endpoint);
      if (serial !== this.serial) return;
      if (!raw || typeof raw !== 'object' || Array.isArray(raw) || !Object.keys(raw).length) {
        this.failed = true;
      } else {
        const cookie = String((raw as Record<string, Object>)['cookie'] ?? '');
        if (cookie) {
          this.current.cookie = cookie;
          item.cookie = cookie;
        }
        this.details = MediaDetails.fromJson(raw, item);
      }
    } catch {
      if (serial === this.serial) this.failed = true;
    } finally {
      if (serial === this.serial) this.loading = false;
    }
  }

  private open(item: MediaSummary): void {
    if (!item.endpoint) {
      this.find(item.title);
      return;
    }
    this.history.push(new MediaFrame(this.current, this.details, this.failed || this.loading,
      this.scroller.currentOffset()?.yOffset ?? 0, this.limit));
    if (this.history.length > 24) this.history.shift();
    this.depth = this.history.length;
    this.limit = 20;
    this.current = item;
    this.scroller.scrollTo({ xOffset: 0, yOffset: 0 });
    this.load();
  }

  private back(): void {
    const previous = this.history.pop();
    if (!previous) return;
    const serial = ++this.serial;
    this.current = previous.media;
    this.details = previous.details;
    this.depth = this.history.length;
    this.limit = previous.limit;
    this.failed = previous.failed;
    this.loading = false;
    this.getUIContext().postFrameCallback(new RestoreScroll(this.scroller, previous.offset, () => serial === this.serial));
  }

  @Builder
  private info(label: string, value: () => string) {
    if (value()) {
      Row({ space: 12 }) {
        Text(label).fontColor(AppTheme.currentTextMuted).fontSize(13).width(48)
        Text(value()).fontColor(AppTheme.currentTextPrimary).fontSize(14).layoutWeight(1)
      }.width('100%').alignItems(VerticalAlign.Top)
    }
  }

  @Builder
  private related(title: string, items: MediaSummary[]) {
    if (items.length) {
      Text(title).fontSize(16).fontWeight(FontWeight.Bold).fontColor(AppTheme.currentTextPrimary)
      ForEach(items.slice(0, this.limit), (item: MediaSummary) => {
        Row({ space: 10 }) {
          if (item.poster) {
            MediaPoster({ url: item.poster, douban: item.source === '豆瓣', cookie: item.cookie, w: 42, h: 60 })
          }
          Column({ space: 4 }) {
            Text(item.title).fontSize(14).fontWeight(FontWeight.Medium).fontColor(AppTheme.currentTextPrimary)
            if (item.date || item.overview || item.kind === 'movie' || item.kind === 'tv') {
              Text([item.kind === 'person' ? item.overview : item.label, item.date].filter(v => !!v).join(' · '))
                .fontSize(12).fontColor(AppTheme.currentTextSecondary).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
            }
          }.alignItems(HorizontalAlign.Start).layoutWeight(1)
          Text(item.endpoint ? '详情 ›' : '搜索 ›').fontColor(AppTheme.currentAccent).fontSize(13)
        }.width('100%').padding(12).constraintSize({ minHeight: 46 }).backgroundColor(AppTheme.currentSurface)
        .borderRadius(12).onClick(() => this.open(item))
      }, (item: MediaSummary) => this.current.key + '/' + item.key)
      if (this.limit < items.length) {
        ActionLink({ label: `查看更多（剩余 ${items.length - this.limit}）`, action: () => this.limit += 20 })
      }
    }
  }

  build() {
    Column({ space: 12 }) {
      Row({ space: 10 }) {
        if (this.depth) {
          ActionLink({ label: '‹ 返回', inline: true, action: () => this.back() })
        }
        Text(this.current.label).fontSize(15).fontColor(AppTheme.currentAccent).fontWeight(FontWeight.Bold).layoutWeight(1)
        Text('关闭').fontSize(14).fontColor(AppTheme.currentTextSecondary).padding(10).onClick(this.close)
      }.width('100%')
      Scroll(this.scroller) {
        Column({ space: 12 }) {
          Row({ space: 16 }) {
            MediaPoster({ url: this.details.poster || this.current.poster, douban: this.current.source === '豆瓣', cookie: this.current.cookie })
            Column({ space: 8 }) {
              if (this.current.seriesTitle) {
                Text(this.current.keyword).fontSize(13).fontColor(AppTheme.currentAccent)
              }
              Text(this.details.title || this.current.title).fontSize(20).fontWeight(FontWeight.Bold)
                .fontColor(AppTheme.currentTextPrimary)
              if (this.details.original && this.details.original !== (this.details.title || this.current.title)) {
                Text(this.details.original).fontSize(13).fontColor(AppTheme.currentTextSecondary)
              }
              if (this.details.rating || this.current.rating) {
                Text(`★ ${this.details.rating || this.current.rating}`).fontColor(AppTheme.warning)
                  .fontWeight(FontWeight.Bold).fontSize(16)
              }
              Text([this.details.date || this.current.date, this.details.duration].filter(part => !!part).join('  ·  '))
                .fontSize(13).fontColor(AppTheme.currentTextSecondary)
            }.layoutWeight(1).alignItems(HorizontalAlign.Start)
          }.width('100%')
          if (this.loading) {
            LoadingProgress().height(24).width(24).alignSelf(ItemAlign.Center)
          } else if (this.failed) {
            Text('未能获取完整详情，点击重试').fontSize(13).fontColor(AppTheme.danger)
              .padding({ top: 10, bottom: 10 }).onClick(() => this.load())
          }
          if (this.current.kind === 'person') {
            this.info('职业', () => this.details.department)
            this.info('生日', () => [this.details.birthday, this.details.deathday ? `逝世 ${this.details.deathday}` : '']
              .filter(value => !!value).join(' · '))
            this.info('出生地', () => this.details.placeOfBirth)
          } else {
            this.info('类型', () => this.details.genres)
            this.info('地区', () => this.details.regions)
            this.info(this.current.kind === 'tv' ? '主创' : '导演', () => this.details.creators)
            this.info('主演', () => this.details.cast)
          }
          if (this.details.tagline) {
            Text(this.details.tagline).fontColor(AppTheme.currentAccent).fontSize(14)
          }
          if (!this.loading || this.current.overview) {
            Text('简介').fontWeight(FontWeight.Bold).fontSize(16).fontColor(AppTheme.currentTextPrimary)
            Text(this.details.summary || (this.current.kind === 'person' ? '' : this.current.overview) || '暂无简介')
              .fontSize(14).lineHeight(23).fontColor(AppTheme.currentTextSecondary).copyOption(CopyOptions.InApp)
          }
          ForEach([this.current.key + String(this.loading)], (key: string) => {
            this.related(this.current.kind === 'season' ? '剧集列表' : '分季信息', this.details.parts)
            this.related('演职人员', this.details.persons)
            this.related('代表作品', this.details.knownFor)
          }, (key: string) => key)
          if (!this.loading && !this.failed && !this.details.parts.length && this.current.source === 'TMDB' &&
            (this.current.kind === 'season' || this.current.kind === 'tv')) {
            Text(this.current.kind === 'season' ? '暂无剧集信息' : '暂无分季信息').fontSize(14).fontColor(AppTheme.currentTextMuted)
          }
        }.width('100%').alignItems(HorizontalAlign.Start)
      }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(182) }).width('100%').align(Alignment.TopStart)
      Button(this.current.kind === 'person' ? '搜索人物与作品' :
        this.current.kind === 'season' ? '搜索本季资源' : this.current.kind === 'episode' ? '搜索本集资源' : '搜索资源')
        .width('100%').height(44).backgroundColor(AppTheme.currentAccent).onClick(() => {
          if (this.current.kind === 'person') this.find(this.current.title);
          else this.search(this.current.resourceKeyword);
        })
        .type(ButtonType.Normal)
        .borderRadius(AppTheme.radiusButton)
    }.width('100%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).backgroundColor(AppTheme.currentCardBackground)
    .padding({ left: 20, right: 20, top: 8, bottom: SafeArea.bottomPadding + 12 })
  }
}

class RestoreScroll extends FrameCallback {
  private scroller: Scroller;
  private offset: number;
  private valid: () => boolean;

  constructor(scroller: Scroller, offset: number, valid: () => boolean) {
    super();
    this.scroller = scroller;
    this.offset = offset;
    this.valid = valid;
  }

  onFrame(): void {
    if (this.valid()) this.scroller.scrollTo({ xOffset: 0, yOffset: this.offset });
  }
}
