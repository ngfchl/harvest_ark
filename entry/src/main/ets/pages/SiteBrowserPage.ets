import { webview } from '@kit.ArkWeb';
import { common } from '@kit.AbilityKit';
import { AppTheme } from '../common/AppTheme';
import { SafeArea } from '../common/SafeArea';
import { ActionLink, confirmAction } from '../components/PageControls';
import { BrowseTarget, browserOrigin } from '../model/SiteConfig';

@Entry
@Component
struct SiteBrowserPage {
  @State address: string = '';
  @State title: string = '站点浏览器';
  @State progress: number = 0;
  @State current: string = '';
  @State error: string = '';
  @State blocked: string = '';
  @State targets: BrowseTarget[] = [];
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
      webview.WebCookieManager.clearAllCookiesSync(true);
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

  private intercept(request: WebResourceRequest): boolean {
    if (!request.isMainFrame()) return false;
    const address = request.getRequestUrl();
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
      await (ctx.getHostContext() as common.UIAbilityContext).openLink(address, { appLinkingOnly: false });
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
      if (this.address) {
        Progress({ value: this.progress, total: 100 }).color(AppTheme.currentAccent).width('100%').height(2)
          .opacity(this.progress >= 100 ? 0 : 1)
        Web({ src: this.address, controller: this.controller, incognitoMode: true })
          .javaScriptAccess(true).domStorageAccess(true).fileAccess(false).mixedMode(MixedMode.None)
          .multiWindowAccess(false).layoutWeight(1)
          .onControllerAttached(() => {
            try {
              webview.WebCookieManager.clearAllCookiesSync(true);
              webview.WebStorage.deleteAllData(true);
            } catch {
              this.error = '私密窗口初始化失败';
            }
          })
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
          .onPageEnd(() => this.progress = 100)
      } else {
        Text('请检查站点镜像或链接地址').padding(20).fontSize(14).fontColor(AppTheme.currentTextSecondary)
      }
    }.width('100%').height('100%').backgroundColor(AppTheme.currentBackground)
  }
}
