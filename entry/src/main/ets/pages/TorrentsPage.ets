import { router, promptAction } from '@kit.ArkUI';
import { Http } from '../common/Http';
import { API } from '../common/Api';
import { WsClient } from '../common/WsClient';
import { Torrent } from '../model/Models';
import { AppTheme } from '../common/AppTheme';
import { EmptyView, ErrorView, LoadingView, formatSize, formatSpeed, formatRatio } from '../components/Widgets';
import { SafeArea } from '../common/SafeArea';

/** 操作菜单结果（showActionMenu 回调） */
interface ActionMenuResult {
  index: number;
}

/** 状态颜色，对应 torrent_list_status.dart */
class StatusColor {
  static readonly downloading = '#60A5FA';
  static readonly seeding = '#4ADE80';
  static readonly waiting = '#FBBF24';
  static readonly stopped = '#9CA3AF';
  static readonly error = '#EF4444';
}

/** 状态筛选，对应 TorrentFilter 枚举 */
enum TorrentFilter {
  All = 0, Downloading = 1, Seeding = 2, Waiting = 3, Stopped = 4, ErrorFilter = 5
}

/** 状态 → 颜色/标签（对应 statusColor） */
function statusColor(t: Torrent): string {
  if (t.error !== 0) {
    return StatusColor.error;
  }
  switch (t.status) {
    case 4:
    case 3:
      return StatusColor.downloading;
    case 6:
    case 5:
      return StatusColor.seeding;
    case 1:
    case 2:
      return StatusColor.waiting;
    default:
      return StatusColor.stopped;
  }
}

function statusLabel(t: Torrent): string {
  switch (t.status) {
    case 0: return '已停止';
    case 1: return '等待校验';
    case 2: return '校验中';
    case 3: return '等待下载';
    case 4: return '下载中';
    case 5: return '等待做种';
    case 6: return '做种中';
    default: return '已停止';
  }
}

/** 剩余时间格式化（对应 _etaText） */
function etaText(t: Torrent): string {
  if (t.leftUntilDone <= 0 || t.rateDownload <= 0) {
    return '';
  }
  const seconds = Math.floor(t.leftUntilDone / t.rateDownload);
  if (seconds < 60) {
    return `${seconds}s`;
  }
  if (seconds < 3600) {
    return `${Math.floor(seconds / 60)}m ${seconds % 60}s`;
  }
  if (seconds < 86400) {
    return `${Math.floor(seconds / 3600)}h ${Math.floor((seconds % 3600) / 60)}m`;
  }
  return `${Math.floor(seconds / 86400)}d ${Math.floor((seconds % 86400) / 3600)}h`;
}

/** 种子卡片（1:1 复刻 TorrentTile）：状态点+名称+进度条+速度+信息行 */
@ComponentV2
struct TorrentTile {
  @Require @Param torrent: Torrent;

