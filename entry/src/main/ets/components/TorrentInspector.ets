import { AppTheme } from '../common/AppTheme';
import { SafeArea } from '../common/SafeArea';
import { Http } from '../common/Http';
import { API } from '../common/Api';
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
  @Event close: () => void = () => {};
  @Event operate: () => void = () => {};
  @Local detail: TorrentDetail | null = null;
  @Local tab: number = 0;
  @Local loading: boolean = false;
  @Local error: string = '';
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
      if (this.serial === serial) this.detail = new TorrentDetail(raw);
    } catch {
      if (this.serial === serial) this.error = '详情读取失败，请重试';
    } finally {
      if (this.serial === serial) this.loading = false;
    }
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
    }.width('100%').constraintSize({ maxHeight: SafeArea.sheetBodyHeight(224) }).align(Alignment.TopStart)
  }

  build() {
    Column({ space: 10 }) {
      FormHeader({ title: '种子详情', actionLabel: '关闭', close: this.close })
      TabStrip({ labels: ['概览', '文件', 'Tracker'], active: this.tab, select: i => this.tab = i })
      if (this.error) {
        Text(this.error).fontSize(13).fontColor(AppTheme.danger)
      }
      if (this.tab === 0) {
        this.overview()
      } else if (this.tab === 1 && this.detail?.files.length) {
        List({ space: 12 }) {
          Repeat<TorrentFile>(this.detail!.files).each((row: RepeatItem<TorrentFile>) => {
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
        }.width('100%').constraintSize({ maxHeight: SafeArea.sheetBodyHeight(224) })
      } else if (this.tab === 2 && this.detail?.trackers.length) {
        List({ space: 12 }) {
          ForEach(this.detail!.trackers, (tracker: TorrentTracker) => {
            ListItem() {
              Column({ space: 5 }) {
                TorrentField({ label: tracker.status, value: tracker.host })
                if (tracker.message) {
                  Text(tracker.message).fontSize(13).fontColor(AppTheme.currentTextMuted)
                }
              }.width('100%').alignItems(HorizontalAlign.Start)
            }
          }, (tracker: TorrentTracker, i: number) => i + ':' + tracker.host + tracker.status + tracker.message)
        }.width('100%').constraintSize({ maxHeight: SafeArea.sheetBodyHeight(224) })
      } else if (!this.loading && !this.error) {
        Text(this.tab === 1 ? '未返回文件，可重试' : '未返回 Tracker，可重试')
          .fontSize(14).fontColor(AppTheme.currentTextSecondary).padding(12)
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
