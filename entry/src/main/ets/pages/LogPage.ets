import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import { systemShare } from '@kit.ShareKit';
import { API } from '../common/Api';
import { AccessControl } from '../common/AccessControl';
import { AppTheme } from '../common/AppTheme';
import { Clipboard } from '../common/Clipboard';
import { Http, HttpError, HttpLineStream } from '../common/Http';
import { Logger, LogLine } from '../common/Logger';
import { SafeArea } from '../common/SafeArea';
import { PageBar, confirmAction } from '../components/PageControls';
import { LoadingView } from '../components/Widgets';
import { logKey, mergeLogs, logRetryDelay, LOG_CACHE_LIMIT, LOG_RETRY_LIMIT } from '../model/LogStream';
import { redactLog } from '../model/Redaction';
import { ListRefresh, ListSwipeAction, performSwipeAction } from '../components/ListInteractions';

type JsonMap = Record<string, Object>;

@Component
struct LogActionButton {
  @Prop label: string = '';
  @Prop selected: boolean = false;
  @Prop danger: boolean = false;
  @Prop disabled: boolean = false;
  @Prop inline: boolean = false;
  @Prop emphasized: boolean = false;
  action: () => void = () => {};

  build() {
    Button(this.label, { type: ButtonType.Normal })
      .height(30)
      .width(this.inline ? 'auto' : '100%')
      .constraintSize({ minWidth: 44 })
      .padding({ left: 10, right: 10 })
      .fontSize(12)
      .fontWeight(this.selected || this.emphasized ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.selected ? AppTheme.onAccent : this.danger ? AppTheme.danger :
        this.emphasized ? AppTheme.currentAccent : AppTheme.currentTextSecondary)
      .backgroundColor(this.selected ? AppTheme.currentAccent : this.danger ? AppTheme.dangerLight :
        this.emphasized ? AppTheme.accentLight : AppTheme.currentSurface)
      .responseRegion(AppTheme.touchRegion(30))
      .enabled(!this.disabled)
      .opacity(this.disabled ? 0.45 : 1)
      .onClick(this.action)
      .borderRadius(AppTheme.radiusButton)
  }
}

@Component
struct LogSegment {
  @Prop labels: string[] = [];
  @Prop active: number = 0;
  select: (index: number) => void = () => {};

  build() {
    Row({ space: 3 }) {
      ForEach(this.labels, (label: string, index: number) => {
        Button(label, { type: ButtonType.Normal })
          .height(28)
          .layoutWeight(1)
          .padding({ left: 2, right: 2 })
          .fontSize(12)
          .fontWeight(this.active === index ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.active === index ? AppTheme.onAccent : AppTheme.currentTextSecondary)
          .backgroundColor(this.active === index ? AppTheme.currentAccent : Color.Transparent)
          .responseRegion(AppTheme.touchRegion(28))
          .onClick(() => this.select(index))
          .borderRadius(AppTheme.radiusButton)
      }, (label: string) => label)
    }.width('100%').padding(3).borderRadius(8).backgroundColor(AppTheme.currentSurface)
  }
}

@Entry
@Component
struct LogPage {
  @State source: number = 0;
  @State level: number = 0;
  @State query: string = '';
  @State rows: LogLine[] = [];
  @State busy: boolean = false;
  @State paused: boolean = false;
  @State error: string = '';
  @State older: boolean = false;
  @State following: boolean = true;
  @State unread: number = 0;
  @State fontSize: number = 12;
  @State status: string = '连接中';
  @State paging: boolean = false;
  @State optionsExpanded: boolean = false;
  private levels: string[] = ['全部', 'DEBUG', 'INFO', 'WARN', 'ERROR'];
  private serial: number = 0;
  private timer: number = -1;
  private scrollTimer: number = -1;
  private visible: boolean = false;
  private keyword: string = '';
  private stream: HttpLineStream | null = null;
  private retry: number = 0;
  private cache: LogLine[] = [];
  private scroller: ListScroller = new ListScroller();

  onPageShow(): void {
    if (!AccessControl.enterPage(this.getUIContext())) return;
    this.visible = true;
    this.restart();
  }

  onPageHide(): void {
    this.visible = false;
    this.stop();
  }

  aboutToDisappear(): void {
    this.visible = false;
    this.stop();
  }

  private stop(): void {
    this.serial++;
    if (this.timer >= 0) clearTimeout(this.timer);
    if (this.scrollTimer >= 0) clearTimeout(this.scrollTimer);
    this.timer = -1;
    this.scrollTimer = -1;
    this.stream?.cancel();
    this.stream = null;
    this.busy = false;
    this.paging = false;
  }

