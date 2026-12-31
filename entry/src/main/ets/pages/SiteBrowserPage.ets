import { webview } from '@kit.ArkWeb';
import { common } from '@kit.AbilityKit';
import { AppTheme } from '../common/AppTheme';
import { SafeArea } from '../common/SafeArea';
import { ActionLink, confirmAction } from '../components/PageControls';
import { BrowseTarget, browserOrigin } from '../model/SiteConfig';
import { CrossPlatform } from '../common/CrossPlatform';
import { LoadingView } from '../components/Widgets';
import { Logger } from '../common/Logger';

@Entry
@Component
struct SiteBrowserPage {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  @State address: string = '';
  @State title: string = '站点浏览器';
  @State progress: number = 0;
  @State current: string = '';
  @State error: string = '';
  @State blocked: string = '';
  @State targets: BrowseTarget[] = [];
  @State sessionReady: boolean = false;
  private cookie: string = '';
  private localStorage: string = '';
  private userAgent: string = '';
  private localStorageReloaded: boolean = false;
  private initializing: boolean = true;
  private origin: string = '';
  private controller: webview.WebviewController = new webview.WebviewController();

  aboutToAppear(): void {
    const params = this.getUIContext().getRouter().getParams() as Record<string, Object> | undefined;
    const address = String(params?.['url'] ?? '').trim();
    this.origin = browserOrigin(address);
    if (!this.origin) return;
    this.title = String(params?.['name'] || '站点浏览器');
    this.current = address;
    this.address = address;
    this.cookie = String(params?.['cookie'] ?? '').trim();
    this.localStorage = String(params?.['localStorage'] ?? '').trim();
    this.userAgent = String(params?.['userAgent'] ?? '').trim();
    this.prepareSession();
    const links = params?.['targets'];
    if (Array.isArray(links)) {
      this.title = this.title.split(' · ')[0];
      this.targets = (links as BrowseTarget[]).filter(link => !!link && typeof link.address === 'string' &&
        browserOrigin(link.address) === this.origin);
    }
  }

  aboutToDisappear(): void {
    // ArkWeb 的无痕存储在进程内共享。只清理本应用无痕分区，保留外部浏览器数据。
    try {
      this.controller.stop();
    } catch {}
    try {
      webview.WebStorage.deleteAllData(true);
    } catch {}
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
        if (CrossPlatform.hasNativeBridge()) await CrossPlatform.webCookieSet(this.origin, value);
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
      if (this.localStorage) {
        this.controller.loadData(this.bootstrapHtml(), 'text/html', 'UTF-8', this.address, this.address);
        setTimeout(() => this.controller.loadUrl(this.current), 350);
      } else {
        this.controller.loadUrl(this.address);
      }
      this.initializing = false;
    } catch {
      this.error = '内置浏览器初始化失败';
    }
  }

  private async pageEnd(): Promise<void> {
    this.progress = 100;
    const script = this.localStorageScript();
    if (!script || this.localStorageReloaded) return;
    try {
      const result = await this.controller.runJavaScript(script);
      Logger.info('[SiteBrowser] localStorageInjection=' + String(result));
      const count = Number(String(result).replace(/["']/g, '')) || 0;
      this.localStorageReloaded = true;
      if (count > 0) this.controller.loadUrl(this.current);
    } catch {
      this.error = 'LocalStorage 注入失败';
    }
    await this.logSessionState();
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
    if (this.initializing && address === 'about:blank') return false;
    if (browserOrigin(address) === this.origin) return false;
    if (browserOrigin(address)) this.blocked = address;
    else this.error = '无法在应用内打开此链接';
    return true;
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
    Column() {
      Row({ space: 4 }) {
        Button('‹').width(44).height(44).fontSize(26).fontColor(AppTheme.currentTextPrimary)
          .backgroundColor(Color.Transparent).accessibilityText('返回').onClick(() => {
            if (!this.back()) this.getUIContext().getRouter().back();
          })
          .type(ButtonType.Normal)
          .borderRadius(AppTheme.radiusButton)
          Column({ space: 3 }) {
          Text(this.title).fontSize(15).fontWeight(FontWeight.Bold).fontColor(AppTheme.currentTextPrimary)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.origin ? '私密浏览 · ' + this.origin : '无效地址').fontSize(11).fontColor(AppTheme.currentTextMuted)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        if (this.address) {
          ActionLink({ label: '刷新', grow: true, action: () => this.load(this.current) }).layoutWeight(1).width('100%')
          ActionLink({ label: '浏览器', grow: true, action: () => this.external(this.current) }).layoutWeight(1).width('100%')
        }
      }.width('100%').padding({ left: 4, right: 12, top: SafeArea.topPadding, bottom: 8 })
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
      if (this.address && this.sessionReady) {
        Progress({ value: this.progress, total: 100 }).color(AppTheme.currentAccent).width('100%').height(2)
          .opacity(this.progress >= 100 ? 0 : 1)
        Web({ src: 'about:blank', controller: this.controller, incognitoMode: false })
          .javaScriptAccess(true).domStorageAccess(true).fileAccess(false).mixedMode(MixedMode.None)
          .layoutWeight(1)
          .onControllerAttached(() => this.attached())
          .onLoadIntercept(event => event ? this.intercept(event.data) : false)
          .onOverrideUrlLoading(request => this.intercept(request))
          .onProgressChange(event => { this.progress = event.newProgress; })
          .onPageBegin(event => {
            if (browserOrigin(event.url) === this.origin) {
              this.current = event.url;
              this.error = '';
            }
          })
          .onErrorReceive(event => {
            if (event.request.isMainFrame() && !this.blocked) this.error = '网页加载失败，请检查连接后刷新';
          })
          .onPageEnd(() => this.pageEnd())
      } else if (this.address) {
        LoadingView()
      } else {
        Text('请检查站点镜像或链接地址').padding(20).fontSize(14).fontColor(AppTheme.currentTextSecondary)
      }
    }.width('100%').height('100%').backgroundColor(AppTheme.currentBackground)
  }
}
