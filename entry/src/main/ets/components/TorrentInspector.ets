import { AppTheme } from '../common/AppTheme';
import { SafeArea } from '../common/SafeArea';
import { Http } from '../common/Http';
import { API } from '../common/Api';
import { TrackerSiteMatcher } from '../model/TrackerSites';
import { Torrent } from '../model/Models';
import { TorrentDetail, TorrentFile, TorrentTracker } from '../model/TorrentDetail';
import { redactLog } from '../model/Redaction';
import { ActionLink, TabStrip } from './PageControls';
import { FormHeader } from './FormControls';
import { formatRatio, formatSize, formatSpeed } from './Widgets';

@ComponentV2
struct TorrentField {
  @Require @Param label: string;
  @Require @Param value: string;

  build() {
    if (this.value) {
      Column({ space: 3 }) {
        Text(this.label).fontSize(12).fontColor(AppTheme.currentTextMuted)
        Text(this.value).fontSize(14).fontColor(AppTheme.currentTextPrimary).wordBreak(WordBreak.BREAK_ALL)
          .copyOption(CopyOptions.LocalDevice)
      }.alignItems(HorizontalAlign.Start).width('100%')
    }
  }
}

@ComponentV2
export struct TorrentInspector {
  @Require @Param item: Torrent;
  @Require @Param deviceId: number;
  @Param wide: boolean = false;
  @Param matcher: TrackerSiteMatcher | null = null;
  @Event close: () => void = () => {};
  @Event operate: () => void = () => {};
  @Local detail: TorrentDetail | null = null;
  @Local tab: number = 0;
  @Local loading: boolean = false;
  @Local error: string = '';
  @Local filesLoading: boolean = false;
  @Local trackersLoading: boolean = false;
  @Local filesError: string = '';
  @Local trackersError: string = '';
  @Local files: TorrentFile[] = [];
  @Local trackers: TorrentTracker[] = [];
  @Local expandedTracker: number = -1;
  @Local panelHeight: number = 0;
  private serial: number = 0;
  private target: string = '';

  aboutToAppear(): void { this.load(); }
  aboutToDisappear(): void { this.serial++; }

  @Monitor('item', 'deviceId')
  changed(): void {
    if (this.target !== this.deviceId + ':' + this.item.identity) {
      this.tab = 0;
      this.detail = null;
      this.load();
    }
  }

  private async load(): Promise<void> {
    const serial = ++this.serial;
    this.target = this.deviceId + ':' + this.item.identity;
    this.loading = true;
    this.error = '';
    try {
      const hash = this.item.hashString || String(this.item.id);
      const raw = await Http.get<Record<string, Object>>(API.DOWNLOADER_TORRENT_DETAIL + '/' + this.deviceId, { 'hash': hash });
      if (this.serial !== serial) return;
      const detail = new TorrentDetail(raw);
      this.detail = detail;
      this.files = detail.files;
      this.trackers = detail.trackers;
    } catch (e) {
      if (this.serial === serial) this.error = (e as Error).message || '详情读取失败，请重试';
    } finally {
      if (this.serial === serial) this.loading = false;
    }
    this.loadFiles(serial);
    this.loadTrackers(serial);
  }

  private async loadFiles(existing: number = ++this.serial): Promise<void> {
    const serial = existing;
    if (this.serial !== serial || this.filesLoading) return;
    this.filesLoading = true;
    this.filesError = '';
    try {
      if (this.item.hashString) {
        const raw = await Http.get<Object>(API.DOWNLOADER_TORRENT_DETAIL + '/' + this.deviceId, {
          'hash': this.item.hashString, 'part': 'files'
        });
        if (this.serial === serial) {
          const parsed = new TorrentDetail(raw as Record<string, Object>);
          this.files = parsed.files;
        }
      } else if (!this.files.length) {
        this.filesError = '缺少种子哈希，请刷新种子列表';
      }
    } catch {
      if (this.serial === serial && !this.files.length) this.filesError = '文件列表读取失败，可重试';
    } finally {
      if (this.serial === serial) this.filesLoading = false;
    }
  }