  build() {
    Column({ space: 8 }) {
      // 名称行：状态点 + 名称
      Row({ space: 10 }) {
        Circle({ width: 8, height: 8 })
          .fill(statusColor(this.torrent))
        Text(this.torrent.name.length > 0 ? this.torrent.name : '(无名称)')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.currentTextPrimary)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .alignItems(VerticalAlign.Top)
      .width('100%')

      // 进度条 + 百分比
      Row({ space: 8 }) {
        Stack({ alignContent: Alignment.Start }) {
          Column()
            .width('100%')
            .height(4)
            .borderRadius(3)
            .backgroundColor(AppTheme.currentBorder)
          Column()
            .width(`${Math.min(100, Math.max(0, this.torrent.percentDone * 100))}%`)
            .height(4)
            .borderRadius(3)
            .backgroundColor(statusColor(this.torrent))
        }
        .width('100%')
        .layoutWeight(1)

        Text(`${(Math.min(1, Math.max(0, this.torrent.percentDone)) * 100).toFixed(1)}%`)
          .fontSize(10)
          .fontColor(AppTheme.currentTextMuted)
      }
      .width('100%')

      // 数据行：大小 + 速度 + 分享率
      Row({ space: 12 }) {
        Text(formatSize(this.torrent.sizeWhenDone))
          .fontSize(11)
          .fontColor(AppTheme.currentTextMuted)
        Row({ space: 3 }) {
          Text('↓')
            .fontSize(11)
            .fontColor(this.torrent.rateDownload > 0 ? StatusColor.downloading : AppTheme.currentTextMuted)
          Text(formatSpeed(this.torrent.rateDownload))
            .fontSize(11)
            .fontColor(this.torrent.rateDownload > 0 ? StatusColor.downloading : AppTheme.currentTextMuted)
        }
        Row({ space: 3 }) {
          Text('↑')
            .fontSize(11)
            .fontColor(this.torrent.rateUpload > 0 ? StatusColor.seeding : AppTheme.currentTextMuted)
          Text(formatSpeed(this.torrent.rateUpload))
            .fontSize(11)
            .fontColor(this.torrent.rateUpload > 0 ? StatusColor.seeding : AppTheme.currentTextMuted)
        }
        Blank()
        Text(`R ${formatRatio(this.torrent.uploadRatio)}`)
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.torrent.uploadRatio >= 1.0 ? StatusColor.seeding : AppTheme.currentTextMuted)
      }
      .width('100%')

      // 信息行：tracker 标签 + 状态 + ETA
      Row({ space: 6 }) {
        if (this.torrent.trackerHost.length > 0) {
          Text(this.torrent.trackerHost)
            .fontSize(9)
            .fontColor(AppTheme.currentTextMuted)
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .borderRadius(6)
            .backgroundColor(AppTheme.currentSurface)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: '45%' })
        }
        Text(statusLabel(this.torrent))
          .fontSize(9)
          .fontColor(statusColor(this.torrent))
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .borderRadius(6)
          .backgroundColor(AppTheme.tint(statusColor(this.torrent), '1A'))
        if (etaText(this.torrent).length > 0) {
          Text(`⏱ ${etaText(this.torrent)}`)
            .fontSize(9)
            .fontColor(AppTheme.currentTextMuted)
        }
        Blank()
      }
      .width('100%')
    }
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .borderRadius(12)
    .backgroundColor(AppTheme.currentCardBackground)
    .border({ width: 0.5, color: AppTheme.currentBorder })
    .width('100%')
  }
}

/**
 * 种子管理页（1:1 对应 torrents/torrent_list_page.dart 移动端）：
 * 从下载器卡片进入，HTTP 全量 + WS 实时刷新，支持状态筛选。
 */
@Entry
@ComponentV2
struct TorrentsPage {
  @Local torrents: Torrent[] = [];
  @Local loading: boolean = true;
  @Local error: string = '';
  @Local filter: TorrentFilter = TorrentFilter.All;
  @Local searchText: string = '';
  @Local wsConnected: boolean = false;
  // 种子操作底部菜单
  @Local menuVisible: boolean = false;
  @Local menuTorrent: Torrent | null = null;
  downloaderId: number = -1;
  downloaderName: string = '种子管理';
  private wsClient: WsClient | null = null;
  private refreshTimer: number = -1;

  aboutToAppear(): void {
    const params = router.getParams() as Record<string, Object> | undefined;
    if (params !== undefined && params !== null) {
      this.downloaderId = Number(params['id'] ?? -1);
      this.downloaderName = String(params['name'] ?? '种子管理');
    }
    this.load();
    this.connectWs();
  }

  aboutToDisappear(): void {
    if (this.wsClient !== null) {
      this.wsClient.disconnect();
      this.wsClient = null;
    }
    if (this.refreshTimer >= 0) {
      clearInterval(this.refreshTimer);
      this.refreshTimer = -1;
    }
  }

  /** 全量拉取：GET /api/option/downloaders/main/{id} */
  private async load(): Promise<void> {
    try {
      const raw = await Http.get<Object>(`${API.DOWNLOADER_MAIN}${this.downloaderId}`);
      if (raw !== null && typeof raw === 'object') {
        const data = raw as Record<string, Object>;
        const rawTorrents = data['torrents'];
        if (Array.isArray(rawTorrents)) {
          this.torrents = (rawTorrents as Array<Record<string, Object>>).map(Torrent.fromJson);
          this.error = '';
        }
      }
    } catch (e) {
      this.error = '连接失败';
    } finally {
      this.loading = false;
    }
  }

