import { webview } from '@kit.ArkWeb';
import { url } from '@kit.ArkTS';
import { common } from '@kit.AbilityKit';
import { router } from '@kit.ArkUI';
import { AppTheme } from '../common/AppTheme';
import { SafeArea } from '../common/SafeArea';
import { copySensitive } from '../common/Clipboard';
import { GlassSurface } from '../components/GlassSurface';
import { BrowserNavItem } from '../components/BrowserNavItem';
import { CompactIconButton } from '../components/CompactIconButton';
import { ActionLink, confirmAction } from '../components/PageControls';
import { BrowseTarget, browserOrigin, queryPairs, queryValue, SiteConfig } from '../model/SiteConfig';
import { SiteInfo } from '../model/Models';
import { SearchTorrent } from '../model/SearchModels';
import { Http } from '../common/Http';
import { API } from '../common/Api';
import { BrowserToolsPanel } from '../components/BrowserToolsPanel';
import { PushTorrentSheet } from '../components/PushTorrentSheet';
import { CrossPlatform } from '../common/CrossPlatform';
import { LoadingView } from '../components/Widgets';
import { FormField } from '../components/FormControls';
import { BrowserActionRow, BrowserSectionTitle, BrowserSheetFrame } from '../components/BrowserDialogComponents';
import { Logger } from '../common/Logger';
import { localStorageScript } from '../model/BrowserExtraction';

@Entry
@Component
struct SiteBrowserPage {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  @StorageLink('platformName') platformName: string = '';
  @State address: string = '';
  @State title: string = '站点浏览器';
  @State progress: number = 0;
  @State pageStarted: boolean = false;
  @State current: string = '';
  @State error: string = '';
  @State blocked: string = '';
  @State targets: BrowseTarget[] = [];
  @State sessionReady: boolean = false;
  @State canBack: boolean = false;
  @State canForward: boolean = false;
  @State tools: boolean = false;
  @State toolsPanel: boolean = false;
  @State toolAction: string = 'menu';
  @State pendingToolAction: string = '';
  @State finding: boolean = false;
  @State query: string = '';
  @State userAgentMenu: boolean = false;
  @State agentPanel: boolean = false;
  @State diagnostics: string = '';
  @State customAgent: string = '';
  @State site: SiteInfo = new SiteInfo();
  @State siteConfig: SiteConfig = new SiteConfig({});
  @State pushExtracted: boolean = false;
  @State pushItems: SearchTorrent[] = [];
  @State pushCookie: string = '';
  @State panelHeight: number = 0;
  private siteNumericId: number = 0;
  private siteAgent: string = '';
  private closeRequested: boolean = false;
  private navigationTimer: number = -1;
  private loadRetry: number = -1;
  private cookie: string = '';
  private localStorage: string = '';
  private userAgent: string = '';
  private localStorageReloaded: boolean = false;
  private initializing: boolean = true;
  private initialLoadComplete: boolean = false;
  private lastLinkToast: number = 0;
  private origin: string = '';
  private controller: webview.WebviewController = new webview.WebviewController();

  aboutToAppear(): void {
    const params = (this.getUIContext().getRouter().getParams() ?? router.getParams()) as Record<string, Object> | undefined;
    const address = String(params?.['url'] ?? '').trim();
    this.origin = browserOrigin(address);
    if (!this.origin) return;
    this.title = String(params?.['name'] || '站点浏览器');
    this.current = address;
    this.pageStarted = false;
    this.progress = 0;
    this.error = '';
    this.address = address;
    this.initialLoadComplete = false;
    this.cookie = String(params?.['cookie'] ?? '').trim();
    this.localStorage = String(params?.['localStorage'] ?? '').trim();
    this.siteAgent = String(params?.['userAgent'] ?? '').trim();
    this.siteNumericId = Number(params?.['siteNumericId'] ?? 0);
    const siteRecord = params?.['siteRecord'];
    if (siteRecord && typeof siteRecord === 'object' && !Array.isArray(siteRecord)) {
      this.site = SiteInfo.fromJson(siteRecord as Record<string, Object>);
      this.siteNumericId = this.site.id || this.siteNumericId;
    }
    this.loadSiteContext();
    this.userAgent = this.siteAgent;
    this.prepareSession();
    const links = params?.['targets'];
    if (Array.isArray(links)) {
      this.title = this.title.split(' · ')[0];
      this.targets = (links as BrowseTarget[]).filter(link => !!link && typeof link.address === 'string' &&
        browserOrigin(link.address) === this.origin);
    }
  }

  aboutToDisappear(): void {
    if (this.navigationTimer >= 0) clearTimeout(this.navigationTimer);
    if (this.loadRetry >= 0) clearTimeout(this.loadRetry);
    // ArkWeb 的无痕存储在进程内共享。只清理本应用无痕分区，保留外部浏览器数据。
    try {
      this.controller.stop();
    } catch {}
    try {
      webview.WebStorage.deleteAllData(true);
    } catch {}
  }

