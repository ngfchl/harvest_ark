import { AppTheme } from '../common/AppTheme';
import { Logger } from '../common/Logger';
import { formatSize } from './Widgets';
import { copySensitive } from '../common/Clipboard';
import { confirmAction } from './PageControls';
import { FormField } from './FormControls';
import { ActionLink } from './PageControls';
import { SiteConfig } from '../model/SiteConfig';
import { SiteInfo } from '../model/Models';
import { SearchTorrent } from '../model/SearchModels';
import { BrowserActionRow, BrowserActionTile, BrowserMessageBanner, BrowserSectionTitle, BrowserSheetFrame } from './BrowserDialogComponents';
import { BrowserBonusItem, BrowserBonusPage, BrowserProfileMetric, bonusScript, bonusSubmitScript,
  localStorageScript, parseBonusPage, parseProfile, parseTorrentDetail, parseTorrents, profileSavePayload,
  profileScript, torrentDetailScript, torrentScript } from '../model/BrowserExtraction';

@Component
export struct BrowserToolsPanel {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  currentUrl: string = '';
  site: SiteInfo = new SiteInfo();
  config: SiteConfig = new SiteConfig({});
  @Prop @Watch('initialActionChanged') initialAction: string = 'menu';
  evaluate: (script: string) => Promise<string> = async () => '';
  currentCookie: () => Promise<string> = async () => '';
  saveSite: (payload: Record<string, Object>) => Promise<void> = async () => {};
  pushTorrents: (items: SearchTorrent[]) => void = () => {};
  openTarget: (label: string) => void = () => {};
  openBonus: () => void = () => {};
  close: () => void = () => {};
  copyLink: () => void = () => {};
  shareLink: () => void = () => {};
  openExternal: () => void = () => {};
  openFind: () => void = () => {};
  showDiagnostics: () => Promise<string> = async () => '';
  clearCookies: () => void = () => {};
  @State mode: string = 'menu';
  @State busy: boolean = false;
  @State error: string = '';
  @State status: string = '';
  @State diagnostics: string = '';
  @State metrics: BrowserProfileMetric[] = [];
  @State torrents: SearchTorrent[] = [];
  @State selectedTorrents: number[] = [];
  @State bonusPage: BrowserBonusPage = new BrowserBonusPage();
  @State selectedBonus: number = -1;
  @State quantity: string = '1';
  @State delay: string = '3';
  private stopped: boolean = false;
  private alive: boolean = true;
  private handledAction: string = '';
  private operationSerial: number = 0;

  aboutToAppear(): void {
    setTimeout(() => this.initialActionChanged(), 0);
  }

  private initialActionChanged(): void {
    const action = this.initialAction;
    if (!this.alive || !action || action === this.handledAction) return;
    this.handledAction = action;
    Logger.info('[BrowserTools] initialAction=' + action + ' url=' + this.currentUrl);
    if (action === 'profile') this.scrapeProfile('user');
    else if (action === 'control') this.scrapeProfile('control');
    else if (action === 'sync') this.syncStorage();
    else if (action === 'torrents') this.scrapeTorrents();
    else if (action === 'detail') this.scrapeDetail();
    else if (action === 'bonus') this.scrapeBonus();
    else if (action === 'diagnostics') this.runDiagnostics();
  }

  aboutToDisappear(): void { this.stopped = true; this.alive = false; }

  private toast(message: string): void {
    if (!this.alive) return;
    this.status = message;
    this.getUIContext().getPromptAction().showToast({ message });
  }

  private run(action: () => Promise<void>): void {
    if (this.busy) return;
    this.operationSerial++;
    this.busy = true;
    this.error = '';
    this.status = '';
    action().catch((e: Error) => { if (this.alive) this.error = e.message || '浏览器工具执行失败'; })
      .finally(() => { if (this.alive) this.busy = false; });
  }

  private runDiagnostics(): void {
    this.run(async () => {
      const operation = this.operationSerial;
      const text = await this.showDiagnostics();
      if (!this.alive || operation !== this.operationSerial) return;
      this.diagnostics = text;
      this.mode = 'diagnostics';
    });
  }

  private returnToMenu(): void {
    this.operationSerial++;
    this.mode = 'menu';
    this.busy = false;
    this.error = '';
    this.status = '';
  }

