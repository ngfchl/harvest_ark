import { AccessControl } from '../common/AccessControl';
import { AppTheme } from '../common/AppTheme';
import { SafeArea } from '../common/SafeArea';
import { Http } from '../common/Http';
import { API } from '../common/Api';
import { PageBar, TabStrip, confirmAction } from '../components/PageControls';
import { UpdateLog, UpdateCommit, commandMessage } from '../model/UpdateLog';
import { AppState } from '../state/AppState';
import { MarkdownText } from '../components/MarkdownText';
import { browserOrigin } from '../model/SiteConfig';

const TAGS: string[] = ['upgrade_django', 'upgrade_sites'];
const PAGE_SIZE: number = 5;
const LABELS: string[] = ['更新后端代码', '更新站点配置'];

@Entry
@Component
struct UpdatePage {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  @State backend: UpdateLog = new UpdateLog();
  @State sites: UpdateLog = new UpdateLog();
  @State loading: boolean = false;
  @State busy: boolean = false;
  @State result: string = '';
  @State failed: boolean = false;
  @State revision: number = 0;
  @State expanded: string[] = ['0-0', '1-0'];
  @State tab: number = 0;
  @State visibleCounts: number[] = [PAGE_SIZE, PAGE_SIZE];
  private scroller: Scroller = new Scroller();
  private active: boolean = false;

  aboutToAppear(): void {
    if (!AccessControl.enterPage(this.getUIContext())) return;
    this.active = true;
    this.check();
  }

  aboutToDisappear(): void {
    this.active = false;
  }

  private async load(path: string): Promise<UpdateLog> {
    try {
      return UpdateLog.parse(await Http.get<Object>(path));
    } catch (e) {
      const log = new UpdateLog();
      log.error = e instanceof Error ? e.message : '无法获取更新日志';
      return log;
    }
  }

  private async check(): Promise<void> {
    if (this.loading || this.busy || !this.active) return;
    this.loading = true;
    const logs = await Promise.all([this.load(API.UPDATE_LOG), this.load(API.UPDATE_SITES)]);
    if (!this.active) return;
    this.backend = logs[0];
    this.sites = logs[1];
    this.revision++;
    this.expanded = ['0-0', '1-0'];
    this.visibleCounts = [PAGE_SIZE, PAGE_SIZE];
    this.loading = false;
  }

  private async run(action: number): Promise<void> {
    if (this.busy || this.loading || !AppState.I.auth.user?.isSuperuser) return;
    this.busy = true;
    try {
      if (!await confirmAction(this.getUIContext(), LABELS[action],
        '将更新当前服务器上的程序或配置，期间可能中断服务。确认执行？', true) || !this.active) return;
      this.failed = false;
      this.result = '正在提交更新命令…';
      const data = await Http.get<Object>(API.DOCKER_UPDATE, { 'upgrade_tag': TAGS[action] });
      if (this.active) this.result = commandMessage(data);
    } catch (e) {
      if (!this.active) return;
      this.failed = true;
      this.result = (e instanceof Error ? e.message : '请求中断') + '。请先检查最新状态再决定是否重试。';
    } finally {
      if (this.active) this.busy = false;
    }
  }

  private showMore(index: number): void {
    this.visibleCounts = this.visibleCounts.map((count, position) =>
      position === index ? count + PAGE_SIZE : count);
  }

  private entryKey(section: number, index: number): string {
    return section + '-' + index;
  }

  private isExpanded(section: number, index: number): boolean {
    return this.expanded.includes(this.entryKey(section, index));
  }

  private toggleEntry(section: number, index: number): void {
    const key = this.entryKey(section, index);
    this.expanded = this.expanded.includes(key) ? this.expanded.filter(value => value !== key) : this.expanded.concat([key]);
  }

  private openLink(address: string): void {
    if (browserOrigin(address)) {
      this.getUIContext().getRouter().pushUrl({ url: 'pages/SiteBrowserPage',
        params: { url: address, name: '更新日志' } });
    }
  }

  private entryStatus(log: UpdateLog, position: number): string {
    if (position === log.current) return '当前版本';
    if (position === 0) return position < log.pending ? '最新 · 待更新' : '最新';
    return position < log.pending ? '待更新' : '历史';
  }

