import { API } from '../common/Api';
import { AppTheme } from '../common/AppTheme';
import { Http, HttpError } from '../common/Http';
import { SafeArea } from '../common/SafeArea';
import { SiteConfig } from '../model/SiteConfig';
import { SiteInfo } from '../model/Models';
import { searchRows } from '../model/SearchModels';
import { uniqueTags } from '../model/TorrentPush';
import { FormField, FormHeader, FormSelect, FormSwitch } from './FormControls';
import { RetryPanel, TabStrip } from './PageControls';

type JsonMap = Record<string, Object>;

@Component
export struct SiteEditor {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  initial: SiteInfo | null = null;
  close: () => void = () => {};
  saved: () => void = () => {};
  @State draft: SiteInfo = new SiteInfo();
  @State names: string[] = [];
  @State urls: string[] = [];
  @State tagText: string = '';
  @State sortText: string = '1';
  @State query: string = '';
  @State tab: number = 0;
  @State busy: boolean = false;
  @State error: string = '';
  @State failed: boolean = false;
  private configs: JsonMap[] = [];

  aboutToAppear(): void {
    this.load();
  }

  private async load(): Promise<void> {
    this.busy = true;
    this.error = '';
    this.failed = false;
    try {
      if (this.initial) {
        const data = await Http.get<JsonMap>(`${API.MYSITE_LIST}/${this.initial.id}`);
        if (!data || Array.isArray(data) || !data['site']) throw new Error('未取得完整站点信息，请重新加载');
        this.draft = SiteInfo.fromJson(data);
        this.tagText = this.draft.tags.join(', ');
        this.sortText = String(this.draft.sortId);
      } else {
        const raw = await Http.get<Object>(API.WEBSITE_TO_ADD);
        this.names = Array.isArray(raw) ? (raw as Object[]).map(v => String(v)).filter(v => !!v) : [];
      }
      this.configs = searchRows(await Http.get<Object>(API.WEBSITE_LIST).catch(() => new Array<Object>()));
      if (this.initial) this.urls = this.mirrors(this.draft.site);
    } catch (e) {
      this.failed = true;
      this.error = e instanceof Error ? e.message : '获取站点列表失败';
    } finally {
      this.busy = false;
    }
  }

  private choices(): string[] {
    const q = this.query.trim().toLowerCase();
    return this.names.filter(name => name.toLowerCase().includes(q));
  }

  private mirrors(name: string): string[] {
    const raw = this.configs.find(row => row['name'] === name);
    return raw ? new SiteConfig(raw).urls : [];
  }

  private choose(name: string): void {
    const raw = this.configs.find(row => row['name'] === name);
    const site = raw ? SiteInfo.fromJson(raw) : new SiteInfo();
    site.site = name;
    site.name = name;
    site.id = 0;
    site.nickname = site.nickname || name;
    site.available = true;
    site.showInDash = true;
    this.urls = this.mirrors(name);
    site.mirror = this.urls[0] ?? '';
    this.tagText = site.tags.join(', ');
    this.draft = site;
    this.error = '';
  }

  private async save(): Promise<void> {
    if (this.busy || this.failed) return;
    if (!this.draft.site.trim()) {
      this.error = '请先选择站点';
      return;
    }
    if (!/^\d+$/.test(this.sortText) || !Number.isSafeInteger(Number(this.sortText))) {
      this.error = '排序必须为非负整数';
      return;
    }
    this.busy = true;
    this.error = '';
    try {
      this.draft.sortId = Number(this.sortText);
      this.draft.tags = uniqueTags(this.tagText);
      const fields = this.draft.toJson();
      const body: JsonMap = {};
      // 避免把状态历史、未编辑的服务端属性或统计字段写回。
      for (const key of ['site', 'nickname', 'sort_id', 'tags', 'user_id', 'username', 'email', 'passkey', 'authkey',
        'cookie', 'local_storage', 'user_agent', 'rss', 'torrents', 'available', 'sign_in', 'get_info',
        'repeat_torrents', 'brush_free', 'brush_rss', 'package_file', 'hr_discern', 'search_torrents',
        'show_in_dash', 'proxy', 'mirror']) {
        body[key] = fields[key];
      }
      if (this.initial) {
        await Http.put<Object>(`${API.MYSITE_LIST}/${this.initial.id}`, body);
      } else {
        await Http.post<Object>(API.MYSITE_LIST, body);
      }
      this.saved();
    } catch (e) {
      this.error = e instanceof HttpError ? e.detail : '保存站点失败';
    } finally {
      this.busy = false;
    }
  }