  private restart(): void {
    this.stop();
    this.cache = [];
    this.rows = [];
    this.older = false;
    this.retry = 0;
    this.error = '';
    this.unread = 0;
    this.following = true;
    this.keyword = this.query.trim().toLowerCase();
    this.paused = false;
    this.connect();
  }

  private matches(line: LogLine): boolean {
    return (!this.level || line.level === this.levels[this.level] ||
      (this.level === 3 && line.level === 'WARNING')) &&
      line.text.toLowerCase().includes(this.keyword);
  }

  private update(next: LogLine[], prepend: boolean = false): void {
    const previous = new Set<string>(this.rows.map(line => logKey(line)));
    this.cache = mergeLogs(this.cache, next, prepend);
    if (this.cache.length > LOG_CACHE_LIMIT) {
      this.cache = this.cache.slice(prepend ? 0 : -LOG_CACHE_LIMIT, prepend ? LOG_CACHE_LIMIT : undefined);
      this.older = true;
    }
    this.rows = this.cache.filter(line => this.matches(line));
    if (!prepend) {
      if (this.following) this.bottom();
      else this.unread += this.rows.filter(line => !previous.has(logKey(line))).length;
    }
  }

  private bottom(): void {
    this.following = true;
    this.unread = 0;
    if (this.scrollTimer >= 0) clearTimeout(this.scrollTimer);
    this.scrollTimer = setTimeout(() => {
      if (this.visible && this.following && this.rows.length) this.scroller.scrollEdge(Edge.Bottom);
    }, 80);
  }

  private connect(): void {
    if (!this.visible || this.paused) return;
    if (this.source === 1) {
      this.cache = Logger.entries().reverse();
      this.update([]);
      this.status = '本机实时';
      this.timer = setTimeout(() => this.connect(), 1000);
      return;
    }
    this.connectServer();
  }

  private async connectServer(): Promise<void> {
    const version = this.serial;
    const stream = new HttpLineStream();
    this.stream = stream;
    this.busy = !this.rows.length;
    this.status = '连接中';
    const level = this.level ? this.levels[this.level] : 'DEBUG';
    let failure = '日志流已断开';
    let eventFailed = false;
    try {
      await Http.getStream(API.SERVER_LOG_STREAM + '?limit=' + (this.cache.length ? LOG_CACHE_LIMIT : 100) + '&level=' + level, stream, (line: string) => {
        if (version !== this.serial || !line.startsWith('data:')) return;
        try {
          const event = JSON.parse(line.slice(5).trim()) as JsonMap;
          const data = event['data'] as JsonMap;
          if (Number(event['code']) !== 0 || event['succeed'] === false || data?.['type'] === 'error') {
            failure = redactLog(String(event['msg'] ?? '日志流异常'));
            eventFailed = true;
            stream.cancel();
            return;
          }
          if (data?.['type'] === 'heartbeat') {
            this.retry = 0;
            return;
          }
          if (data?.['type'] === 'snapshot' || data?.['type'] === 'append') {
            const entries = Array.isArray(data['entries']) ? (data['entries'] as JsonMap[]).map(LogLine.fromJson) : [];
            if (data['type'] === 'snapshot') {
              // Live entries have no database ID. Remove entries now present in the snapshot.
              const persisted = new Set<string>(entries.map(item => item.text));
              const retained = this.cache.filter(item => item.id > 0 || !persisted.has(item.text));
              const stored = mergeLogs(retained.filter(item => item.id > 0), entries).sort((a, b) => a.id - b.id);
              this.cache = stored.concat(retained.filter(item => item.id === 0));
              this.older = this.older || entries.length >= 100;
            }
            this.update(data['type'] === 'snapshot' ? [] : entries);
            this.busy = false;
            this.error = '';
            this.status = '实时连接';
          }
        } catch (_) {
          failure = '日志流格式异常';
          eventFailed = true;
          stream.cancel();
        }
      });
    } catch (e) {
      failure = e instanceof HttpError ? e.detail : failure;
    } finally {
      if (version === this.serial && this.visible && !this.paused && (!stream.cancelled || eventFailed)) {
        this.stream = null;
        this.busy = false;
        const delay = logRetryDelay(++this.retry);
        this.error = failure;
        this.status = delay < 0 ? '重试已达上限' : '重连 ' + this.retry + '/' + LOG_RETRY_LIMIT;
        if (delay >= 0) this.timer = setTimeout(() => this.connect(), delay);
      }
    }
  }