  private scrapeProfile(target: string): void {
    this.run(async () => {
      const operation = this.operationSerial;
      const page = target === 'control' ? this.config.page('page_control_panel') : this.config.page('page_user');
      if (page && !this.config.matchesPage(this.currentUrl, page, this.site)) {
        this.openTarget(target === 'control' ? '控制中心' : '个人中心');
        this.toast('已打开目标页面，请加载后再次抓取');
        return;
      }
      const raw = await this.evaluate(profileScript(this.config));
      if (!this.alive || operation !== this.operationSerial) return;
      this.metrics = parseProfile(raw, this.config);
      this.mode = 'profile';
      if (!this.metrics.length) throw new Error('未抓取到用户信息，请确认站点配置和登录状态');
      this.status = '已抓取 ' + this.metrics.length + ' 项信息';
    });
  }

  private async saveProfile(): Promise<void> {
    const payload = profileSavePayload(this.metrics, await this.currentCookie());
    try {
      const storageRaw = await this.evaluate(localStorageScript());
      const parsed = JSON.parse(storageRaw) as Object;
      if (parsed && typeof parsed === 'object' && !Array.isArray(parsed) &&
        Object.keys(parsed as Record<string, Object>).length) {
        payload['local_storage'] = JSON.stringify(parsed);
      }
    } catch {}
    if (!Object.keys(payload).length) throw new Error('没有可保存的信息');
    if (!await confirmAction(this.getUIContext(), '保存抓取信息',
      '将更新站点「' + this.site.site + '」的用户信息。确认继续？')) return;
    await this.saveSite(payload);
    this.toast('站点信息已保存');
  }

  private syncStorage(): void {
    this.run(async () => {
      const operation = this.operationSerial;
      if (!this.site.id) throw new Error('当前浏览页面没有关联的站点记录');
      const cookie = (await this.currentCookie()).trim();
      const raw = await this.evaluate(localStorageScript());
      const localStorage = raw.trim();
      let storageObject: Object | null = null;
      try {
        const parsed = JSON.parse(raw) as Object;
        if (parsed && typeof parsed === 'object' && !Array.isArray(parsed)) storageObject = parsed;
      } catch {}
      if (!cookie && (!storageObject || !Object.keys(storageObject as Record<string, Object>).length)) {
        throw new Error('未检测到 Cookie 或 LocalStorage');
      }
      const localStorageText = storageObject ? JSON.stringify(storageObject) : '';
      if (!await confirmAction(this.getUIContext(), '同步授权信息',
        '将把当前页面 Cookie 和 LocalStorage 保存到站点「' + this.site.site + '」。')) return;
      const auth = JSON.stringify({ 'cookie': cookie, 'localStorage': localStorageText }, null, 2);
      await copySensitive(auth);
      if (!this.alive || operation !== this.operationSerial) return;
      await this.saveSite({ 'cookie': cookie, 'local_storage': localStorageText });
      this.toast('Cookie 与 LocalStorage 已复制并同步');
    });
  }

  private scrapeTorrents(): void {
    this.run(async () => {
      const operation = this.operationSerial;
      const raw = await this.evaluate(torrentScript(this.config));
      if (!this.alive || operation !== this.operationSerial) return;
      this.torrents = parseTorrents(raw, this.site);
      this.selectedTorrents = this.torrents.map((_: SearchTorrent, i: number) => i);
      this.mode = 'torrents';
      if (!this.torrents.length) throw new Error('未抓取到种子列表');
      this.status = '已抓取 ' + this.torrents.length + ' 条种子';
    });
  }

  private scrapeDetail(): void {
    this.run(async () => {
      const operation = this.operationSerial;
      const raw = await this.evaluate(torrentDetailScript(this.config));
      if (!this.alive || operation !== this.operationSerial) return;
      const item = parseTorrentDetail(raw, this.site);
      if (!item) throw new Error('未抓取到种子详情');
      this.pushTorrents([item]);
    });
  }

  private toggleTorrent(index: number): void {
    this.selectedTorrents = this.selectedTorrents.includes(index) ?
      this.selectedTorrents.filter(value => value !== index) : this.selectedTorrents.concat(index);
  }

  private pushSelected(): void {
    const items = this.torrents.filter((_: SearchTorrent, i: number) => this.selectedTorrents.includes(i));
    if (!items.length) {
      this.error = '请先选择种子';
      return;
    }
    this.pushTorrents(items);
  }

