import { ImportTools } from './ImportTools';
import { WechatBotLogin } from './WechatBotLogin';
import { SiteAuthTool } from './SiteAuthTool';
import { common } from '@kit.AbilityKit';
import { API } from '../common/Api';
import { AppConfig } from '../common/AppConfig';
import { AppTheme } from '../common/AppTheme';
import { Http, HttpError } from '../common/Http';
import { ImageProxy } from '../common/ImageProxy';
import { SafeArea } from '../common/SafeArea';
import { AppState } from '../state/AppState';
import { FormField, FormSelect, FormSwitch } from './FormControls';
import { ActionLink, confirmAction } from './PageControls';

type JsonMap = Record<string, Object>;

const CHANNELS: Record<string, string> = {
  '': '全部启用的渠道', 'wechat_work_push': '企业微信', 'wechat_bot_push': '微信机器人', 'wxpusher_push': 'WxPusher',
  'pushdeer_push': 'PushDeer', 'server_chan_push': 'Server 酱', 'bark_push': 'Bark', 'iyuu_push': '爱语飞飞',
  'telegram_push': 'Telegram', 'qqbot_push': 'QQ 机器人', 'pushplus_push': 'PushPlus', 'meow_push': '喵呜通知'
};

@Component
export struct ToolPanel {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  @Prop active: boolean = false;
  syncConfig: () => Promise<boolean> = async () => false;
  @StorageLink('rssEnabled') rss: boolean = false;
  @StorageLink('aiEnabled') ai: boolean = false;
  @StorageLink('tmdbEnabled') tmdb: boolean = false;
  @StorageLink('doubanEnabled') douban: boolean = false;
  @State minutes: string = String(AppStorage.get<number>('refreshMinutes') ?? 10);
  @State busy: boolean = false;
  @State channel: number = 0;
  @State title: string = 'Harvest 通知测试';
  @State content: string = '这是一条来自 Harvest 的测试消息。';
  @State webhook: string = '';
  @State proxy: string = ImageProxy.getProxy();
  @State legacyUrl: string = '';
  @State legacyToken: string = '';
  @State field: number = 0;
  @State replacement: string = '';

  private toast(text: string): void {
    this.getUIContext().getPromptAction().showToast({ message: text });
  }