  private async loadOlder(): Promise<void> {
    if (this.paging || this.cache.length >= LOG_CACHE_LIMIT) return;
    const version = this.serial;
    this.paging = true;
    this.following = false;
    try {
      const offset = this.cache.filter(line => line.id > 0).length;
      const level = this.level ? this.levels[this.level] : 'DEBUG';
      const data = await Http.get<JsonMap>(API.SERVER_LOGS, { 'limit': '100', 'offset': String(offset), 'level': level });
      if (version !== this.serial) return;
      if (!Array.isArray(data?.['items'])) throw new Error('日志格式异常');
      const next = (data['items'] as JsonMap[]).map(LogLine.fromJson).reverse();
      // Offset pagination can overlap new arrivals. Only insert records older than our oldest persisted record.
      const oldest = this.cache.find(line => line.id > 0)?.id ?? Number.MAX_SAFE_INTEGER;
      this.update(next.filter(line => line.id < oldest), true);
      this.older = next.length > 0 && Number(data['total'] ?? 0) > this.cache.filter(line => line.id > 0).length;
    } catch (_) {
      if (version === this.serial) promptAction.showToast({ message: '历史日志加载失败' });
    } finally {
      if (version === this.serial) this.paging = false;
    }
  }

  private pause(): void {
    this.paused = !this.paused;
    if (this.paused) {
      this.stop();
      this.status = '已暂停';
      this.error = '';
    } else {
      this.retry = 0;
      this.connect();
    }
  }

  @Builder
  private logSwipeStart(line: LogLine) {
    ListSwipeAction('复制', false, false, () => performSwipeAction(this.scroller, async () => { await Clipboard.copy(line.text); }))
  }

  @Builder
  private logSwipeEnd(line: LogLine) {
    ListSwipeAction('清空', true, !this.rows.length,
      () => performSwipeAction(this.scroller, () => this.clear()))
  }

  private async clear(): Promise<void> {
    if (await confirmAction(this.getUIContext(), '清空应用日志', '只清空本次运行期间记录的本机日志。', true)) {
      Logger.clear();
      this.restart();
    }
  }

  private async exportLogs(share: boolean): Promise<void> {
    if (!this.rows.length) return;
    try {
      const content = redactLog(this.rows.map(line => line.text).join('\n'));
      if (share) {
        const data = new systemShare.SharedData({ utd: 'general.plain-text', content: content,
          title: 'Harvest 日志', label: 'TEXT' });
        await new systemShare.ShareController(data).show(this.getUIContext().getHostContext() as common.UIAbilityContext, {});
      } else {
        await Clipboard.copy(content);
        promptAction.showToast({ message: '已复制 ' + this.rows.length + ' 条日志' });
      }
    } catch (_) {
      promptAction.showToast({ message: share ? '分享失败' : '复制失败' });
    }
  }

  private color(line: LogLine): string {
    if (line.level === 'ERROR') return AppTheme.danger;
    if (line.level.startsWith('WARN')) return AppTheme.warning;
    if (line.level === 'DEBUG') return AppTheme.currentTextMuted;
    return AppTheme.currentTextPrimary;
  }

