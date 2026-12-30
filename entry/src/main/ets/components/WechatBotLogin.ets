import { API } from '../common/Api';
import { AppTheme } from '../common/AppTheme';
import { Http, HttpError } from '../common/Http';
import { ActionLink } from './PageControls';

type JsonMap = Record<string, Object>;

@Component
export struct WechatBotLogin {
  @Prop @Watch('visibilityChanged') active: boolean = false;
  syncConfig: () => Promise<boolean> = async () => false;
  @State phase: string = 'idle';
  @State code: string = '';
  @State message: string = '';
  @State syncFailed: boolean = false;
  private timer: number = -1;
  private deadline: number = 0;
  private revision: number = 0;

  private stop(): void {
    clearTimeout(this.timer);
    this.revision++;
  }

  aboutToDisappear(): void {
    this.stop();
  }

  private visibilityChanged(): void {
    this.stop();
    if (this.phase === 'loading') this.phase = 'idle';
    if (!this.active) return;
    if (this.code) this.poll(this.revision);
    else if (this.phase === 'syncing') this.sync();
  }

  private finish(phase: string, message: string): void {
    this.code = '';
    this.phase = phase;
    this.message = message;
  }

  private async start(): Promise<void> {
    if (!this.active || this.phase === 'loading') return;
    this.stop();
    const request = this.revision;
    this.syncFailed = false;
    this.finish('loading', '');
    try {
      const data = await Http.get<JsonMap>(API.WECHAT_QR);
      if (request !== this.revision) return;
      // qrcode_url 是微信返回的二维码载荷。由系统原生组件绘制，不传给第三方制码服务。
      const url = String(data?.['qrcode_url'] ?? '').trim();
      if (!/^https:\/\/[^\s/]+\/\S+$/i.test(url) || url.length > 512) {
        this.finish('error', '服务端未返回有效的微信二维码');
        return;
      }
      this.code = url;
      this.phase = 'wait';
      this.message = '请使用微信扫码';
      this.deadline = Date.now() + 120000;
      this.poll(request);
    } catch (e) {
      if (request === this.revision) this.finish('error', e instanceof HttpError ? e.detail : '获取二维码失败');
    }
  }

  private async poll(request: number): Promise<void> {
    if (request !== this.revision || !this.active) return;
    if (Date.now() >= this.deadline) {
      this.finish('expired', '二维码已过期，请重新获取');
      return;
    }
    try {
      const status = await Http.get<JsonMap>(API.WECHAT_QR + '/status');
      if (request !== this.revision) return;
      const phase = String(status?.['status'] ?? '');
      if (phase === 'confirmed') {
        this.finish('syncing', '微信已确认，正在同步配置…');
        this.sync();
        return;
      }
      if (phase === 'expired') {
        this.finish('expired', '二维码已过期，请重新获取');
        return;
      }
      this.phase = phase === 'scaned' || phase === 'scanned' ? 'scanned' : 'wait';
      this.message = this.phase === 'scanned' ? '已扫码，请在微信中确认' : '等待微信扫码';
    } catch (e) {
      if (request !== this.revision) return;
      if (e instanceof HttpError && (e.statusCode === 401 || e.statusCode === 403)) {
        this.finish('error', '登录状态或权限已变化，请重新登录');
        return;
      }
      this.message = '暂时无法查询扫码状态，正在重试…';
    }
    this.timer = setTimeout(() => this.poll(request), Math.max(0, Math.min(3000, this.deadline - Date.now())));
  }

  private async sync(): Promise<void> {
    const request = this.revision;
    this.syncFailed = false;
    this.phase = 'syncing';
    const saved = await this.syncConfig();
    if (request !== this.revision) return;
    this.syncFailed = !saved;
    this.finish('confirmed', saved ? '登录成功，请在微信中向机器人发送 ping 建立会话。' :
      '微信已确认，暂未读取到新配置，请稍后重试同步。');
  }

  build() {
    Column({ space: 12 }) {
      Text('微信机器人登录').fontSize(16).fontWeight(FontWeight.Bold).fontColor(AppTheme.currentTextPrimary).width('100%')
      Text('扫码并确认后，服务端将同步机器人账号，替换原有的登录配置。')
        .fontSize(13).fontColor(AppTheme.currentTextMuted).width('100%')
      if (this.code) {
        QRCode(this.code).width(206).height(206).color(Color.Black).backgroundColor(Color.White)
          .padding(12).accessibilityText('微信机器人登录二维码')
      }
      if (this.message) {
        Text(this.message).fontSize(14).fontColor(this.phase === 'error' ? AppTheme.danger : AppTheme.currentTextPrimary)
      }
      if (this.phase === 'loading' || this.phase === 'syncing') {
        LoadingProgress().width(32).height(32)
      } else if (this.code) {
        ActionLink({ label: '停止查询', grow: true, action: () => { this.stop(); this.finish('idle', ''); } }).layoutWeight(1).width('100%')
      } else if (this.syncFailed) {
        ActionLink({ label: '重新同步配置', grow: true, action: () => this.sync() }).layoutWeight(1).width('100%')
      } else {
        ActionLink({ label: this.phase === 'idle' ? '获取二维码' : '重新获取', grow: true, action: () => this.start() }).layoutWeight(1).width('100%')
      }
    }.width('100%').padding(16).borderRadius(AppTheme.radiusCard).backgroundColor(AppTheme.currentCardBackground)
  }
}