  private connectWs(): void {
    this.wsClient = new WsClient();
    this.wsClient.connect(API.DOWNLOADER_TORRENTS_WS, (data: Record<string, Object>) => {
      this.handleWsFrame(data);
    }, 1);
    // WS 间隙轮询兜底，保证列表持续最新
    this.refreshTimer = setInterval(() => {
      this.load();
    }, 10000) as number;
  }

  /** WS 帧：data 内含 torrents 全量快照 */
  private handleWsFrame(data: Record<string, Object>): void {
    if (data === null || typeof data !== 'object') {
      return;
    }
    const rawTorrents = data['torrents'];
    if (Array.isArray(rawTorrents)) {
      this.torrents = (rawTorrents as Array<Record<string, Object>>).map(Torrent.fromJson);
    }
  }

  /** 执行种子控制命令（对应 executeTorrentAction：POST control/{id}） */
  private async runAction(command: string, hash: string, extra: Record<string, Object> = {}): Promise<void> {
    try {
      const body: Record<string, Object> = {
        'command': command,
        'torrent_hashes': [hash]
      } as Record<string, Object>;
      for (const k of Object.keys(extra)) {
        body[k] = extra[k];
      }
      await Http.post<Object>(`${API.DOWNLOADER_CONTROL}${this.downloaderId}`, body);
      promptAction.showToast({ message: '操作成功' });
      this.load();
    } catch (e) {
      promptAction.showToast({ message: '操作失败' });
    }
  }

  /** 种子操作菜单：bindSheet 底部菜单（1:1 对应 torrent_context_menu.dart 常用项） */
  private showActionMenu(t: Torrent): void {
    this.menuTorrent = t;
    this.menuVisible = true;
  }