  @Builder
  private baseFields() {
    FormField({ label: '昵称', value: this.draft.nickname, change: v => this.draft.nickname = v })
    FormField({ label: '排序', value: this.sortText, type: InputType.Number, change: v => this.sortText = v })
    FormField({ label: '标签', value: this.tagText, hint: '多个标签用逗号分隔', change: v => this.tagText = v })
    if (this.urls.length) {
      FormSelect({ label: '可用域名', values: this.urls, selectedIndex: this.urls.indexOf(this.draft.mirror),
        change: i => this.draft.mirror = this.urls[i] })
    }
    FormField({ label: '站点地址 / 镜像', value: this.draft.mirror, change: v => this.draft.mirror = v })
    FormField({ label: 'User-Agent', value: this.draft.userAgent, change: v => this.draft.userAgent = v })
    FormField({ label: '代理', value: this.draft.proxy, change: v => this.draft.proxy = v })
    FormField({ label: 'RSS 地址', value: this.draft.rss, change: v => this.draft.rss = v })
    FormField({ label: '种子页地址', value: this.draft.torrents, change: v => this.draft.torrents = v })
  }

  @Builder
  private accountFields() {
    FormField({ label: '用户 ID', value: this.draft.userId, change: v => this.draft.userId = v })
    FormField({ label: '用户名', value: this.draft.username, change: v => this.draft.username = v })
    FormField({ label: '邮箱', value: this.draft.email, change: v => this.draft.email = v })
    FormField({ label: 'Cookie', type: InputType.Password, value: this.draft.cookie, change: v => this.draft.cookie = v })
    FormField({ label: 'Passkey', type: InputType.Password, value: this.draft.passkey, change: v => this.draft.passkey = v })
    FormField({ label: 'Authkey', type: InputType.Password, value: this.draft.authkey, change: v => this.draft.authkey = v })
    FormField({ label: 'Local Storage', type: InputType.Password, value: this.draft.localStorage,
      change: v => this.draft.localStorage = v })
  }

  @Builder
  private flags() {
    FormSwitch({ label: '站点可用', checked: this.draft.available, change: v => this.draft.available = v })
    FormSwitch({ label: '自动签到', checked: this.draft.isSign, change: v => this.draft.isSign = v })
    FormSwitch({ label: '获取信息', checked: this.draft.getInfo, change: v => this.draft.getInfo = v })
    FormSwitch({ label: '辅种', checked: this.draft.repeatTorrents, change: v => this.draft.repeatTorrents = v })
    FormSwitch({ label: '免费刷流', checked: this.draft.brushFree, change: v => this.draft.brushFree = v })
    FormSwitch({ label: 'RSS 刷流', checked: this.draft.brushRss, change: v => this.draft.brushRss = v })
    FormSwitch({ label: '拆包', checked: this.draft.packageFile, change: v => this.draft.packageFile = v })
    FormSwitch({ label: 'HR 识别', checked: this.draft.hrDiscern, change: v => this.draft.hrDiscern = v })
    FormSwitch({ label: '搜索种子', checked: this.draft.searchTorrents, change: v => this.draft.searchTorrents = v })
    FormSwitch({ label: '首页展示', checked: this.draft.showInDash, change: v => this.draft.showInDash = v })
  }

  build() {
    Column({ space: 10 }) {
      FormHeader({ title: this.initial ? '编辑站点' : '添加站点', close: this.close })
      if (this.failed) {
        RetryPanel({ message: this.error, retry: () => this.load() })
      } else if (!this.initial && !this.draft.site) {
        TextInput({ text: this.query, placeholder: '筛选未添加的站点' }).fontSize(14).height(42)
          .backgroundColor(AppTheme.currentBackground).fontColor(AppTheme.currentTextPrimary)
          .onChange(v => this.query = v)
        if (this.busy) {
          LoadingProgress().width(36).height(36)
        } else if (!this.choices().length) {
          Text('暂无匹配的未添加站点').fontColor(AppTheme.currentTextMuted)
        }
        List() {
          ForEach(this.choices(), (name: string) => {
            ListItem() {
              Text(name).width('100%').height(48).fontSize(15).fontColor(AppTheme.currentTextPrimary)
                .onClick(() => this.choose(name))
            }
          }, (name: string) => name)
        }.width('100%').constraintSize({ maxHeight: SafeArea.sheetBodyHeight(225) })
      } else if (this.initial && !this.draft.site) {
        LoadingProgress().height(40).width(40)
      } else {
        Text(this.draft.site).width('100%').fontSize(17).fontWeight(FontWeight.Bold).fontColor(AppTheme.currentTextPrimary)
        TabStrip({ labels: ['基本信息', '账号', '功能'], active: this.tab, select: i => this.tab = i })
        Scroll() {
          Column({ space: 12 }) {
            if (this.tab === 0) {
              this.baseFields()
            } else if (this.tab === 1) {
              this.accountFields()
            } else {
              this.flags()
            }
          }.width('100%').padding({ bottom: 10 })
        }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(225) }).align(Alignment.Top)
        if (this.error) {
          Text(this.error).fontColor(AppTheme.danger).fontSize(13)
        }
        Button(this.busy ? '提交中…' : '保存').width('100%').height(44)
          .backgroundColor(AppTheme.currentAccent).onClick(() => this.save())
          .type(ButtonType.Normal)
          .borderRadius(AppTheme.radiusButton)
      }
    }.width('100%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).backgroundColor(AppTheme.currentCardBackground)
    .padding({ left: 18, right: 18, top: 8, bottom: SafeArea.bottomPadding + 12 }).enabled(!this.busy)
  }
}