  private async loadTrackers(existing: number = ++this.serial): Promise<void> {
    const serial = existing;
    if (this.serial !== serial || this.trackersLoading) return;
    this.trackersLoading = true;
    this.trackersError = '';
    try {
      const hash = this.item.hashString || String(this.item.id);
      const raw = await Http.get<Object>(API.DOWNLOADER_TORRENT_TRACKERS + '/' + this.deviceId, { 'hash': hash });
      if (this.serial === serial) {
        let parsed: TorrentDetail;
        if (Array.isArray(raw)) parsed = new TorrentDetail({ 'trackers': raw as Object });
        else if (raw && typeof raw === 'object') parsed = new TorrentDetail(raw as Record<string, Object>);
        else parsed = new TorrentDetail({});
        this.trackers = parsed.trackers;
        if (!parsed.trackers.length) this.trackersError = '下载器未返回 Tracker 信息';
      }
    } catch {
      if (this.serial === serial && !this.trackers.length) this.trackersError = 'Tracker 信息读取失败，可重试';
    } finally {
      if (this.serial === serial) this.trackersLoading = false;
    }
  }

  private selectTab(index: number): void {
    this.tab = index;
    if (index === 1 && !this.files.length) this.loadFiles();
    if (index === 2 && !this.trackers.length) this.loadTrackers();
  }

  @Builder
  private overview() {
    Scroll() {
      Column({ space: 12 }) {
        TorrentField({ label: '名称', value: this.item.name })
        TorrentField({ label: '进度 · 大小 · 分享率', value: (this.item.percentDone * 100).toFixed(1) + '% · ' +
          formatSize(this.item.sizeWhenDone) + ' · ' + formatRatio(this.item.uploadRatio) })
        TorrentField({ label: '下载 / 上传', value: '↓ ' + formatSpeed(this.item.rateDownload) + ' · ↑ ' + formatSpeed(this.item.rateUpload) })
        TorrentField({ label: '累计下载 / 上传', value: formatSize(this.item.downloadedEver) + ' · ' + formatSize(this.item.uploadedEver) })
        TorrentField({ label: '保存路径', value: this.detail?.path || this.item.downloadDir })
        TorrentField({ label: '分类', value: this.item.category })
        TorrentField({ label: '标签', value: this.item.labels.join('、') })
        TorrentField({ label: '哈希', value: this.item.hashString })
        TorrentField({ label: '错误', value: redactLog(this.item.errorString.replace(/(?:https?|udp):\/\/\S+/gi, '[Tracker]')) })
        if (this.item.magnet) {
          Text('磁力链接（长按复制）').fontColor(AppTheme.currentAccent).fontSize(13)
          Text(this.item.magnet).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            .fontSize(13).copyOption(CopyOptions.LocalDevice).fontColor(AppTheme.currentTextSecondary)
        }
      }.width('100%').alignItems(HorizontalAlign.Start).padding({ bottom: 6 })
    }.width('100%').constraintSize({ maxHeight: SafeArea.sheetBodyHeight(170) }).align(Alignment.TopStart)
      .onAreaChange((_: Area, area: Area) => {
        if (this.tab === 0 && Number(area.height) > 0) this.panelHeight = Number(area.height);
      })
  }