  /** 通用菜单行 */
  @Builder
  private menuRow(label: string, color: string, action: () => void) {
    Row() {
      Text(label)
        .fontSize(14)
        .fontColor(color)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .onClick(() => {
      this.menuVisible = false;
      action();
    })
  }

  /** 种子菜单 sheet 内容 */
  @Builder
  private torrentMenuSheet() {
    Column({ space: 2 }) {
      Text(this.menuTorrent !== null ? this.menuTorrent.name : '')
        .fontSize(13)
        .fontWeight(FontWeight.Bold)
        .fontColor(AppTheme.currentTextMuted)
        .padding({ left: 16, top: 14, bottom: 6 })
        .width('100%')
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      this.menuRow(this.menuTorrent !== null && this.menuTorrent.status === 0 ? '开始' : '暂停', AppTheme.currentAccent, () => {
        const cmd = this.menuTorrent !== null && this.menuTorrent.status === 0 ? 'resume' : 'pause';
        this.runAction(cmd, this.menuTorrent!.hashString);
      })
      this.menuRow('重查', AppTheme.currentTextPrimary, () => this.runAction('recheck', this.menuTorrent!.hashString))
      this.menuRow('删除', AppTheme.danger, () => {
        AlertDialog.show({
          title: '删除种子',
          message: `确定删除该种子？`,
          primaryButton: {
            value: '取消',
            action: () => {}
          },
          secondaryButton: {
            value: '删除',
            fontColor: AppTheme.danger,
            action: () => this.runAction('delete', this.menuTorrent!.hashString, { 'delete_files': false } as Record<string, Object>)
          }
        });
      })
    }
    .width('100%')
    .padding({ bottom: SafeArea.bottomPadding })
  }

  /** 状态筛选 + 名称搜索（对应 filteredTorrentsProvider） */
  private filtered(): Torrent[] {
    const query = this.searchText.trim().toLowerCase();
    let list: Torrent[] = this.torrents;
    if (query.length > 0) {
      list = list.filter(t => t.name.toLowerCase().includes(query));
    }
    switch (this.filter) {
      case TorrentFilter.Downloading:
        list = list.filter(t => t.status === 4 && t.error === 0);
        break;
      case TorrentFilter.Seeding:
        list = list.filter(t => t.status === 6 && t.error === 0);
        break;
      case TorrentFilter.Waiting:
        list = list.filter(t => (t.status === 1 || t.status === 2 || t.status === 3 || t.status === 5) && t.error === 0);
        break;
      case TorrentFilter.Stopped:
        list = list.filter(t => t.status === 0 && t.error === 0);
        break;
      case TorrentFilter.ErrorFilter:
        list = list.filter(t => t.error !== 0);
        break;
      default:
        break;
    }
    return list;
  }

  @Builder
  private filterChip(label: string, target: TorrentFilter) {
    Text(label)
      .fontSize(12)
      .fontWeight(this.filter === target ? FontWeight.Bold : FontWeight.Normal)
      .fontColor(this.filter === target ? '#FFFFFF' : AppTheme.currentTextSecondary)
      .padding({ left: 12, right: 12, top: 6, bottom: 6 })
      .borderRadius(AppTheme.radiusButton)
      .backgroundColor(this.filter === target ? AppTheme.currentAccent : AppTheme.currentSurface)
      .onClick(() => {
        this.filter = target;
      })
  }

  build() {
    Column({ space: 8 }) {
      // 顶部：返回 + 名称 + 连接状态 + 刷新
      Row({ space: 8 }) {
        Text('‹')
          .fontSize(22)
          .fontColor(AppTheme.currentTextPrimary)
          .onClick(() => router.back())
          .padding({ left: 8, right: 4 })
        Text(this.downloaderName)
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.currentTextPrimary)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Circle({ width: 8, height: 8 })
          .fill(this.wsConnected ? AppTheme.success : AppTheme.textDisabled)
        Text(`${this.filtered().length}`)
          .fontSize(12)
          .fontColor(AppTheme.currentTextMuted)
        Text('↻')
          .fontSize(18)
          .fontColor(AppTheme.currentTextSecondary)
          .onClick(() => this.load())
          .padding(8)
      }
      .width('100%')
      .padding({ left: 8, right: 12, top: 4, bottom: 4 })

      // 种子名称搜索
      TextInput({ placeholder: '搜索种子名称', text: this.searchText })
        .placeholderColor(AppTheme.currentTextMuted)
        .placeholderFont({ size: 12 })
        .fontSize(13)
        .height(34)
        .margin({ left: 8, right: 12 })
        .backgroundColor(AppTheme.currentCardBackground)
        .borderRadius(10)
        .onChange((value: string) => {
          this.searchText = value;
        })

      // 筛选条
      Scroll() {
        Row({ space: 8 }) {
          this.filterChip('全部', TorrentFilter.All)
          this.filterChip('下载中', TorrentFilter.Downloading)
          this.filterChip('做种中', TorrentFilter.Seeding)
          this.filterChip('等待中', TorrentFilter.Waiting)
          this.filterChip('已停止', TorrentFilter.Stopped)
          this.filterChip('错误', TorrentFilter.ErrorFilter)
        }
        .padding({ left: 12, right: 12 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .width('100%')

      // 列表区
      if (this.loading && this.torrents.length === 0) {
        LoadingView()
      } else if (this.error.length > 0 && this.torrents.length === 0) {
        Column({ space: 12 }) {
          ErrorView(this.error)
          Button('重试')
            .onClick(() => {
              this.loading = true;
              this.load();
            })
            .type(ButtonType.Normal)
            .borderRadius(AppTheme.radiusButton)
        }
      } else if (this.torrents.length === 0) {
        EmptyView('暂无种子')
      } else if (this.filtered().length === 0) {
        EmptyView('当前筛选无结果')
      } else {
        List({ space: 8 }) {
          ForEach(this.filtered(), (t: Torrent) => {
            ListItem() {
              TorrentTile({ torrent: t })
            }
            .onClick(() => this.showActionMenu(t))
          }, (t: Torrent) => `${t.hashString}-${t.percentDone.toFixed(3)}-${t.rateDownload}-${t.rateUpload}`)
        }
        .scrollBar(BarState.Auto)
        .padding({ left: 12, right: 12, bottom: 24 })
        .width('100%')
        .layoutWeight(1)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(AppTheme.currentBackground)
    .padding({ top: SafeArea.topPadding })
    .bindSheet(this.menuVisible, this.torrentMenuSheet(), { radius: AppTheme.sheetRadius,
      height: 260,
      dragBar: false,
      onDisappear: () => {
        this.menuVisible = false;
      }
    })
  }
}