  private async loadSiteContext(): Promise<void> {
    try {
      const configsRaw = await Http.get<Object>(API.WEBSITE_LIST);
      if (Array.isArray(configsRaw)) {
        const configs = (configsRaw as Record<string, Object>[]).filter((row: Record<string, Object>) => !!row && typeof row === 'object')
          .map((row: Record<string, Object>) => new SiteConfig(row));
        if (!this.site.site && this.siteNumericId > 0) {
          const siteRaw = await Http.get<Record<string, Object>>(API.MYSITE_LIST + '/' + this.siteNumericId);
          this.site = SiteInfo.fromJson(siteRaw);
        }
        if (this.site.site) this.siteConfig = SiteConfig.forBrowser(this.site, configs) ?? new SiteConfig({});
      }
    } catch {}
  }

  private async saveSite(payload: Record<string, Object>): Promise<void> {
    if (!this.site.id) throw new Error('当前页面没有关联站点');
    await Http.put<Object>(API.MYSITE_LIST + '/' + this.site.id, payload);
    if (typeof payload['cookie'] === 'string') this.cookie = String(payload['cookie']);
    if (typeof payload['local_storage'] === 'string') {
      this.localStorage = String(payload['local_storage']);
      this.localStorageReloaded = true;
    }
    const raw = await Http.get<Record<string, Object>>(API.MYSITE_LIST + '/' + this.site.id);
    this.site = SiteInfo.fromJson(raw);
  }

  private async evaluate(script: string): Promise<string> {
    try { return await this.controller.runJavaScript(script); }
    catch { throw new Error('当前页面尚未支持此抓取操作'); }
  }

  private async currentCookie(): Promise<string> {
    try { return await webview.WebCookieManager.fetchCookie(browserOrigin(this.current) || this.origin); }
    catch { return ''; }
  }

  private openTarget(label: string, nextAction: string = ''): void {
    const target = this.targets.find((item: BrowseTarget) => item.label === label);
    if (!target) {
      this.getUIContext().getPromptAction().showToast({ message: '站点未配置' + label });
      return;
    }
    this.tools = false;
    this.toolsPanel = false;
    this.pendingToolAction = nextAction;
    this.load(target.address);
  }

  private siteAddress(rule: string): string {
    try {
      const target = url.URL.parseURL(rule, this.origin + '/');
      return browserOrigin(target.href) === this.origin ? target.href : '';
    } catch { return ''; }
  }

  private openBonusTarget(): void {
    this.tools = false;
    this.toolsPanel = false;
    const address = this.siteConfig.buyPage() ? this.siteAddress(this.siteConfig.buyPage()) : '';
    if (address) {
      this.pendingToolAction = 'bonus';
      this.load(address);
    } else {
      this.openTarget('魔力页面', 'bonus');
    }
  }

  private openToolAction(action: string): void {
    Logger.info('[BrowserTools] openAction=' + action + ' url=' + this.current);
    this.tools = false;
    this.toolAction = action;
    this.toolsPanel = true;
  }

  private matchesCurrentTarget(label: string): boolean {
    const target = this.targets.find((item: BrowseTarget) => item.label === label);
    if (!target || !this.current) return false;
    try {
      const actual = url.URL.parseURL(this.current);
      const expected = url.URL.parseURL(target.address);
      const clean = (value: string): string => value.replace(/\/+$/, '') || '/';
      if (clean(actual.pathname) !== clean(expected.pathname)) return false;
      if (!expected.search || label.startsWith('搜索页') || label === '种子页') return true;
      let matched = true;
      const expectedPairs = queryPairs(expected.search);
      const actualPairs = queryPairs(actual.search);
      Object.keys(expectedPairs).forEach((key: string) => {
        if (actualPairs[key] !== expectedPairs[key]) matched = false;
      });
      return matched;
    } catch { return false; }
  }

  private profileTarget(): string {
    if ((this.siteConfig.page('page_control_panel') && this.siteConfig.matchesPage(this.current,
      this.siteConfig.page('page_control_panel'), this.site)) || this.matchesCurrentTarget('控制中心')) return 'control';
    const matches = !!(this.siteConfig.page('page_user') && this.siteConfig.matchesPage(this.current,
      this.siteConfig.page('page_user'), this.site)) || this.matchesCurrentTarget('个人中心');
    if (!matches) return '';
    try {
      const parsed = url.URL.parseURL(this.current);
      const uid = (queryValue(this.current, 'id') || queryValue(this.current, 'uid')).trim();
      if (uid && this.site.userId && uid !== this.site.userId) return '';
    } catch {}
    return 'profile';
  }

  private torrentListPage(): boolean {
    const configured = this.siteConfig.page('page_torrents') && this.siteConfig.matchesPage(this.current,
      this.siteConfig.page('page_torrents'), this.site);
    const search = this.siteConfig.matchesSearchPage(this.current, this.site);
    const target = this.matchesCurrentTarget('种子页') || this.matchesCurrentTarget('搜索页') ||
      this.matchesCurrentTarget('搜索页 2');
    return !!(configured || search || target);
  }