  @Builder
  private updateEntry(log: UpdateLog, entry: UpdateCommit, section: number, position: number) {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Column({ space: 4 }) {
          Row({ space: 6 }) {
            Text(entry.hash || '更新记录')
              .fontSize(14).fontWeight(FontWeight.Medium).layoutWeight(1)
              .fontColor(position === log.current ? AppTheme.currentAccent : AppTheme.currentTextPrimary)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.entryStatus(log, position)).fontSize(11).fontWeight(FontWeight.Medium)
              .fontColor(position === log.current ? AppTheme.onAccent :
                position < log.pending ? AppTheme.currentAccent : AppTheme.currentTextMuted)
              .padding({ left: 6, right: 6, top: 3, bottom: 3 }).borderRadius(5)
              .backgroundColor(position === log.current ? AppTheme.currentAccent : AppTheme.currentSurface)
          }.width('100%')
          if ((entry.date && entry.date !== 'unknown') || entry.author) {
            Text([entry.date === 'unknown' ? '' : entry.date, entry.author].filter(s => !!s).join(' · '))
              .fontSize(12).fontColor(AppTheme.currentTextMuted).maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
          }
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        Button(this.isExpanded(section, position) ? '收起' : '展开', { type: ButtonType.Normal })
          .height(30).fontSize(12).padding({ left: 8, right: 8 })
          .fontColor(AppTheme.currentAccent).backgroundColor(AppTheme.accentLight)
          .responseRegion(AppTheme.touchRegion(30))
          .onClick(() => this.toggleEntry(section, position))
          .borderRadius(AppTheme.radiusButton)
      }.width('100%')
      if (this.isExpanded(section, position)) {
        Divider().color(position === log.current ? AppTheme.tint(AppTheme.currentAccent, '55') : AppTheme.currentBorder)
        if (entry.message && entry.message !== entry.hash) {
          MarkdownText({ content: entry.message, textSize: 14, link: address => this.openLink(address) })
        } else {
          Text('暂无更新说明').fontSize(13).fontColor(AppTheme.currentTextMuted).width('100%')
        }
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding(10).borderRadius(9)
      .backgroundColor(position === log.current ? AppTheme.accentLight : AppTheme.currentCardBackground)
      .border({ width: 1, color: position === log.current ? AppTheme.currentAccent : AppTheme.currentBorder })
  }

  @Builder
  private section(log: UpdateLog, index: number) {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Text('更新状态').fontColor(AppTheme.currentTextPrimary).fontSize(15).fontWeight(FontWeight.Medium).layoutWeight(1)
        Text(log.status()).fontSize(13).fontColor(log.error ? AppTheme.danger :
          log.needsUpdate ? AppTheme.currentAccent : AppTheme.currentTextSecondary)
      }.width('100%')
      if (log.error) {
        Text(log.error).fontSize(14).fontColor(AppTheme.danger)
      } else {
        if (log.local) {
          Row({ space: 8 }) {
            Text('当前版本').fontSize(13).fontColor(AppTheme.currentAccent)
            Text(log.local).fontSize(14).fontWeight(FontWeight.Bold).fontColor(AppTheme.currentAccent)
              .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }.width('100%').padding(10).borderRadius(8).backgroundColor(AppTheme.accentLight)
        }
        if (log.branch || log.remote) {
          Text([log.branch ? '分支 ' + log.branch : '', log.remote ? '远端 ' + log.remote : ''].filter(s => !!s).join(' · '))
            .fontSize(13).fontColor(AppTheme.currentTextSecondary)
        }
        if (log.message) {
          MarkdownText({ content: log.message, textSize: 13, link: address => this.openLink(address) })
        }
        ForEach(log.entries.slice(0, this.visibleCounts[index]), (entry: UpdateCommit, i: number) => {
          this.updateEntry(log, entry, index, i)
        }, (entry: UpdateCommit, i: number) => this.revision + '-' + index + '-' + i)
        if (log.entries.length > this.visibleCounts[index]) {
          Button('加载更多', { type: ButtonType.Normal })
            .height(36).width('100%').fontSize(13)
            .backgroundColor(AppTheme.currentSurface).fontColor(AppTheme.currentAccent)
            .onClick(() => this.showMore(index))
            .borderRadius(AppTheme.radiusButton)
        }
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding(16)
    .backgroundColor(AppTheme.currentCardBackground).borderRadius(AppTheme.radiusCard)
  }

  build() {
    Column() {
      PageBar({ title: '程序更新', actionLabel: '检查更新', busy: this.loading || this.busy, action: () => this.check() })
      TabStrip({ labels: ['后端代码', '站点配置'], active: this.tab, select: index => {
        if (this.tab !== index) {
          this.scroller.scrollTo({ xOffset: 0, yOffset: 0, animation: false });
          this.tab = index;
        }
      } })
      Scroll(this.scroller) {
        Column({ space: 14 }) {
          if (this.result) {
            Text(this.result).fontSize(14).width('100%').fontColor(this.failed ? AppTheme.danger : AppTheme.currentTextPrimary)
              .padding(14).backgroundColor(AppTheme.currentCardBackground).borderRadius(AppTheme.radiusCard)
          }
          if (this.revision > 0) {
            if (this.tab === 0) {
              this.section(this.backend, 0)
            } else {
              this.section(this.sites, 1)
            }
          }
        }.width('100%').padding({ left: 16, right: 16, bottom: 16 })
      }.width('100%').layoutWeight(1).align(Alignment.Top)
      Column() {
        Divider().color(AppTheme.currentBorder)
        Button(LABELS[this.tab]).height(44).width('100%').backgroundColor(AppTheme.currentAccent)
          .enabled(this.revision > 0 && !this.busy && !this.loading &&
            !(this.tab === 0 ? this.backend.error : this.sites.error))
          .onClick(() => this.run(this.tab))
          .margin({ top: 12 })
          .type(ButtonType.Normal)
          .borderRadius(AppTheme.radiusButton)
      }.width('100%').padding({ left: 16, right: 16, bottom: SafeArea.bottomPadding + 12 })
        .backgroundColor(AppTheme.currentBackground)
    }.width('100%').height('100%').backgroundColor(AppTheme.currentBackground)
  }
}