  build() {
    Column() {
      PageBar({ title: '日志中心', actionLabel: '刷新', busy: this.busy, compactActions: true,
        statusCount: `${this.rows.length} 条`, statusLabel: this.status,
        secondaryActionLabel: this.paused ? '继续' : '暂停', secondaryAction: () => this.pause(),
        action: () => this.restart() })
      Row({ space: 8 }) {
        LogSegment({ labels: ['服务端', '本机应用'], active: this.source, select: i => {
          this.source = i;
          this.restart();
        } }).width(172)
        Blank()
        LogActionButton({ label: this.optionsExpanded ? '收起选项' : '展开选项', inline: true,
          emphasized: true, selected: this.optionsExpanded, action: () => {
            this.optionsExpanded = !this.optionsExpanded;
            if (this.following) this.bottom();
          } })
      }.width('100%').padding({ left: 12, right: 12, bottom: 6 })
      if (this.optionsExpanded) {
        Column({ space: 8 }) {
          LogSegment({ labels: this.levels, active: this.level, select: i => {
            this.level = i;
            this.restart();
          } })
          Row({ space: 8 }) {
            TextInput({ text: this.query, placeholder: '输入关键词后搜索' }).height(30).layoutWeight(1).fontSize(12)
              .fontColor(AppTheme.currentTextPrimary).backgroundColor(AppTheme.currentSurface).borderRadius(7)
              .maxLength(64).enterKeyType(EnterKeyType.Search).onChange(v => this.query = v).onSubmit(() => this.restart())
            LogActionButton({ label: '搜索', inline: true, emphasized: true, action: () => this.restart() })
          }.width('100%')
          Row({ space: 8 }) {
            Row({ space: 2 }) {
              LogActionButton({ label: 'A−', inline: true, disabled: this.fontSize <= 8,
                action: () => this.fontSize-- })
              Text(String(this.fontSize)).fontSize(12).fontColor(AppTheme.currentTextPrimary)
                .fontWeight(FontWeight.Medium).width(22).textAlign(TextAlign.Center)
              LogActionButton({ label: 'A+', inline: true, disabled: this.fontSize >= 16,
                action: () => this.fontSize++ })
            }.height(30).borderRadius(7).backgroundColor(AppTheme.currentSurface)
            Blank()
            LogActionButton({ label: '复制', inline: true, disabled: !this.rows.length,
              action: () => this.exportLogs(false) })
            LogActionButton({ label: '分享', inline: true, disabled: !this.rows.length,
              action: () => this.exportLogs(true) })
          }.width('100%')
          Row({ space: 8 }) {
            LogActionButton({ label: '到顶', inline: true, disabled: !this.rows.length, action: () => {
              this.following = false;
              this.scroller.scrollEdge(Edge.Top);
            } })
            LogActionButton({ label: '到底', inline: true, disabled: !this.rows.length,
              action: () => this.bottom() })
            if (this.source === 1) {
              LogActionButton({ label: '清空', inline: true, danger: true, action: () => this.clear() })
            }
            Blank()
            LogActionButton({ label: this.following ? '跟随中' : this.unread ? '跟随 +' + this.unread : '跟随',
              inline: true, selected: this.following, action: () => {
                if (this.following) this.following = false;
                else this.bottom();
              } })
          }.width('100%')
        }.padding(8).margin({ left: 12, right: 12, bottom: 6 })
          .borderRadius(10).backgroundColor(AppTheme.currentCardBackground)
          .border({ width: 1, color: AppTheme.currentBorder })
      } else if (!this.following && this.unread > 0) {
        Row() {
          LogActionButton({ label: '查看 ' + this.unread + ' 条新日志', inline: true,
            emphasized: true, action: () => this.bottom() })
        }.width('100%').justifyContent(FlexAlign.End).padding({ right: 12, bottom: 8 })
      }
      if (this.error) {
        Text(this.error).fontColor(AppTheme.danger).fontSize(13).padding(8)
      }
      if (!this.rows.length && this.busy) {
        LoadingView()
      } else {
        ListRefresh({ refresh: async () => { this.restart(); } }) {
        List({ space: 6, scroller: this.scroller }) {
          if (this.older && this.cache.length < LOG_CACHE_LIMIT) {
            ListItem() {
              LogActionButton({ label: this.paging ? '加载中' : '加载更早的日志', disabled: this.paging, emphasized: true,
                action: () => this.loadOlder() })
            }
          }
          if (!this.rows.length) {
            ListItem() {
              Text('暂无匹配日志').fontSize(14).fontColor(AppTheme.currentTextMuted).width('100%')
                .textAlign(TextAlign.Center).padding(24)
            }
          }
          ForEach(this.rows, (line: LogLine) => {
            ListItem() {
              Text(line.text).fontSize(this.fontSize).lineHeight(this.fontSize + 6).fontFamily('monospace')
                .fontColor(this.color(line)).copyOption(CopyOptions.LocalDevice)
                .padding(10).width('100%').backgroundColor(AppTheme.currentCardBackground).borderRadius(10)
            }.swipeAction({ start: this.logSwipeStart(line), end: this.logSwipeEnd(line), edgeEffect: SwipeEdgeEffect.Spring })
          }, (line: LogLine) => `${this.source}-${logKey(line)}`)
        }.height('100%').width('100%').padding({ left: 12, right: 12, bottom: SafeArea.bottomPadding + 12 })
        .maintainVisibleContentPosition(true)
        .onScrollStop(() => {
          if (!this.scroller.isAtEnd()) this.following = false;
          else if (this.following) this.unread = 0;
        })
        }
      }
    }.width('100%').height('100%').backgroundColor(AppTheme.currentBackground)
  }
}