  private torrentDetailPage(): boolean {
    const configured = this.siteConfig.page('page_detail') && this.siteConfig.matchesPage(this.current,
      this.siteConfig.page('page_detail'), this.site);
    if (configured && (this.siteConfig.rule('detail_title_rule') || this.siteConfig.rule('detail_download_url_rule'))) return true;
    return /(?:\/details?\.php|\/details?\/\d+|\/torrent\/\d+)/i.test(this.current);
  }

  private bonusPage(): boolean {
    const mybonus = this.siteConfig.page('page_mybonus') && this.siteConfig.matchesPage(this.current,
      this.siteConfig.page('page_mybonus'), this.site);
    const buy = this.siteConfig.buyPage() && this.siteConfig.matchesPage(this.current, this.siteConfig.buyPage(), this.site);
    return !!(mybonus || buy || this.matchesCurrentTarget('魔力页面') || /\/(?:mybonus|bonusshop)\.php/i.test(this.current));
  }

  private async syncCurrentAuthorization(): Promise<void> {
    if (!this.site.id) {
      this.getUIContext().getPromptAction().showToast({ message: '当前页面没有关联站点' });
      return;
    }
    try {
      const cookie = (await this.currentCookie()).trim();
      let localStorage = '';
      try {
        const raw = await this.controller.runJavaScript(localStorageScript());
        const parsed = JSON.parse(raw) as Object;
        if (parsed && typeof parsed === 'object' && !Array.isArray(parsed) &&
          Object.keys(parsed as Record<string, Object>).length) {
          localStorage = JSON.stringify(parsed);
        }
      } catch {}
      if (!cookie && !localStorage) {
        this.getUIContext().getPromptAction().showToast({ message: '未检测到 Cookie 或 LocalStorage' });
        return;
      }
      if (!await confirmAction(this.getUIContext(), '同步授权信息',
        '将把当前页面 Cookie 和 LocalStorage 保存到站点「' + this.site.site + '」。')) return;
      const auth = JSON.stringify({ 'cookie': cookie, 'localStorage': localStorage }, null, 2);
      await copySensitive(auth);
      await this.saveSite({ 'cookie': cookie, 'local_storage': localStorage });
      this.getUIContext().getPromptAction().showToast({ message: 'Cookie 与 LocalStorage 已复制并同步' });
    } catch (e) {
      this.getUIContext().getPromptAction().showToast({ message: (e as Error).message || '同步授权失败' });
    }
  }

  @Builder
  private floatingProfileButton() {
    Button({ type: ButtonType.Normal }) {
      SymbolGlyph($r('sys.symbol.person')).fontSize(20).fontColor([AppTheme.currentAccent])
    }.width(42).height(42).padding(0).borderRadius(21).backgroundColor(AppTheme.accentLight)
    .accessibilityText('抓取个人中心信息').id('browser-floating-profile')
    .onClick(() => this.openToolAction(this.profileTarget()))
  }

  @Builder
  private floatingSyncButton() {
    Button({ type: ButtonType.Normal }) {
      SymbolGlyph($r('sys.symbol.link')).fontSize(20).fontColor([AppTheme.currentAccent])
    }.width(42).height(42).padding(0).borderRadius(21).backgroundColor(AppTheme.accentLight)
    .accessibilityText('同步当前站点授权').id('browser-floating-sync')
    .onClick(() => this.syncCurrentAuthorization())
  }

  @Builder
  private floatingTorrentButton() {
    Button({ type: ButtonType.Normal }) {
      SymbolGlyph(this.torrentDetailPage() ? $r('sys.symbol.arrow_down_to_line') : $r('sys.symbol.list_bullet'))
        .fontSize(20).fontColor([AppTheme.currentAccent])
    }.width(42).height(42).padding(0).borderRadius(21).backgroundColor(AppTheme.accentLight)
    .accessibilityText(this.torrentDetailPage() ? '提取种子详情' : '提取种子列表并推送').id('browser-floating-torrent')
    .onClick(() => this.openToolAction(this.torrentDetailPage() ? 'detail' : 'torrents'))
  }

  @Builder
  private floatingBonusButton() {
    Button({ type: ButtonType.Normal }) {
      SymbolGlyph($r('sys.symbol.diamond')).fontSize(20).fontColor([AppTheme.currentAccent])
    }.width(42).height(42).padding(0).borderRadius(21).backgroundColor(AppTheme.warningLight)
    .accessibilityText('魔力商店工具').id('browser-floating-bonus')
    .onClick(() => this.openToolAction('bonus'))
  }

  private hasPageTools(): boolean {
    return this.pageStarted && !!this.current && !this.error &&
      (!!this.profileTarget() || this.torrentListPage() || this.torrentDetailPage() || this.bonusPage());
  }

  @Builder
  private pageToolButtons() {
    Column({ space: 10 }) {
      if (this.profileTarget()) {
        this.floatingProfileButton()
        this.floatingSyncButton()
      }
      if (this.torrentListPage() || this.torrentDetailPage()) this.floatingTorrentButton()
      if (this.bonusPage()) this.floatingBonusButton()
    }.width(54).height('100%').justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
  }

