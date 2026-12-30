import { LengthMetrics } from '@kit.ArkUI';
import { API } from '../common/Api';
import { AppTheme } from '../common/AppTheme';
import { Http, HttpError } from '../common/Http';
import { SafeArea } from '../common/SafeArea';
import { Downloader, ModelsSafe } from '../model/Models';
import { searchRows, SearchTorrent } from '../model/SearchModels';
import { DownloadCategory, tagNames, TorrentPush, uniqueTags } from '../model/TorrentPush';
import { SearchChip, SearchToggle, SheetHeader } from './SearchSheets';

@Component
export struct PushTorrentSheet {
  initialDownloader: Downloader | null = null;
  torrent: SearchTorrent | null = null;
  siteId: string = '';
  close: () => void = () => {};
  @State downloaders: Downloader[] = [];
  @State selected: Downloader | null = null;
  @State draft: TorrentPush = new TorrentPush();
  @State tags: string[] = [];
  @State categories: DownloadCategory[] = [];
  @State loading: boolean = false;
  @State sending: boolean = false;
  @State error: string = '';
  @State defaultPath: string = '';
  private sequence: number = 0;
  private pathEdited: boolean = false;

  aboutToAppear(): void {
    if (this.torrent) {
      this.draft = TorrentPush.fromResult(this.torrent, this.siteId);
    }
    if (this.initialDownloader) {
      this.select(this.initialDownloader);
    } else {
      this.loadDownloaders();
    }
  }

  aboutToDisappear(): void {
    this.sequence++;
  }

  private async loadDownloaders(): Promise<void> {
    const serial = ++this.sequence;
    this.loading = true;
    this.error = '';
    try {
      const raw = await Http.get<Object>(API.DOWNLOADER_LIST);
      if (serial === this.sequence) {
        this.downloaders = searchRows(raw).map(Downloader.fromJson).filter(item => !!item.id && item.isActive);
      }
    } catch {
      if (serial === this.sequence) {
        this.error = '下载器列表加载失败';
      }
    } finally {
      if (serial === this.sequence) {
        this.loading = false;
      }
    }
  }

  private select(downloader: Downloader): void {
    const serial = ++this.sequence;
    this.selected = downloader;
    this.error = '';
    this.tags = [];
    this.categories = [];
    this.defaultPath = '';
    this.pathEdited = false;
    this.draft.category = '';
    this.draft.savePath = '';
    const id = encodeURIComponent(downloader.id);
    Http.get<Record<string, Object>>(API.downloaderPreferences(id), { 'with_status': 'true' }).then(prefs => {
      if (serial === this.sequence && prefs) {
        this.defaultPath = ModelsSafe.str(prefs, ['save_path', 'download-dir', 'download_dir']);
        if (!this.pathEdited) {
          this.draft.savePath = this.defaultPath;
        }
      }
    }).catch(() => {});
    Http.get<Object>(`${API.DOWNLOADER_TAGS}/${id}`).then(raw => {
      if (serial === this.sequence) {
        this.tags = tagNames(raw);
      }
    }).catch(() => {});
    Http.get<Object>(`${API.DOWNLOADER_CATEGORY}/${id}`).then(raw => {
      if (serial === this.sequence) {
        this.categories = DownloadCategory.parse(raw);
      }
    }).catch(() => {});
  }

  private async push(): Promise<void> {
    const target = this.selected;
    if (this.sending || !target || !target.id || !this.draft.valid) {
      return;
    }
    this.sending = true;
    this.error = '';
    const serial = ++this.sequence;
    try {
      await Http.post<Object>(`${API.PUSH_TORRENT_URL}/${encodeURIComponent(target.id)}`,
        this.draft.payload(target.clientType === 'qbittorrent'));
      if (serial === this.sequence) {
        this.getUIContext().getPromptAction().showToast({ message: `已推送至 ${target.name}` });
        this.close();
      }
    } catch (error) {
      if (serial === this.sequence) {
        this.error = error instanceof HttpError ? error.detail : '推送失败，请检查下载器连接';
      }
    } finally {
      if (serial === this.sequence) {
        this.sending = false;
      }
    }
  }

  private toggleTag(tag: string): void {
    const tags = uniqueTags(this.draft.tags);
    this.draft.tags = (tags.includes(tag) ? tags.filter(value => value !== tag) : tags.concat([tag])).join(', ');
  }

