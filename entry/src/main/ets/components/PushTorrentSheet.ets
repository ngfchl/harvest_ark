import { LengthMetrics } from '@kit.ArkUI';
import { API } from '../common/Api';
import { AppTheme } from '../common/AppTheme';
import { Http } from '../common/Http';
import { SafeArea } from '../common/SafeArea';
import { TorrentPushService } from '../common/TorrentPushService';
import { Downloader, ModelsSafe, SiteInfo } from '../model/Models';
import { searchRows, SearchTorrent } from '../model/SearchModels';
import { DownloadCategory, PushSource, tagNames, TorrentPush, uniqueTags } from '../model/TorrentPush';
import { FormField, FormHeader, FormSelect } from './FormControls';
import { SearchChip, SearchToggle } from './SearchSheets';

@Component
export struct PushTorrentSheet {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  initialDownloader: Downloader | null = null;
  resources: SearchTorrent[] = [];
  sites: SiteInfo[] = [];
  confirmed: (keys: string[]) => void = () => {};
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
  @State remaining: PushSource[] = [];
  @State manualText: string = '';
  @State manualSites: SiteInfo[] = [];
  @State origin: number = 0;
  @State issues: string[] = [];
  @State progress: string = '';
  private service: TorrentPushService = new TorrentPushService();
  private alive: boolean = true;
  private sequence: number = 0;
  private pathEdited: boolean = false;
  private leave: () => void = () => {
    this.alive = false;
    this.sequence++;
    this.service.cancel();
  };

  aboutToAppear(): void {
    Http.addSessionCleanup(this.leave);
    if (this.resources.length) {
      this.remaining = this.resources.map(item => PushSource.result(item, this.sites));
      if (this.resources.length === 1) this.draft.tags = this.resources[0].tags.join(', ');
    } else {
      Http.get<Object>(API.MYSITE_LIST, { 'cached': 'true' }).then(raw => {
        if (this.alive) this.manualSites = searchRows(raw).map(SiteInfo.fromJson).filter(s => s.id > 0);
      }).catch(() => {});
    }
    if (this.initialDownloader) this.select(this.initialDownloader);
    else this.loadDownloaders();
  }

  aboutToDisappear(): void {
    Http.removeSessionCleanup(this.leave);
    this.leave();
  }

  private manual(text: string, origin: number): void {
    this.manualText = text;
    this.origin = origin;
    this.remaining = PushSource.manual(text, this.manualSites[origin - 1]);
    this.error = '';
    this.issues = [];
  }

  private summary(): string {
    return this.remaining.length === 1 ? this.remaining[0].title :
      '已选 ' + this.remaining.length + ' 条 · ' + new Set<string>(this.remaining.map(row => row.site)).size + ' 个站点';
  }

  private validation(): string {
    const invalid = this.remaining.find(row => !!row.problem);
    return invalid ? invalid.title + ' · ' + invalid.problem : '';
  }