  @Builder
  private floatingPageTools() {
    Stack({ alignContent: Alignment.End }) {
      if (this.hasPageTools()) this.pageToolButtons()
    }.width('100%').height('100%').hitTestBehavior(HitTestMode.Transparent)
  }

  private showExtractedTorrents(items: SearchTorrent[]): void {
    if (!items.length) return;
    this.tools = false;
    this.toolsPanel = false;
    this.prepareExtractedTorrents(items);
  }

  private async prepareExtractedTorrents(items: SearchTorrent[]): Promise<void> {
    const cookie = (await this.currentCookie()).trim();
    if (this.closeRequested) return;
    this.pushCookie = cookie;
    this.pushItems = items.map((item: SearchTorrent) => {
      item.cookie = cookie || item.cookie;
      return item;
    });
    this.pushExtracted = true;
  }

  @Builder
  private browserToolbar() {
    Row({ space: 0 }) {
      BrowserNavItem({ label: '后退', symbol: $r('sys.symbol.chevron_left'), disabled: !this.canBack,
        action: () => this.navigateHistory(-1) })
      BrowserNavItem({ label: '前进', symbol: $r('sys.symbol.chevron_right'), disabled: !this.canForward,
        action: () => this.navigateHistory(1) })
      BrowserNavItem({ label: '刷新', symbol: $r('sys.symbol.arrow_clockwise'), disabled: !this.address,
        action: () => this.load(this.current) })
      BrowserNavItem({ label: 'UA', symbol: $r('sys.symbol.globe_and_keyboard'),
        selected: this.userAgentMenu, disabled: !this.address || !this.sessionReady,
        action: () => { this.userAgentMenu = true; this.agentPanel = true; } })
      BrowserNavItem({ label: '工具', symbol: $r('sys.symbol.ellipsis_circle'),
        selected: this.tools || this.finding, disabled: !this.address,
        action: () => { this.toolAction = 'menu'; this.tools = true; this.toolsPanel = true; } })
    }.width('100%').height('100%').padding({ left: 8, right: 8 })
  }

  private navigateHistory(direction: number): void {
    try {
      if (direction < 0) this.controller.backward();
      else this.controller.forward();
      this.updateHistory();
    } catch {
      this.error = '浏览历史暂不可用';
    }
  }

  private updateHistory(): void {
    try {
      this.canBack = this.controller.accessBackward();
      this.canForward = this.controller.accessForward();
    } catch {
      this.canBack = false;
      this.canForward = false;
    }
  }

  private close(): void {
    if (this.closeRequested) return;
    this.closeRequested = true;
    try {
      router.back();
    } catch {
      this.getUIContext().getRouter().back();
    }
  }

  private async toolResult(action: () => Promise<void>): Promise<void> {
    try {
      await action();
    } catch {
      this.getUIContext().getPromptAction().showToast({ message: '浏览器操作失败' });
    }
  }

  private async copy(value: string): Promise<void> {
    if (!value) throw new Error('没有可复制的内容');
    await copySensitive(value);
    this.getUIContext().getPromptAction().showToast({ message: '已复制' });
  }

  private async showDiagnostics(): Promise<string> {
    const host = browserOrigin(this.current) || this.origin;
    let cookieCount = 0;
    try {
      const cookie = await webview.WebCookieManager.fetchCookie(host);
      cookieCount = cookie.split(';').filter((value: string) => value.includes('=')).length;
    } catch {}
    this.diagnostics = '域名 ' + host + '\n注入 Cookie ' + this.cookie.split(';').filter(v => v.includes('=')).length +
      '\n可用 Cookie ' + cookieCount + '\nUser-Agent ' + (this.userAgent || '系统默认') +
      '\nLocalStorage 配置 ' + (this.localStorage ? '已配置' : '未配置') + '\n页面 ' + this.current;
    return this.diagnostics;
  }

  private async clearCookies(): Promise<void> {
    if (!await confirmAction(this.getUIContext(), '清理当前站点 Cookie',
      '清理 ' + (browserOrigin(this.current) || this.origin) + ' 的浏览数据，页面将刷新。', true)) return;
    try {
      const cookies = await webview.WebCookieManager.fetchCookie(browserOrigin(this.current) || this.origin);
      for (const pair of cookies.split(';')) {
        const name = pair.trim().split('=')[0];
        if (!name) continue;
        try {
          if (CrossPlatform.hasNativeBridge()) await CrossPlatform.webCookieSet(this.current, name + '=; Max-Age=0; Path=/');
          else this.cookieNative(name);
        } catch {}
      }
      this.cookie = '';
      this.localStorage = '';
      this.controller.runJavaScript('try { window.localStorage.clear(); } catch (_) {}');
      this.load(this.current);
      this.getUIContext().getPromptAction().showToast({ message: '当前站点 Cookie 已清理' });
    } catch {
      this.error = '当前站点 Cookie 清理失败';
    }
  }

  private cookieNative(name: string): void {
    const manager = webview.WebCookieManager as Object as Record<string, Object>;
    const config = manager['configCookieSync'] as (address: string, cookie: string, incognito: boolean, httpOnly: boolean) => void;
    config(this.current, name + '=; Max-Age=0; Path=/', false, false);
  }