  private scrapeBonus(): void {
    this.run(async () => {
      const operation = this.operationSerial;
      const buyPage = this.config.buyPage();
      if (buyPage && !this.config.matchesPage(this.currentUrl, buyPage, this.site)) {
        this.openBonus();
        return;
      }
      const raw = await this.evaluate(bonusScript(this.config, this.site.bonus));
      if (!this.alive || operation !== this.operationSerial) return;
      const page = parseBonusPage(raw);
      Logger.info('[BrowserBonus] current=' + (page ? page.currentBonus : 0) + ' items=' + (page ? page.items.length : 0));
      if (!page || !page.items.length) throw new Error('未识别到可兑换项目，请打开魔力兑换页面');
      if (page.currentBonus <= 0 && this.site.bonus > 0) page.currentBonus = this.site.bonus;
      this.bonusPage = page;
      this.selectedBonus = 0;
      this.mode = 'bonus';
      this.status = '当前魔力 ' + page.currentBonus + '，找到 ' + page.items.length + ' 项';
    });
  }

  private async exchangeBonus(): Promise<void> {
    const item = this.bonusPage.items[this.selectedBonus];
    const count = Number(this.quantity);
    const delaySeconds = Number(this.delay);
    if (!item || !Number.isInteger(count) || count < 1 || count > 100 ||
      !Number.isInteger(delaySeconds) || delaySeconds < 1 || delaySeconds > 300) {
      throw new Error('兑换数量应为 1–100，间隔应为 1–300 秒');
    }
    if (item.cost > 0 && item.cost * count > this.bonusPage.currentBonus) throw new Error('当前魔力不足');
    const estimate = item.cost > 0 ? '，预计消耗 ' + (item.cost * count) + ' 魔力' : '，具体消耗以站点返回为准';
    if (!await confirmAction(this.getUIContext(), '确认魔力兑换',
      item.name + ' × ' + count + estimate + '。该操作会提交兑换请求。', true)) return;
    this.stopped = false;
    for (let i = 0; i < count && !this.stopped && this.alive; i++) {
      this.status = '正在兑换 ' + (i + 1) + ' / ' + count;
      const result = await this.evaluate(bonusSubmitScript(item));
      if (result.includes('error') || result.includes('fail')) {
        throw new Error('第 ' + (i + 1) + ' 次兑换失败：' + result);
      }
      if (item.cost > 0) {
        const remaining = this.bonusPage.currentBonus - item.cost * (i + 1);
        if (remaining < item.cost) {
          this.status = '魔力不足，已停止后续兑换';
          break;
        }
      }
      if (i < count - 1 && !this.stopped) {
        for (let seconds = delaySeconds; seconds > 0 && !this.stopped && this.alive; seconds--) {
          this.status = '已提交 ' + (i + 1) + ' / ' + count + '，' + seconds + ' 秒后继续';
          await new Promise<void>(resolve => setTimeout(resolve, 1000));
        }
      }
    }
    this.status = this.stopped ? '已停止后续兑换' : '兑换请求已提交，请刷新页面核对余额';
    this.getUIContext().getPromptAction().showToast({ message: this.status });
  }

  private selectBonus(index: number): void {
    this.selectedBonus = index;
    this.quantity = '1';
  }

  private modeTitle(): string {
    if (this.mode === 'profile') return '账号信息';
    if (this.mode === 'torrents') return '种子列表';
    if (this.mode === 'bonus') return '魔力兑换';
    if (this.mode === 'diagnostics') return '授权诊断';
    return '浏览器工具';
  }

  private modeSubtitle(): string {
    if (this.mode === 'torrents') return '已选择 ' + this.selectedTorrents.length + ' / ' + this.torrents.length + ' 条';
    if (this.mode === 'profile') return this.metrics.length + ' 项站点信息';
    if (this.mode === 'bonus') return '当前魔力 ' + this.bonusPage.currentBonus;
    if (this.mode === 'diagnostics') return '当前站点的登录与存储状态';
    return this.site.nickname || this.site.site || '当前站点';
  }

  private modeSymbol(): Resource {
    if (this.mode === 'profile') return $r('sys.symbol.person');
    if (this.mode === 'torrents') return $r('sys.symbol.list_bullet');
    if (this.mode === 'bonus') return $r('sys.symbol.diamond');
    if (this.mode === 'diagnostics') return $r('sys.symbol.globe_and_keyboard');
    return $r('sys.symbol.ellipsis_circle');
  }

