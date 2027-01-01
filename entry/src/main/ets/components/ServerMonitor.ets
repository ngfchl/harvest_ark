import { AppTheme } from '../common/AppTheme';
import { API } from '../common/Api';
import { Http, HttpLineStream } from '../common/Http';
import { Prefs } from '../common/Prefs';
import { ServerStatus } from '../model/Dashboard';
import { FormField, FormSwitch } from './FormControls';
import { formatCompactBytes, formatSpeed } from './Widgets';

function minutesOrSeconds(text: string): number {
  const v = Number(text);
  return /^\d+$/.test(text) && v >= 1 && v <= 60 ? v : 0;
}

@Component
export struct ServerMonitor {
  @StorageLink('shellVisible') @Watch('visibilityChanged') visible: boolean = true;
  @StorageLink('appForeground') @Watch('visibilityChanged') appForeground: boolean = true;
  @StorageLink('shellTab') @Watch('visibilityChanged') shellTab: number = 2;
  @State sample: ServerStatus | null = null;
  @State history: ServerStatus[] = [];
  @State running: boolean = false;
  @State message: string = '';
  @State editing: boolean = false;
  @State intervalText: string = '5';
  @State durationText: string = '5';
  @State auto: boolean = true;
  @State remaining: number = 0;
  @State error: string = '';
  private seconds: number = 5;
  private minutes: number = 5;
  private deadline: number = 0;
  private timer: number = -1;
  private reconnect: number = -1;
  private stream: HttpLineStream | null = null;
  private disposed: boolean = false;

  aboutToAppear(): void {
    this.init();
  }

  private async init(): Promise<void> {
    const settings = await Prefs.getJson<Record<string, Object>>('server_resource');
    if (this.disposed) return;
    this.seconds = minutesOrSeconds(String(settings?.['interval'])) || 5;
    this.minutes = minutesOrSeconds(String(settings?.['duration'])) || 5;
    this.intervalText = String(this.seconds);
    this.durationText = String(this.minutes);
    this.auto = settings?.['auto'] !== false;
    if (this.auto) this.start();
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.stop();
  }

  private visibilityChanged(): void {
    if (!this.visible || !this.appForeground || this.shellTab !== 2) {
      this.disconnect();
    } else if (this.running) {
      if (Date.now() >= this.deadline) this.stop();
      else this.connect();
    }
  }

  private disconnect(): void {
    clearTimeout(this.reconnect);
    const stream = this.stream;
    this.stream = null;
    stream?.cancel();
  }

  private stop(): void {
    this.running = false;
    clearInterval(this.timer);
    this.disconnect();
    this.message = '已停止';
  }

  private start(): void {
    this.disconnect();
    clearInterval(this.timer);
    this.running = true;
    this.remaining = this.minutes * 60;
    this.deadline = Date.now() + this.remaining * 1000;
    this.timer = setInterval(() => {
      this.remaining = Math.max(0, Math.ceil((this.deadline - Date.now()) / 1000));
      if (!this.remaining) this.stop();
    }, 1000);
    this.connect();
  }

  private async connect(): Promise<void> {
    if (this.disposed || !this.running || !this.visible || !this.appForeground || this.shellTab !== 2 || this.stream !== null) return;
    const stream = new HttpLineStream();
    this.stream = stream;
    this.message = '正在连接';
    let pending = '';
    try {
      await Http.getStream(`${API.SERVER_STATUS}?interval=${this.seconds}`, stream, (line: string) => {
        if (this.stream !== stream) return;
        if (line.startsWith('data:')) pending += line.slice(5).trim();
        else if (line.startsWith('{')) pending += line;
        else if (line) return;
        if (line && !pending.endsWith('}')) return;
        const item = ServerStatus.parse(pending);
        if (line && !item && !pending.includes('"connected"') && pending.length < 65536) return;
        pending = '';
        if (!item) return;
        this.sample = item;
        this.history = this.history.slice(-59).concat([item]);
        this.message = '';
      });
    } catch {
      // 流异常和服务端主动结束统一在下方处理，取消不会触发重连。
    }
    if (this.stream !== stream || !this.running || this.disposed) return;
    this.stream = null;
    this.message = '连接中断，稍后重试';
    this.reconnect = setTimeout(() => this.connect(), this.seconds * 1000);
  }