  @Builder
  private field(label: string, value: string, placeholder: string, change: (text: string) => void) {
    Column({ space: 6 }) {
      Text(label).fontSize(13).fontColor(AppTheme.currentTextSecondary)
      TextInput({ text: value, placeholder: placeholder }).fontSize(14).height(42)
        .backgroundColor(AppTheme.currentBackground).fontColor(AppTheme.currentTextPrimary).onChange(change)
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  @Builder
  private selector() {
    if (this.loading) {
      LoadingProgress().width(32).height(32)
    } else if (!this.downloaders.length) {
      Text(this.error || '暂无启用的下载器').fontSize(14).fontColor(AppTheme.currentTextSecondary)
      Button('重新加载').onClick(() => this.loadDownloaders())
        .type(ButtonType.Normal)
        .borderRadius(AppTheme.radiusButton)
    } else {
      List({ space: 10 }) {
        ForEach(this.downloaders, (item: Downloader) => {
          ListItem() {
            Row({ space: 12 }) {
              Text(item.name || `下载器 ${item.id}`).fontSize(15).fontWeight(FontWeight.Medium)
                .fontColor(AppTheme.currentTextPrimary).layoutWeight(1)
              Text(item.clientType === 'transmission' ? 'Transmission' : 'qBittorrent')
                .fontColor(AppTheme.currentTextSecondary).fontSize(12)
              Text('›').fontColor(AppTheme.currentAccent).fontSize(22)
            }.width('100%').padding(16).backgroundColor(AppTheme.currentBackground).borderRadius(AppTheme.radiusCard)
            .onClick(() => this.select(item))
          }
        }, (item: Downloader) => item.id)
      }.layoutWeight(1).width('100%')
    }
  }

  @Builder
  private form() {
    Row() {
      Text(this.selected?.name || '下载器').layoutWeight(1).fontColor(AppTheme.currentTextPrimary).fontWeight(FontWeight.Medium)
      if (!this.initialDownloader) {
        SearchChip({ label: '更换', selected: false, action: () => {
          this.sequence++;
          this.selected = null;
          this.error = '';
        } })
      }
    }.width('100%').enabled(!this.sending)
    Scroll() {
      Column({ space: 14 }) {
        if (this.torrent) {
          if (this.draft.siteId && !this.draft.requiresSite && !!this.torrent.url && !this.torrent.url.startsWith('magnet:')) {
            SearchToggle({ label: '由站点生成下载链接', checked: this.draft.generateUrl, change: value => this.draft.generateUrl = value })
          }
        } else {
          this.field('种子链接', this.draft.url, '输入 HTTP(S) 或磁力链接', text => this.draft.url = text)
        }
        this.field('分类', this.draft.category, '使用默认分类', text => this.draft.category = text)
        if (this.categories.length) {
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(6), cross: LengthMetrics.vp(6) } }) {
            ForEach(this.categories, (category: DownloadCategory) => {
              SearchChip({ label: category.name, selected: this.draft.category === category.name, action: () => {
                this.draft.category = this.draft.category === category.name ? '' : category.name;
                this.pathEdited = !!(this.draft.category && category.path);
                this.draft.savePath = this.pathEdited ? category.path : this.defaultPath;
              } })
            }, (category: DownloadCategory) => category.name)
          }.width('100%')
        }
        this.field('保存路径', this.draft.savePath, '使用下载器默认目录', text => {
          this.pathEdited = true;
          this.draft.savePath = text;
        })
        this.field('标签', this.draft.tags, '多个标签以逗号分隔', text => this.draft.tags = text)
        if (this.tags.length) {
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(6), cross: LengthMetrics.vp(6) } }) {
            ForEach(this.tags, (tag: string) => {
              SearchChip({ label: tag, selected: uniqueTags(this.draft.tags).includes(tag), action: () => this.toggleTag(tag) })
            }, (tag: string) => tag)
          }.width('100%')
        }
        this.field('重命名', this.draft.rename, '保留原名称', text => this.draft.rename = text)
        SearchToggle({ label: '添加后暂停', checked: this.draft.paused, change: value => this.draft.paused = value })
        SearchToggle({ label: '跳过校验', checked: this.draft.skipChecking, change: value => this.draft.skipChecking = value })
        if (this.selected?.clientType === 'qbittorrent') {
          SearchToggle({ label: '自动管理种子', checked: this.draft.autoManagement, change: value => this.draft.autoManagement = value })
          SearchToggle({ label: '按顺序下载', checked: this.draft.sequential, change: value => this.draft.sequential = value })
        }
      }.width('100%').enabled(!this.sending)
    }.layoutWeight(1).align(Alignment.TopStart)
    if (this.error || (!this.draft.valid && (this.torrent || this.draft.url))) {
      Text(this.error || '缺少有效的下载链接或站点种子编号').fontSize(13).fontColor(AppTheme.danger).maxLines(3)
    }
    Button(this.sending ? '正在推送…' : '确认推送').width('100%').height(44).backgroundColor(AppTheme.currentAccent)
      .enabled(!this.sending && this.draft.valid).onClick(() => this.push())
      .type(ButtonType.Normal)
      .borderRadius(AppTheme.radiusButton)
  }

  build() {
    Column({ space: 14 }) {
      SheetHeader(this.selected ? '推送种子' : '选择下载器', this.close)
      if (this.torrent) {
        Text(this.torrent.title).width('100%').fontSize(13).fontColor(AppTheme.currentTextSecondary)
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      if (!this.selected) {
        this.selector()
      } else {
        this.form()
      }
    }.width('100%').height('100%').padding({ left: 20, right: 20, top: 12, bottom: SafeArea.bottomPadding + 12 })
    .backgroundColor(AppTheme.currentCardBackground)
  }
}