  @Builder
  private menu() {
    Column({ space: 12 }) {
      BrowserSectionTitle({ title: '浏览操作' })
      GridRow({ columns: 2, gutter: { x: 10, y: 10 } }) {
        GridCol() { BrowserActionTile({ label: '复制链接', symbol: $r('sys.symbol.doc_text'), action: this.copyLink }) }
        GridCol() { BrowserActionTile({ label: '分享链接', symbol: $r('sys.symbol.arrow_down_to_line'), action: this.shareLink }) }
        GridCol() { BrowserActionTile({ label: '外部浏览器', symbol: $r('sys.symbol.globe_and_keyboard'), action: this.openExternal }) }
        GridCol() { BrowserActionTile({ label: '页面内查找', symbol: $r('sys.symbol.magnifyingglass'), action: this.openFind }) }
      }.width('100%')
      BrowserSectionTitle({ title: '站点授权' })
      BrowserActionRow({ label: '同步 Cookie / LocalStorage', subtitle: '复制并保存当前站点授权',
        symbol: $r('sys.symbol.link'), action: () => this.syncStorage() })
      BrowserActionRow({ label: '授权诊断', subtitle: '查看域名、Cookie 与 LocalStorage 状态',
        symbol: $r('sys.symbol.globe_and_keyboard'), action: () => this.runDiagnostics() })
      BrowserActionRow({ label: '清理当前站点 Cookie', symbol: $r('sys.symbol.trash'), danger: true, action: this.clearCookies })
      BrowserSectionTitle({ title: '快速前往' })
      GridRow({ columns: 2, gutter: { x: 10, y: 10 } }) {
        GridCol() { BrowserActionTile({ label: '个人中心', symbol: $r('sys.symbol.person'), action: () => this.openTarget('个人中心') }) }
        GridCol() { BrowserActionTile({ label: '控制面板', symbol: $r('sys.symbol.gearshape'), action: () => this.openTarget('控制中心') }) }
        GridCol() { BrowserActionTile({ label: '种子页', symbol: $r('sys.symbol.list_bullet'), action: () => this.openTarget('种子页') }) }
        GridCol() { BrowserActionTile({ label: '魔力页面', symbol: $r('sys.symbol.diamond'), action: () => this.openTarget('魔力页面') }) }
      }.width('100%')
    }.width('100%')
  }

  @Builder
  private profile() {
    Column({ space: 9 }) {
      BrowserSectionTitle({ title: '账号资料' })
      ForEach(this.metrics, (item: BrowserProfileMetric) => {
        Row({ space: 10 }) {
          Text(item.label).fontSize(12).fontColor(AppTheme.currentTextSecondary).width(82)
          Text(item.value).fontSize(14).fontWeight(FontWeight.Medium).fontColor(AppTheme.currentTextPrimary)
            .layoutWeight(1).maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
        }.width('100%').constraintSize({ minHeight: 44 }).padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .alignItems(VerticalAlign.Center).backgroundColor(AppTheme.currentSurface).borderRadius(12)
        .border({ width: 0.5, color: AppTheme.currentBorder })
      }, (item: BrowserProfileMetric) => item.key + item.rawValue + item.value)
    }.width('100%')
  }