  private async push(): Promise<void> {
    const target = this.selected;
    if (this.sending || !this.alive || !target || !this.remaining.length || this.validation()) return;
    this.sending = true;
    this.error = '';
    this.issues = [];
    const serial = ++this.sequence;
    const rows = this.remaining.slice();
    const total = rows.length;
    try {
      const report = await this.service.submit(target, this.draft, rows, partial => {
        if (serial !== this.sequence) return;
        const done = new Set<string>(partial.confirmed);
        this.progress = '已确认 ' + done.size + ' / ' + total;
        this.remaining = rows.filter(row => !done.has(row.key));
        if (!this.resources.length) this.manualText = this.remaining.map(row => row.input).join('\n');
        else this.confirmed(partial.confirmed);
      });
      if (serial !== this.sequence) return;
      if (this.remaining.length) {
        this.issues = report.issues.slice();
        this.error = '成功 ' + report.confirmed.length + ' 条，剩余 ' + this.remaining.length + ' 条未确认';
        return;
      }
      this.getUIContext().getPromptAction().showToast({ message: '已推送 ' + total + ' 条至 ' + target.name });
      this.close();
    } catch (e) {
      if (serial === this.sequence) this.error = (e as Error).message || '推送失败，请核对下载器';
    } finally {
      if (serial === this.sequence) {
        this.sending = false;
        this.progress = '';
      }
    }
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

  private toggleTag(tag: string): void {
    const tags = uniqueTags(this.draft.tags);
    this.draft.tags = (tags.includes(tag) ? tags.filter(value => value !== tag) : tags.concat([tag])).join(', ');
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
      }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(245) }).width('100%')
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
        if (!this.resources.length) {
          FormField({ label: '种子链接或编号', value: this.manualText, multiline: true, hint: '每行一条，编号和详情链接需指定站点',
            change: text => this.manual(text, this.origin) })
          FormSelect({ label: '来源站点', values: ['直接使用下载链接'].concat(this.manualSites.map(s =>
            s.nickname || s.name || s.site)), selectedIndex: this.origin, change: i => this.manual(this.manualText, i) })
        } else if (this.remaining.length === 1) {
          if (this.remaining[0].mandatory) {
            Text('此站点由服务器生成下载链接').fontColor(AppTheme.currentTextSecondary).fontSize(13).width('100%')
          } else if (this.remaining[0].site && this.remaining[0].tid && this.remaining[0].input &&
            !this.remaining[0].input.toLowerCase().startsWith('magnet:')) {
            SearchToggle({ label: '由站点生成下载链接', checked: this.remaining[0].generate, change: value => {
              this.remaining[0].generate = value;
              this.remaining = this.remaining.slice();
            } })
          }
        } else {
          Text('按来源站点分别处理，以下选项应用到全部选中资源。')
            .fontColor(AppTheme.currentTextSecondary).fontSize(13).width('100%')
        }
        if (this.issues.length) {
          ForEach(this.issues, (issue: string) => {
            Text(issue).width('100%').fontSize(13).fontColor(AppTheme.danger)
          }, (issue: string, index: number) => index + ':' + issue)
        }
        FormField({ label: '分类', value: this.draft.category, hint: '使用默认分类', change: text => this.draft.category = text })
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
        FormField({ label: '保存路径', value: this.draft.savePath, hint: '使用下载器默认目录', change: text => {
          this.pathEdited = true;
          this.draft.savePath = text;
        } })
        FormField({ label: '标签', value: this.draft.tags, hint: '多个标签以逗号分隔', change: text => this.draft.tags = text })
        if (this.tags.length) {
          Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(6), cross: LengthMetrics.vp(6) } }) {
            ForEach(this.tags, (tag: string) => {
              SearchChip({ label: tag, selected: uniqueTags(this.draft.tags).includes(tag), action: () => this.toggleTag(tag) })
            }, (tag: string) => tag)
          }.width('100%')
        }
        if (this.selected?.clientType === 'qbittorrent' && this.remaining.length <= 1) {
          FormField({ label: '重命名', value: this.draft.rename, hint: '保留原名称', change: text => this.draft.rename = text })
        }
        SearchToggle({ label: '添加后暂停', checked: this.draft.paused, change: value => this.draft.paused = value })
        if (this.selected?.clientType === 'qbittorrent') {
          SearchToggle({ label: '跳过校验', checked: this.draft.skipChecking, change: value => this.draft.skipChecking = value })
          SearchToggle({ label: '自动管理种子', checked: this.draft.autoManagement, change: value => this.draft.autoManagement = value })
          SearchToggle({ label: '按顺序下载', checked: this.draft.sequential, change: value => this.draft.sequential = value })
        }
      }.width('100%').enabled(!this.sending)
    }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(296) }).align(Alignment.TopStart)
    if (this.error || this.validation()) {
      Text(this.error || this.validation()).fontSize(13).fontColor(AppTheme.danger).maxLines(2)
    }
    Button(this.sending ? this.progress || '正在推送…' : (this.issues.length ? '重试剩余 ' : '确认推送 ') +
      this.remaining.length + ' 条').width('100%').height(44).backgroundColor(AppTheme.currentAccent)
      .enabled(!this.sending && this.remaining.length > 0 && !this.validation()).onClick(() => this.push())
      .type(ButtonType.Normal)
      .borderRadius(AppTheme.radiusButton)
  }

  build() {
    Column({ space: 12 }) {
      FormHeader({ title: this.selected ? '推送种子' : '选择下载器', close: () => {
        if (!this.sending) this.close();
      } }).enabled(!this.sending)
      if (this.resources.length && this.remaining.length) {
        Text(this.summary()).width('100%').fontSize(13).fontColor(AppTheme.currentTextSecondary)
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      if (!this.selected) {
        this.selector()
      } else {
        this.form()
      }
    }.width('100%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight })
    .padding({ left: 20, right: 20, top: 12, bottom: SafeArea.bottomPadding + 12 })
    .backgroundColor(AppTheme.currentCardBackground)
  }
}