  private setAgent(value: string): void {
    this.userAgent = value;
    this.userAgentMenu = false;
    this.agentPanel = false;
    this.tools = false;
    try {
      this.controller.setCustomUserAgent(value);
      this.controller.refresh();
    } catch {
      this.error = '切换 User-Agent 失败';
    }
  }

  private async findNext(): Promise<void> {
    const query = this.query.trim();
    if (!query) return;
    const encoded = JSON.stringify(query).replaceAll("<", "\\u003c");
    try {
      const script = '(() => {' +
        'try {' +
        'const needle = ' + encoded + '.toLowerCase();' +
        'const all = document.querySelectorAll("a,button,input,select,textarea");' +
        'const state = window.__harvestFind || { query: "", index: -1 };' +
        'const index = state.query === needle ? state.index : -1;' +
        'for (let n = 1; n <= all.length; n++) {' +
        'const position = (index + n) % all.length;' +
        'const node = all[position];' +
        'if ((node.innerText || node.value || "").toLowerCase().includes(needle)) {' +
        'window.__harvestFind = { query: needle, index: position };' +
        'node.scrollIntoView({block:"center"});' +
        'try { node.focus({preventScroll:true}); } catch (_) {}' +
        'return "true";' +
        '}' +
        '}' +
        'window.__harvestFind = { query: needle, index: -1 }; return "false";' +
        '} catch (_) { return "false"; }' +
        '})()';
      const result = await this.controller.runJavaScript(script);
      if (String(result).replace(/"/g, '') !== 'true') this.error = '当前页面未找到「' + query + '」';
      else this.error = '';
    } catch {
      this.error = '当前页面不支持查找';
    }
  }

  @Builder
  private toolsContent() {
    BrowserToolsPanel({
      currentUrl: this.current,
      initialAction: this.toolAction,
      site: this.site,
      config: this.siteConfig,
      evaluate: script => this.evaluate(script),
      currentCookie: () => this.currentCookie(),
      saveSite: payload => this.saveSite(payload),
      pushTorrents: items => this.showExtractedTorrents(items),
      openTarget: label => this.openTarget(label),
      openBonus: () => this.openBonusTarget(),
      close: () => { this.tools = false; this.toolsPanel = false; },
      copyLink: () => this.toolResult(() => this.copy(this.current)),
      shareLink: () => this.toolResult(() => CrossPlatform.shareText(this.current, this.title)),
      openExternal: () => this.external(this.current),
      openFind: () => { this.tools = false; this.toolsPanel = false; this.finding = true; },
      showDiagnostics: () => this.showDiagnostics(),
      clearCookies: () => this.toolResult(() => this.clearCookies())
    })
  }

  @Builder
  private agentSheet() {
    BrowserSheetFrame({ title: 'User-Agent', subtitle: '选择内置浏览器的标识', symbol: $r('sys.symbol.globe_and_keyboard'),
      close: () => { this.userAgentMenu = false; this.agentPanel = false; }, body: () => { this.agentBody(); } })
  }

  @Builder
  private agentBody() {
    Column({ space: 9 }) {
      BrowserSectionTitle({ title: '常用标识' })
      if (this.siteAgent) this.agentChoice('站点配置', this.siteAgent)
      this.agentChoice('Safari iPhone', 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Mobile/15E148 Safari/604.1')
      this.agentChoice('Safari macOS', 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Safari/605.1.15')
      this.agentChoice('Chrome Android', 'Mozilla/5.0 (Linux; Android 14; Pixel 8 Pro) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36')
      this.agentChoice('系统默认', '')
      BrowserSectionTitle({ title: '自定义' })
      FormField({ label: 'User-Agent 字符串', value: this.customAgent, change: value => this.customAgent = value })
      ActionLink({ label: '使用自定义 User-Agent', selected: true, disabled: !this.customAgent.trim(),
        action: () => this.setAgent(this.customAgent.trim()) })
    }.width('100%')
  }

  @Builder
  private agentChoice(label: string, value: string) {
    BrowserActionRow({ label: label, subtitle: value ? '使用此标识加载网页' : '使用内置浏览器默认标识',
      symbol: $r('sys.symbol.globe_and_keyboard'), selected: this.userAgent === value, action: () => this.setAgent(value) })
  }

  private back(): boolean {
    if (this.blocked) {
      this.blocked = '';
      return true;
    }
    try {
      if (this.controller.accessBackward()) {
        this.controller.backward();
        return true;
      }
    } catch {
      // 尚未挂载 Web 组件。
    }
    return false;
  }

  onBackPress(): boolean {
    return this.back();
  }

  private async prepareSession(): Promise<void> {
    this.sessionReady = false;
    try {
      await this.injectCookies();
    } catch {
      this.error = '站点 Cookie 注入失败，仍可尝试继续浏览';
    } finally {
      this.sessionReady = true;
    }
  }

  private async injectCookies(): Promise<void> {
    if (!this.cookie || !this.origin) return;
    const attributes = ['path', 'domain', 'expires', 'max-age', 'secure', 'httponly', 'samesite', 'priority'];
    for (const part of this.cookie.split(';')) {
      const pair = part.trim();
      const index = pair.indexOf('=');
      if (index <= 0) continue;
      const name = pair.slice(0, index).trim();
      if (!name || attributes.includes(name.toLowerCase())) continue;
      let value = pair + '; Path=/; HttpOnly';
      if (this.origin.startsWith('https://')) value += '; Secure';
      try {
        if (CrossPlatform.hasNativeBridge()) {
          await CrossPlatform.webCookieSet(this.origin, value);
          await new Promise<void>(resolve => setTimeout(resolve, 30));
        }
        else {
          const manager = webview.WebCookieManager as Object as Record<string, Object>;
          const config = manager['configCookieSync'] as (address: string, cookie: string, incognito: boolean, httpOnly: boolean) => void;
          config(this.origin, value, false, true);
        }
      } catch {
        throw new Error('站点 Cookie 注入失败');
      }
    }
  }

  private localStorageScript(): string {
    if (!this.localStorage || !this.origin) return '';
    let host = this.origin;
    const scheme = host.indexOf('://');
    if (scheme >= 0) host = host.slice(scheme + 3);
    host = host.split('/')[0].split(':')[0].toLowerCase();
    const encodedStorage = JSON.stringify(this.localStorage);
    const hosts = [host];
    const baseHost = host.startsWith('www.') ? host.slice(4) : (host.startsWith('m.') ? host.slice(2) : host);
    hosts.push(baseHost, 'www.' + baseHost, 'm.' + baseHost);
    const encodedHost = JSON.stringify(hosts);
    return `(() => {
      const marker = '__harvest_local_storage_injected__';
      try { if (window.sessionStorage.getItem(marker) === 'cleared') return '0'; } catch (_) {}
      if (!${encodedHost}.includes(window.location.hostname.toLowerCase())) return '0';
      const raw = ${encodedStorage};
      const valueText = (value) => {
        if (value === undefined || value === null) return '';
        if (typeof value === 'string') return value;
        if (typeof value === 'object') { try { return JSON.stringify(value); } catch (_) {} }
        return String(value);
      };
      const setItem = (key, value) => {
        if (key === undefined || key === null || String(key).length === 0) return 0;
        window.localStorage.setItem(String(key), valueText(value));
        return 1;
      };
      let count = 0;
      const text = String(raw || '').trim();
      const applyText = (source) => {
        let total = 0;
        source.split(';').forEach((part) => {
          const index = part.indexOf('=');
          if (index > 0) total += setItem(part.slice(0, index).trim(), part.slice(index + 1).trim());
        });
        return total;
      };
      if (text.startsWith('{') || text.startsWith('[')) {
        try {
          const data = JSON.parse(text);
          if (Array.isArray(data)) {
            data.forEach((item) => {
              if (Array.isArray(item) && item.length >= 2) count += setItem(item[0], item[1]);
              else if (item && typeof item === 'object') {
                const key = item.name ?? item.key;
                if (key !== undefined) count += setItem(key, item.value);
              }
            });
          } else if (data && typeof data === 'object') {
            Object.keys(data).forEach((key) => count += setItem(key, data[key]));
          }
        } catch (_) { count = applyText(text); }
      } else { count = applyText(text); }
      if (count > 0) {
        try { window.sessionStorage.setItem(marker, 'injected'); } catch (_) {}
      }
      return String(count);
    })()`;
  }

  private bootstrapHtml(): string {
    const target = JSON.stringify(this.address);
    const script = this.localStorageScript();
    return `<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><script>(function(){try{${script}}catch(e){};window.location.replace(${target});})();</script></head><body></body></html>`;
  }

  private attached(): void {
    try {
      if (this.userAgent) this.controller.setCustomUserAgent(this.userAgent);
      this.initializing = false;
      if (this.loadRetry >= 0) clearTimeout(this.loadRetry);
      this.loadRetry = setTimeout(() => {
        if (!this.pageStarted && !this.closeRequested) {
          try {
            this.controller.loadUrl(this.current || this.address);
          } catch {
            this.error = '网页加载失败，请刷新重试';
          }
        }
      }, 800);
    } catch {
      this.error = '内置浏览器初始化失败';
    }
  }

  private async pageEnd(): Promise<void> {
    this.progress = 100;
    this.pageStarted = true;
    this.initialLoadComplete = true;
    this.error = '';
    const script = this.localStorageScript();
    if (script && !this.localStorageReloaded) {
      try {
        const result = await this.controller.runJavaScript(script);
        Logger.info('[SiteBrowser] localStorageInjection=' + String(result));
        const count = Number(String(result).replace(/["']/g, '')) || 0;
        this.localStorageReloaded = true;
        if (count > 0) {
          this.pageStarted = false;
          this.controller.loadUrl(this.current);
          return;
        }
      } catch {
        this.error = 'LocalStorage 注入失败';
      }
    }
    await this.logSessionState();
    if (this.pendingToolAction && !this.closeRequested) {
      const action = this.pendingToolAction;
      this.pendingToolAction = '';
      this.openToolAction(action);
    }
  }

  private async logSessionState(): Promise<void> {
    try {
      const browserState = await this.controller.runJavaScript('JSON.stringify({host:window.location.hostname,localStorage:Object.keys(window.localStorage).join("|")})');
      let nativeCookieCount = 0;
      try {
        const nativeCookie = await webview.WebCookieManager.fetchCookie(this.origin);
        nativeCookieCount = nativeCookie.split(';').filter((value: string) => value.includes('=')).length;
      } catch {}
      Logger.info('[SiteBrowser] configuredCookie=' + this.cookie.split(';').filter(v => v.includes('=')).length +
        ' nativeCookie=' + nativeCookieCount + ' state=' + browserState);
    } catch {}
  }

  private load(address: string): void {
    if (!this.origin || browserOrigin(address) !== this.origin) return;
    this.blocked = '';
    this.error = '';
    this.pageStarted = false;
    this.progress = 0;
    try {
      this.controller.loadUrl(address);
    } catch {
      this.error = '网页未就绪，请重试';
    }
  }

  private async openExternal(url: string): Promise<void> {
    try {
      await CrossPlatform.openUrl(url);
    } catch {
      this.error = '无法打开系统浏览器';
    }
  }

  private intercept(request: WebResourceRequest): boolean {
    if (!request.isMainFrame()) return false;
    const address = request.getRequestUrl();
    if (address === 'about:blank' || address.startsWith('about:blank#') ||
      address.startsWith('data:') || address.startsWith('blob:')) return false;
    if (browserOrigin(address) === this.origin) return false;
    if (browserOrigin(address)) this.blocked = address;
    else if (this.initialLoadComplete) this.toastUnsupportedLink();
    return true;
  }

  private toastUnsupportedLink(): void {
    const now = Date.now();
    if (now - this.lastLinkToast < 1500) return;
    this.lastLinkToast = now;
    this.getUIContext().getPromptAction().showToast({ message: '无法在应用内打开此链接' });
  }

  private async external(address: string): Promise<void> {
    const origin = browserOrigin(address);
    const ctx = this.getUIContext();
    if (!origin || !await confirmAction(ctx, '在浏览器打开', '即将离开当前私密窗口，访问 ' + origin + '。')) return;
    try {
      await CrossPlatform.openUrl(address);
    } catch {
      ctx.getPromptAction().showToast({ message: '无法打开外部浏览器' });
    }
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column() {
      Row({ space: 4 }) {
        Button('关闭').width(64).height(48).fontSize(14).fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.currentTextPrimary).backgroundColor(AppTheme.currentSurface)
          .accessibilityText('关闭浏览器').onClick(() => this.close())
          .type(ButtonType.Normal).padding({ left: 8, right: 8 }).margin({ left: 6, right: 4 })
          .borderRadius(AppTheme.radiusButton)
          Column({ space: 3 }) {
          Text(this.title).fontSize(15).fontWeight(FontWeight.Bold).fontColor(AppTheme.currentTextPrimary)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.origin ? '私密浏览 · ' + this.origin : '无效地址').fontSize(11).fontColor(AppTheme.currentTextMuted)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        if (this.address) {
          ActionLink({ label: '浏览器', grow: true, action: () => this.external(this.current) }).layoutWeight(1).width('100%')
        }
      }.width('100%').padding({ left: 4, right: 12, top: SafeArea.topPadding, bottom: 8 })
        .zIndex(10).backgroundColor(AppTheme.currentBackground).hitTestBehavior(HitTestMode.Transparent)
      if (this.targets.length > 1) {
        Scroll() {
          Row({ space: 6 }) {
            ForEach(this.targets, (target: BrowseTarget) => {
              ActionLink({ label: target.label, inline: true, selected: this.current === target.address, action: () => this.load(target.address) })
            }, (target: BrowseTarget) => target.label + target.address)
          }.padding({ left: 10, right: 10 })
        }.width('100%').scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).align(Alignment.Start).margin({ bottom: 6 })
      }
      if (this.blocked) {
        Row({ space: 6 }) {
          Text('已阻止跳转至 ' + browserOrigin(this.blocked)).fontSize(13).fontColor(AppTheme.currentTextPrimary).layoutWeight(1)
          ActionLink({ label: '取消', grow: true, action: () => this.blocked = '' }).layoutWeight(1).width('100%')
          ActionLink({ label: '外部打开', grow: true, action: () => this.external(this.blocked) }).layoutWeight(1).width('100%')
        }.width('100%').padding(10)
      } else if (this.error) {
        Text(this.error).fontColor(AppTheme.danger).fontSize(14).padding(10)
      }
      if (this.finding) {
        Row({ space: 8 }) {
          TextInput({ text: this.query, placeholder: '查找网页中的文字' }).layoutWeight(1).height(40)
            .backgroundColor(AppTheme.currentSurface).borderRadius(AppTheme.radiusButton).onChange(v => this.query = v)
            .onSubmit(() => this.findNext())
          ActionLink({ label: '下一个', inline: true, action: () => this.findNext() })
          ActionLink({ label: '关闭', inline: true, action: () => { this.finding = false; this.error = ''; } })
        }.width('100%').padding({ left: 10, right: 10 })
      }
      if (this.address && this.sessionReady) {
        Progress({ value: this.progress, total: 100 }).color(AppTheme.currentAccent).width('100%').height(2)
          .opacity(this.progress >= 100 ? 0 : 1)
        Stack({ alignContent: Alignment.Center }) {
          Row() {
          Web({ src: this.address, controller: this.controller, incognitoMode: false })
          .javaScriptAccess(true).domStorageAccess(true).fileAccess(false).mixedMode(MixedMode.None)
          .layoutWeight(1)
          .onControllerAttached(() => this.attached())
          .onLoadIntercept(event => event ? this.intercept(event.data) : false)
          .onOverrideUrlLoading(request => this.intercept(request))
          .onProgressChange(event => {
            this.progress = event.newProgress;
            if (event.newProgress >= 100) this.pageStarted = true;
            this.updateHistory();
          })
          .onRefreshAccessedHistory(() => this.updateHistory())
          .onTitleReceive(event => { if (event.title.trim()) this.title = event.title.trim(); })
          .onPageBegin(event => {
            if (browserOrigin(event.url) === this.origin) {
              this.pageStarted = false;
              this.current = event.url;
              if (this.error === '无法在应用内打开此链接') this.error = '';
              else this.error = '';
              this.updateHistory();
            }
          })
          .onErrorReceive(event => {
            if (event.request.isMainFrame() && !this.blocked) this.error = '网页加载失败，请检查连接后刷新';
          })
          .onPageEnd(() => this.pageEnd())
          // iOS WKWebView intercepts touches within its native bounds, including ArkUI overlays.
          if (this.platformName === 'Apple' && this.hasPageTools()) this.pageToolButtons()
          }.width('100%').height('100%')
          if (this.platformName !== 'Apple') this.floatingPageTools()
          if (!this.pageStarted && !this.error) {
            Column({ space: 10 }) {
              LoadingProgress().width(36).height(36)
              Text('正在加载站点…').fontSize(13).fontColor(AppTheme.currentTextSecondary)
            }.width('100%').height('100%').justifyContent(FlexAlign.Center)
              .backgroundColor(AppTheme.currentBackground)
          }
        }.layoutWeight(1).width('100%')
      } else if (this.address) {
        LoadingView()
      } else {
        Text('请检查站点镜像或链接地址').padding(20).fontSize(14).fontColor(AppTheme.currentTextSecondary)
      }
      Column() {
        GlassSurface({
          cornerRadius: AppTheme.radiusCard,
          highlightInset: 5,
          body: () => {
            this.browserToolbar()
          }
        }).width('100%').height(58)
      }.width('100%').height(SafeArea.bottomPadding + 72)
        .padding({ left: 12, right: 12, top: 6, bottom: SafeArea.bottomPadding + 8 }).zIndex(10)
      }.width('100%').height('100%').backgroundColor(AppTheme.currentBackground)
      if (this.agentPanel) {
        Stack({ alignContent: Alignment.Center }) {
          Column().width('100%').height('100%').backgroundColor('#66000000')
            .onClick(() => { this.userAgentMenu = false; this.agentPanel = false; })
          Column() {
            this.agentSheet()
          }.width('92%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight })
            .backgroundColor(AppTheme.currentCardBackground).borderRadius(22).clip(true)
            .shadow({ radius: 24, color: '#33000000', offsetY: 8 })
        }.width('100%').height('100%')
          .padding({ top: SafeArea.topPadding + 12, bottom: SafeArea.bottomPadding + 12 }).zIndex(31)
      }
      if (this.toolsPanel) {
        Stack({ alignContent: Alignment.Center }) {
          Column().width('100%').height('100%').backgroundColor('#66000000')
            .onClick(() => { this.tools = false; this.toolsPanel = false; })
          Column() {
            this.toolsContent()
          }.width('92%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight })
            .backgroundColor(AppTheme.currentCardBackground).borderRadius(22).clip(true)
            .shadow({ radius: 24, color: '#33000000', offsetY: 8 })
        }.width('100%').height('100%')
          .padding({ top: SafeArea.topPadding + 12, bottom: SafeArea.bottomPadding + 12 }).zIndex(30)
      }
      if (this.pushExtracted) {
        Stack({ alignContent: Alignment.Center }) {
          Column().width('100%').height('100%').backgroundColor('#66000000')
            .onClick(() => this.pushExtracted = false)
          Column() {
            PushTorrentSheet({ resources: this.pushItems, sites: [this.site], initialCookie: this.pushCookie,
              initialSiteId: this.site.site, close: () => this.pushExtracted = false })
          }.width('92%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight })
            .backgroundColor(AppTheme.currentCardBackground).borderRadius(22).clip(true)
            .shadow({ radius: 24, color: '#33000000', offsetY: 8 })
        }.width('100%').height('100%')
          .padding({ top: SafeArea.topPadding + 12, bottom: SafeArea.bottomPadding + 12 }).zIndex(32)
      }
    }.width('100%').height('100%').backgroundColor(AppTheme.currentBackground)

  }
}