  build() {
    Column({ space: 10 }) {
      FormHeader({ title: '种子详情', actionLabel: '关闭', close: this.close })
      TabStrip({ labels: ['概览', '文件', 'Tracker'], active: this.tab, select: i => this.selectTab(i) })
      if (this.error) {
        Text(this.error).fontSize(13).fontColor(AppTheme.danger)
      }
      if (this.tab === 0) {
        this.overview()
      } else if (this.tab === 1 && this.files.length) {
        List({ space: 12 }) {
          Repeat<TorrentFile>(this.files).each((row: RepeatItem<TorrentFile>) => {
            ListItem() {
              Column({ space: 4 }) {
                Text(row.item.path).fontSize(14).fontColor(AppTheme.currentTextPrimary)
                  .wordBreak(WordBreak.BREAK_ALL).copyOption(CopyOptions.LocalDevice)
                Text(formatSize(row.item.size) + ' · ' + (100 * row.item.progress).toFixed(1) + '%')
                  .fontSize(12).fontColor(AppTheme.currentTextSecondary)
                Progress({ value: row.item.progress * 100, total: 100 }).color(AppTheme.currentAccent).width('100%')
              }.width('100%').alignItems(HorizontalAlign.Start)
            }
          }).virtualScroll()
        }.width('100%').height(this.panelHeight)
      } else if (this.tab === 2 && this.trackers.length) {
        List({ space: 12 }) {
          ForEach(this.trackers, (tracker: TorrentTracker, index: number) => {
            ListItem() {
              Column({ space: 5 }) {
                TorrentField({ label: tracker.status, value: tracker.host })
                if (this.matcher?.match(tracker.address || tracker.host)) {
                  Text('站点 · ' + this.matcher!.match(tracker.address || tracker.host)!.name)
                    .fontSize(13).fontColor(AppTheme.currentAccent)
                }
                ActionLink({ label: this.expandedTracker === index ? '隐藏地址' : '显示旧 Tracker 地址', inline: true,
                  action: () => this.expandedTracker = this.expandedTracker === index ? -1 : index })
                if (this.expandedTracker === index) {
                  Text(tracker.address || tracker.host).fontSize(12).fontColor(AppTheme.currentTextSecondary)
                    .wordBreak(WordBreak.BREAK_ALL).copyOption(CopyOptions.LocalDevice)
                }
                if (tracker.message) {
                  Text(tracker.message).fontSize(13).fontColor(AppTheme.currentTextMuted)
                }
              }.width('100%').alignItems(HorizontalAlign.Start)
            }
          }, (tracker: TorrentTracker, index: number) => index + ':' + tracker.host + tracker.status + tracker.message)
        }.width('100%').height(this.panelHeight)
      } else if (!this.loading) {
        Column({ space: 10 }) {
          Text(this.tab === 1 ? this.filesError || (this.filesLoading ? '正在读取文件…' : '下载器未返回文件') :
            this.trackersError || (this.trackersLoading ? '正在读取 Tracker…' : '下载器未返回 Tracker'))
            .fontSize(14).fontColor((this.tab === 1 ? this.filesError : this.trackersError) ? AppTheme.danger :
              AppTheme.currentTextSecondary).padding(12)
          if (this.tab === 1 && this.filesError) {
            ActionLink({ label: '重试文件列表', inline: true, action: () => this.loadFiles() })
          }
          if (this.tab === 2 && this.trackersError) {
            ActionLink({ label: '重试 Tracker', inline: true, action: () => this.loadTrackers() })
          }
        }.width('100%').height(this.panelHeight)
      } else {
        Column() {
          LoadingProgress().width(28).height(28).color(AppTheme.currentAccent)
        }.width('100%').height(this.panelHeight).justifyContent(FlexAlign.Center)
      }
      Row({ space: 10 }) {
        ActionLink({ label: this.loading ? '读取中…' : this.error ? '重试' : '刷新详情', inline: true,
          disabled: this.loading, action: () => this.load() })
        Blank()
        ActionLink({ label: '种子操作', inline: true, selected: true, action: this.operate })
      }.width('100%')
    }.width('100%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).backgroundColor(AppTheme.currentCardBackground)
    .padding({ left: 16, right: 16, top: 10, bottom: this.wide ? 12 : SafeArea.bottomPadding + 12 })
  }
}