  @Builder
  private torrentList() {
    Column({ space: 9 }) {
      Row({ space: 8 }) {
        Text('已选 ' + this.selectedTorrents.length + ' 条').fontSize(12).fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.currentTextSecondary).layoutWeight(1)
        ActionLink({ label: '全选', inline: true, compact: true, action: () => this.selectedTorrents = this.torrents.map((_: SearchTorrent, i: number) => i) })
        ActionLink({ label: '清空', inline: true, compact: true, action: () => this.selectedTorrents = [] })
      }.width('100%')
      ForEach(this.torrents, (item: SearchTorrent, index: number) => {
        BrowserActionRow({ label: item.title,
          subtitle: [item.size ? '大小 ' + formatSize(item.size) : '', item.seeders ? '做种 ' + item.seeders : ''].filter(v => !!v).join(' · '),
          symbol: $r('sys.symbol.doc_text'), selected: this.selectedTorrents.includes(index),
          action: () => this.toggleTorrent(index) })
      }, (item: SearchTorrent, index: number) => index + ':' + item.title + item.detailUrl)
    }.width('100%')
  }

  @Builder
  private bonus() {
    Column({ space: 10 }) {
      Row({ space: 10 }) {
        SymbolGlyph($r('sys.symbol.diamond')).fontSize(22).fontColor([AppTheme.warning])
        Column({ space: 2 }) {
          Text('当前魔力').fontSize(11).fontColor(AppTheme.currentTextSecondary)
          Text(String(this.bonusPage.currentBonus)).fontSize(20).fontWeight(FontWeight.Bold)
            .fontColor(AppTheme.currentTextPrimary)
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      }.width('100%').padding(13).backgroundColor(AppTheme.warningLight).borderRadius(13)
      ForEach(this.bonusPage.items, (item: BrowserBonusItem, index: number) => {
        BrowserActionRow({ label: item.name, subtitle: item.cost > 0 ? item.cost + ' 魔力' : '按站点规则兑换',
          symbol: $r('sys.symbol.diamond'), selected: this.selectedBonus === index, action: () => this.selectBonus(index) })
      }, (item: BrowserBonusItem, index: number) => index + ':' + item.optionValue)
      if (this.selectedBonus >= 0) {
        Row({ space: 10 }) {
          FormField({ label: '兑换数量（1–100）', value: this.quantity, type: InputType.Number,
            change: value => this.quantity = value }).layoutWeight(1)
          FormField({ label: '每次间隔（秒）', value: this.delay, type: InputType.Number,
            change: value => this.delay = value }).layoutWeight(1)
        }.width('100%').alignItems(VerticalAlign.Top).padding(12)
        .backgroundColor(AppTheme.currentSurface).borderRadius(13)
        Button('确认兑换').width('100%').height(44).type(ButtonType.Normal)
          .fontColor(AppTheme.onAccent).backgroundColor(AppTheme.danger).borderRadius(AppTheme.radiusButton)
          .enabled(!this.busy).onClick(() => this.run(() => this.exchangeBonus()))
        if (this.busy) ActionLink({ label: '停止后续兑换', danger: true, action: () => this.stopped = true })
      }
    }.width('100%')
  }

  @Builder
  private diagnosticsPanel() {
    Column({ space: 10 }) {
      Text(this.diagnostics).fontSize(13).fontColor(AppTheme.currentTextPrimary).width('100%')
        .lineHeight(21).copyOption(CopyOptions.LocalDevice).padding(13)
        .backgroundColor(AppTheme.currentSurface).borderRadius(13)
      ActionLink({ label: '复制诊断信息', selected: true, action: () => {
        copySensitive(this.diagnostics).then(() => this.toast('诊断信息已复制'));
      } })
    }.width('100%')
  }

  @Builder
  private primaryFooter() {
    Column() {
      if (this.mode === 'torrents') {
        ActionLink({ label: '选择下载器并推送 ' + this.selectedTorrents.length + ' 条', selected: true,
          disabled: this.busy || !this.selectedTorrents.length, action: () => this.pushSelected() })
      } else if (this.mode === 'profile') {
        ActionLink({ label: '保存到站点', selected: true, disabled: this.busy,
          action: () => this.run(() => this.saveProfile()) })
      }
    }.width('100%').padding({ top: 2 })
  }

  @Builder
  private content() {
    Column({ space: 12 }) {
      if (this.error) BrowserMessageBanner({ text: this.error, kind: 'error' })
      if (this.status) BrowserMessageBanner({ text: this.status, kind: 'success' })
      if (this.busy) {
        Row({ space: 8 }) {
          LoadingProgress().width(20).height(20)
          Text('正在处理…').fontSize(12).fontColor(AppTheme.currentTextSecondary)
        }.width('100%').justifyContent(FlexAlign.Center).padding(8)
      }
      if (this.mode === 'menu') this.menu();
      else if (this.mode === 'profile') this.profile();
      else if (this.mode === 'torrents') this.torrentList();
      else if (this.mode === 'bonus') this.bonus();
      else this.diagnosticsPanel();
    }.width('100%').padding({ bottom: 2 })
  }

  build() {
    BrowserSheetFrame({ title: this.modeTitle(), subtitle: this.modeSubtitle(), symbol: this.modeSymbol(),
      hasFooter: this.mode === 'torrents' || this.mode === 'profile', close: this.close,
      body: () => { this.content(); }, footer: () => { this.primaryFooter(); } })
  }
}