  private async save(): Promise<void> {
    const seconds = minutesOrSeconds(this.intervalText);
    const minutes = minutesOrSeconds(this.durationText);
    if (!seconds || !minutes) {
      this.error = '请输入 1 至 60 之间的整数';
      return;
    }
    try {
      await Prefs.setJson('server_resource', { 'interval': seconds, 'duration': minutes, 'auto': this.auto } as Record<string, Object>);
      if (this.disposed) return;
      this.seconds = seconds;
      this.minutes = minutes;
      this.editing = false;
      this.error = '';
      if (this.running || this.auto) this.start();
    } catch {
      this.error = '设置保存失败';
    }
  }

  @Builder
  private graph(label: string, percent: number, color: string, cpu: boolean) {
    Column({ space: 6 }) {
      Text(`${label}  ${percent.toFixed(1)}%`).fontWeight(FontWeight.Medium).fontSize(14)
        .fontColor(AppTheme.currentTextPrimary)
      Row({ space: 1 }) {
        ForEach(this.history, (v: ServerStatus, i: number) => {
          Column().layoutWeight(1).height(Math.max(2, Math.min(44, (cpu ? v.cpu : v.percent) * 0.44)))
            .borderRadius(2).backgroundColor(color)
        }, (v: ServerStatus, i: number) => `${v.timestamp}-${i}-${v.percent}-${v.cpu}`)
        if (this.history.length < 30) {
          Blank().layoutWeight(30 - this.history.length)
        }
      }.height(44).width('100%').alignItems(VerticalAlign.Bottom).backgroundColor(AppTheme.currentSurface).borderRadius(4)
    }.layoutWeight(1).alignItems(HorizontalAlign.Start)
  }

  build() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text('服务器资源').fontSize(16).fontColor(AppTheme.currentTextPrimary).fontWeight(FontWeight.Bold)
          .layoutWeight(1).maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        Button() {
          SymbolGlyph($r('sys.symbol.gearshape')).fontSize(19).fontColor([AppTheme.currentTextPrimary])
        }.width(34).height(34).type(ButtonType.Normal).borderRadius(AppTheme.radiusButton)
          .backgroundColor(AppTheme.currentSurface).accessibilityText('监控设置')
          .onClick(() => this.editing = !this.editing)
        Button() {
          SymbolGlyph(this.running ? $r('sys.symbol.pause_fill') : $r('sys.symbol.play_fill'))
            .fontSize(16).fontColor([this.running ? AppTheme.danger : AppTheme.currentAccent])
        }.width(34).height(34).type(ButtonType.Normal).borderRadius(AppTheme.radiusButton)
          .backgroundColor(AppTheme.currentSurface)
          .accessibilityText(this.running ? '停止监控' : '开始监控')
          .onClick(() => this.running ? this.stop() : this.start())
      }.width('100%')
      if (this.editing) {
        FormField({ label: '采样间隔（秒）', type: InputType.Number, value: this.intervalText, change: v => this.intervalText = v })
        FormField({ label: '监控时长（分钟）', type: InputType.Number, value: this.durationText, change: v => this.durationText = v })
        FormSwitch({ label: '进入仪表盘时自动监控', checked: this.auto, change: v => this.auto = v })
        if (this.error) {
          Text(this.error).fontSize(13).fontColor(AppTheme.danger)
        }
        Button('保存设置').width('100%').height(44).backgroundColor(AppTheme.currentAccent).onClick(() => this.save())
          .type(ButtonType.Normal)
          .borderRadius(AppTheme.radiusButton)
      }
      if (this.sample) {
        Row({ space: 14 }) {
          this.graph('CPU', this.sample.cpu, AppTheme.currentAccent, true)
          this.graph('内存', this.sample.percent, AppTheme.violet, false)
        }.width('100%')
        Text(`${this.sample.docker ? 'Docker · ' : ''}${this.sample.cores ? this.sample.cores + ' 核 · ' : ''}内存 ${formatCompactBytes(this.sample.memory)} / ${formatCompactBytes(this.sample.limit)}`)
          .width('100%').fontSize(13).fontColor(AppTheme.currentTextSecondary)
        Text(`↑ ${formatSpeed(this.sample.upload)}     ↓ ${formatSpeed(this.sample.download)}`)
          .width('100%').fontSize(14).fontColor(AppTheme.currentTextPrimary)
      }
      Text(this.message || (this.running ? `每 ${this.seconds} 秒采样 · 剩余 ${this.remaining} 秒` : '未启动'))
        .fontSize(12).width('100%').fontColor(AppTheme.currentTextMuted)
    }.width('100%').padding(14).borderRadius(AppTheme.radiusCard).backgroundColor(AppTheme.currentCardBackground)
  }
}