  private async submit(action: () => Promise<void>, success: string, confirmation: string = ''): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    try {
      if (confirmation && !await confirmAction(this.getUIContext(), '确认操作', confirmation, true)) return;
      await action();
      if (success) this.toast(success);
    } catch (e) {
      this.toast(e instanceof HttpError ? e.detail : '操作失败，请稍后重试');
    } finally {
      this.busy = false;
    }
  }

  private async notify(): Promise<void> {
    if (!this.title.trim() || !this.content.trim()) {
      this.toast('请填写标题和内容');
      return;
    }
    this.submit(async () => {
      await Http.get<Object>(API.NOTIFY_TEST, { 'title': this.title, 'content': this.content,
        'push_type': Object.keys(CHANNELS)[this.channel] });
    }, '已提交通知测试');
  }

  private sync(): void {
    this.submit(async () => {
      await Http.get<Object>(API.COOKIE_CLOUD);
    }, '同步任务已提交', '使用后端已保存的 CookieCloud 配置同步站点，可能覆盖现有 Cookie。');
  }

  private saveProxy(): void {
    const prefix = this.proxy.trim();
    if (prefix && !AppConfig.validBaseUrl(prefix)) {
      this.toast('请输入 HTTP 或 HTTPS 地址，留空可关闭代理');
      return;
    }
    this.submit(async () => {
      await AppConfig.setImageProxy(this.getUIContext().getHostContext() as common.UIAbilityContext, prefix);
      ImageProxy.setProxy(prefix);
    }, '图片代理已保存，重新进入资讯生效');
  }

  private saveInterval(): void {
    const minutes = Number(this.minutes);
    if (!/^\d+$/.test(this.minutes.trim()) || !Number.isInteger(minutes) || minutes < 1 || minutes > 1440) {
      this.toast('请输入 1 至 1440 之间的整数');
      return;
    }
    this.submit(() => AppState.I.saveRefresh(minutes), '刷新间隔已保存');
  }

  private bulkReplace(): void {
    const key = this.field ? 'proxy' : 'user_agent';
    const raw = this.replacement.trim();
    if (!raw) {
      this.toast('请填写新值');
      return;
    }
    let value: Object = raw;
    if (raw.startsWith('{') || raw.startsWith('[')) {
      try {
        value = JSON.parse(raw) as Object;
      } catch {
        this.toast('JSON 格式有误');
        return;
      }
    }
    this.submit(async () => {
      await Http.post<Object>(API.BULK_UPGRADE, { 'key': key, 'value': value } as JsonMap);
    }, '已提交批量更新', `将替换所有站点的 ${key}，确定继续？`);
  }

  private importOld(): void {
    const url = AppConfig.normalizeBaseUrl(this.legacyUrl);
    if (!AppConfig.validBaseUrl(url) || !this.legacyToken.trim()) {
      this.toast('请填写旧服务器地址和安全令牌');
      return;
    }
    this.submit(async () => {
      await Http.post<Object>(API.SETUP_IMPORT,
        { 'base_url': url, 'legacy_token': this.legacyToken.trim() } as JsonMap);
      this.legacyToken = '';
    }, '已提交导入任务', `将从 ${url} 导入数据到当前后端，可能覆盖已有数据。请先确认备份已完成。`);
  }

  private setWebhook(): void {
    const host = this.webhook.trim();
    if (!AppConfig.validBaseUrl(host) || !host.startsWith('https://')) {
      this.toast('请输入 HTTPS 公网地址');
      return;
    }
    this.submit(async () => {
      await Http.post<Object>(API.TELEGRAM_WEBHOOK, { 'host': host } as JsonMap);
    }, 'Webhook 已设置', `将 Telegram Webhook 设置为 ${host}，是否继续？`);
  }

  private open(page: string): void {
    this.getUIContext().getRouter().pushUrl({ url: 'pages/' + page });
  }

  @Builder
  private heading(text: string) {
    Text(text).fontColor(AppTheme.currentTextPrimary).fontWeight(FontWeight.Bold).fontSize(16).width('100%')
  }

  build() {
    Scroll() {
      Column({ space: 14 }) {
        Column({ space: 10 }) {
          this.heading('账号菜单')
          FormSwitch({ label: '显示 RSS 订阅', checked: this.rss,
            change: v => this.submit(() => AppState.I.saveFeatures(v, this.ai), '') })
          FormSwitch({ label: '显示 AI 管理', checked: this.ai,
            change: v => this.submit(() => AppState.I.saveFeatures(this.rss, v), '') })
          Row({ space: 8 }) {
            if (this.rss) {
              ActionLink({ label: 'RSS 订阅', grow: true, action: () => this.open('RssPage') }).layoutWeight(1).width('100%')
            }
            if (this.ai) {
              ActionLink({ label: 'AI 管理', grow: true, action: () => this.open('AiPage') }).layoutWeight(1).width('100%')
            }
            ActionLink({ label: '日志中心', grow: true, action: () => this.open('LogPage') }).layoutWeight(1).width('100%')
          }.width('100%')
        }.width('100%').padding(16).borderRadius(AppTheme.radiusCard).backgroundColor(AppTheme.currentCardBackground)
        Column({ space: 12 }) {
          this.heading('资讯与自动刷新')
          FormSwitch({ label: '显示 TMDB 资讯', checked: this.tmdb,
            change: v => this.submit(() => AppState.I.saveMedia(v, this.douban), '') })
          FormSwitch({ label: '显示豆瓣资讯', checked: this.douban,
            change: v => this.submit(() => AppState.I.saveMedia(this.tmdb, v), '') })
          Text('开启任一来源后，底部导航会显示资讯。').fontSize(13).width('100%').fontColor(AppTheme.currentTextMuted)
          FormField({ label: '首页自动刷新间隔（1 至 1440 分钟）', type: InputType.Number,
            value: this.minutes, change: v => this.minutes = v })
          Row({ space: 8 }) {
            ActionLink({ label: '保存间隔', grow: true, action: () => this.saveInterval() }).layoutWeight(1).width('100%')
            ActionLink({ label: '恢复 10 分钟', grow: true, action: () => { this.minutes = '10'; this.saveInterval(); } }).layoutWeight(1).width('100%')
          }.width('100%')
        }.width('100%').padding(16).borderRadius(AppTheme.radiusCard).backgroundColor(AppTheme.currentCardBackground)
        Column({ space: 12 }) {
          this.heading('服务器工具')
          Row({ space: 8 }) {
            ActionLink({ label: 'CookieCloud 同步', grow: true, action: () => this.sync() }).layoutWeight(1).width('100%')
            ActionLink({ label: '网络测速', grow: true, action: () => this.submit(async () => {
              await Http.get<Object>(API.SPEED_TEST);
            }, '测速任务已提交，可在服务端日志中查看进度') }).layoutWeight(1).width('100%')
          }.width('100%')
          FormField({ label: '影视图片代理前缀', value: this.proxy, hint: '留空使用原图地址', change: v => this.proxy = v })
          ActionLink({ label: '保存代理', action: () => this.saveProxy() })
        }.width('100%').padding(16).borderRadius(AppTheme.radiusCard).backgroundColor(AppTheme.currentCardBackground)
        WechatBotLogin({ active: this.active, syncConfig: this.syncConfig })
        Column({ space: 12 }) {
          this.heading('通知测试')
          FormSelect({ label: '通知渠道', values: Object.values(CHANNELS), selectedIndex: this.channel,
            change: i => this.channel = i })
          FormField({ label: '标题', value: this.title, change: v => this.title = v })
          FormField({ label: '内容', value: this.content, multiline: true, change: v => this.content = v })
          Button('发送测试通知').width('100%').backgroundColor(AppTheme.currentAccent).onClick(() => this.notify())
            .type(ButtonType.Normal)
            .borderRadius(AppTheme.radiusButton)
            FormField({ label: 'Telegram Webhook', value: this.webhook, hint: 'https://…', change: v => this.webhook = v })
          ActionLink({ label: '设置 Webhook', action: () => this.setWebhook() })
        }.width('100%').padding(16).borderRadius(AppTheme.radiusCard).backgroundColor(AppTheme.currentCardBackground)
        SiteAuthTool()
        ImportTools()
        Column({ space: 12 }) {
          this.heading('导入旧版收割机数据')
          FormField({ label: '旧服务器地址', value: this.legacyUrl, change: v => this.legacyUrl = v })
          FormField({ label: '安全令牌', value: this.legacyToken, type: InputType.Password, change: v => this.legacyToken = v })
          ActionLink({ label: '导入数据', action: () => this.importOld() })
        }.width('100%').padding(16).borderRadius(AppTheme.radiusCard).backgroundColor(AppTheme.currentCardBackground)
        Column({ space: 12 }) {
          this.heading('批量替换站点配置')
          FormSelect({ label: '选择字段', values: ['User-Agent', 'Proxy'], selectedIndex: this.field,
            change: i => { this.field = i; this.replacement = ''; } })
          FormField({ label: '新值', value: this.replacement, multiline: true, change: v => this.replacement = v })
          ActionLink({ label: '批量替换', danger: true, grow: true, action: () => this.bulkReplace() }).layoutWeight(1).width('100%')
          Divider().color(AppTheme.currentBorder)
          ActionLink({ label: '重启后端', danger: true, grow: true, action: () => this.submit(async () => {
            await Http.post<Object>(API.SERVER_RESTART);
          }, '重启请求已提交', '重启后端会暂时中断当前连接，确认继续？') }).layoutWeight(1).width('100%')
        }.width('100%').padding(16).borderRadius(AppTheme.radiusCard).backgroundColor(AppTheme.currentCardBackground)
      }.width('100%').padding({ left: 14, right: 14, bottom: SafeArea.bottomPadding + 16 })
      .enabled(!this.busy).opacity(this.busy ? 0.6 : 1)
    }.width('100%').align(Alignment.Top)
  }
}
