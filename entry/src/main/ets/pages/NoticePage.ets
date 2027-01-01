import { NoticeDelivery } from '../common/NoticeDelivery';
import { MarkdownText } from '../components/MarkdownText';
import { Clipboard } from '../common/Clipboard';
import { redactLog } from '../model/Redaction';
import { promptAction, router } from '@kit.ArkUI';
import { Http } from '../common/Http';
import { API } from '../common/Api';
import { NoticeItem } from '../model/Models';
import { AppState } from '../state/AppState';
import { AppTheme } from '../common/AppTheme';
import { SafeArea } from '../common/SafeArea';
import { EmptyView, ErrorView, LoadingView } from '../components/Widgets';
import { ActionLink, confirmAction } from '../components/PageControls';
import { ListRefresh, ListSwipeAction, performSwipeAction } from '../components/ListInteractions';

/**
 * 消息通知历史页：通知列表、全部已读、删除全部、单条已读/删除。
 * 对应 modules/notice/notice_history_page.dart。
 */
@Entry
@Component
struct NoticePage {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  private listScroller: ListScroller = new ListScroller();
  @State expanded: number = -1;
  @State notices: NoticeItem[] = [];
  @State unreadCount: number = 0;
  @State loading: boolean = true;
  @State error: string = '';
  @State notificationEnabled: boolean = false;
  @State changingNotification: boolean = false;
  @State filter: number = 0;
  private sessionRevision: number = AppState.I.sessionRevision;

  private async changeNotification(): Promise<void> {
    if (this.changingNotification) return;
    this.changingNotification = true;
    try {
      this.notificationEnabled = await NoticeDelivery.setEnabled(!this.notificationEnabled);
      if (this.notificationEnabled) await NoticeDelivery.sync(this.notices);
      promptAction.showToast({ message: this.notificationEnabled ? '系统提醒已开启' : '系统提醒已关闭或未授权' });
    } catch (error) {
      promptAction.showToast({ message: (error as Error).message || '请在系统设置中检查通知权限' });
    } finally {
      this.changingNotification = false;
    }
  }

  private async copyNotice(item: NoticeItem): Promise<void> {
    try {
      await Clipboard.copy(item.content);
      promptAction.showToast({ message: '通知已复制' });
    } catch {
      promptAction.showToast({ message: '复制失败' });
    }
  }

  aboutToAppear(): void {
    this.load();
    NoticeDelivery.enabled().then(enabled => this.notificationEnabled = enabled).catch(() => {});
  }

  private filteredNotices(): NoticeItem[] {
    if (this.filter === 1) return this.notices.filter(item => !item.read);
    if (this.filter === 2) return this.notices.filter(item => item.read);
    return this.notices;
  }

  private async load(): Promise<void> {
    this.loading = true;
    this.error = '';
    try {
      const raw = await Http.get<Object>(API.NOTICE_HISTORY);
      this.notices = NoticeItem.extract(raw);
      this.syncUnreadCount();
    } catch (e) {
      this.error = '消息加载失败';
    } finally {
      this.loading = false;
    }
  }

  private syncUnreadCount(): void {
    if (this.sessionRevision !== AppState.I.sessionRevision) return;
    this.unreadCount = this.notices.filter(n => !n.read).length;
    AppState.I.unreadNoticeCount = this.unreadCount;
    AppStorage.setOrCreate('noticeUnread', this.unreadCount);
    NoticeDelivery.sync(this.notices).catch(() => {});
  }

  private expandNotice(item: NoticeItem): void {
    this.expanded = this.expanded === item.id ? -1 : item.id;
    if (!item.read) this.markRead(item);
  }

  private async confirmDelete(item: NoticeItem): Promise<void> {
    if (await confirmAction(this.getUIContext(), '删除通知', '确定删除这条通知？', true)) this.deleteOne(item);
  }

  @Builder
  private noticeSwipeStart(item: NoticeItem) {
    ListSwipeAction(this.expanded === item.id ? '收起' : '展开', false, false,
      () => performSwipeAction(this.listScroller, () => this.expandNotice(item)))
  }

  @Builder
  private noticeSwipeEnd(item: NoticeItem) {
    ListSwipeAction('删除', true, item.id <= 0,
      () => performSwipeAction(this.listScroller, () => this.confirmDelete(item)))
  }

  private async markRead(item: NoticeItem): Promise<void> {
    if (item.id <= 0) {
      return;
    }
    try {
      await Http.put<Object>(API.noticeRead(item.id));
      item.read = true;
      NoticeDelivery.cancel(item.id).catch(() => {});
      this.notices = [...this.notices];
      this.syncUnreadCount();
    } catch (e) {
      promptAction.showToast({ message: '标记已读失败' });
    }
  }

  private async deleteOne(item: NoticeItem): Promise<void> {
    if (item.id <= 0) {
      return;
    }
    try {
      await Http.delete<Object>(API.noticeDetail(item.id));
      this.notices = this.notices.filter(n => n.id !== item.id);
      NoticeDelivery.cancel(item.id).catch(() => {});
      this.syncUnreadCount();
      promptAction.showToast({ message: '已删除' });
    } catch (e) {
      promptAction.showToast({ message: '删除失败' });
    }
  }

  private async markAllRead(): Promise<void> {
    promptAction.showDialog({
      title: '全部已读',
      message: '确定要将全部未读通知标记为已读吗？',
      buttons: [
        { text: '取消', color: AppTheme.currentTextMuted },
        { text: '确定', color: AppTheme.currentAccent }
      ]
    }).then(res => {
      if (res.index === 1) {
        this.doMarkAllRead();
      }
    });
  }

  private async doMarkAllRead(): Promise<void> {
    try {
      await Http.post<Object>(API.NOTICE_READ_ALL);
      NoticeDelivery.clear().catch(() => {});
      this.notices = this.notices.map(n => {
        n.read = true;
        return n;
      });
      this.syncUnreadCount();
      promptAction.showToast({ message: '已全部标记为已读' });
    } catch (e) {
      promptAction.showToast({ message: '操作失败' });
    }
  }

  private async deleteAll(): Promise<void> {
    promptAction.showDialog({
      title: '删除全部',
      message: '确定要删除全部通知历史吗？此操作不可撤销。',
      buttons: [
        { text: '取消', color: AppTheme.currentTextMuted },
        { text: '删除全部', color: AppTheme.danger }
      ]
    }).then(res => {
      if (res.index === 1) {
        this.doDeleteAll();
      }
    });
  }

  private async doDeleteAll(): Promise<void> {
    try {
      await Http.delete<Object>(API.NOTICE_HISTORY);
      NoticeDelivery.clear().catch(() => {});
      this.notices = [];
      this.syncUnreadCount();
      promptAction.showToast({ message: '通知历史已删除' });
    } catch (e) {
      promptAction.showToast({ message: '删除失败' });
    }
  }

  build() {
    Column({ space: 10 }) {
      Row({ space: 10 }) {
        Button('‹')
          .fontSize(24)
          .width(40)
          .height(40)
          .responseRegion(AppTheme.touchRegion(40))
          .fontColor(AppTheme.currentTextSecondary)
          .backgroundColor(AppTheme.currentSurface)
          .accessibilityText('返回')
          .onClick(() => router.back())
          .type(ButtonType.Normal)
          .borderRadius(AppTheme.radiusButton)
          Column({ space: 2 }) {
          Text('通知历史')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(AppTheme.currentTextPrimary)
          Text(this.unreadCount > 0 ? `${this.unreadCount} 条未读` : '所有通知已读')
            .fontSize(11)
            .fontColor(AppTheme.currentTextMuted)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        if (this.notices.length > 0) {
          Button('清空')
            .fontSize(12)
            .height(36)
            .responseRegion(AppTheme.touchRegion(36))
            .width('auto')
            .fontColor(AppTheme.danger)
            .backgroundColor(AppTheme.dangerLight)
            .onClick(() => this.deleteAll())
            .type(ButtonType.Normal)
            .borderRadius(AppTheme.radiusButton)
        }
        if (this.unreadCount > 0) {
          Button('全部已读')
            .fontSize(12)
            .height(36)
            .responseRegion(AppTheme.touchRegion(36))
            .width('auto')
            .fontColor(AppTheme.currentAccent)
            .backgroundColor(AppTheme.accentLight)
            .onClick(() => this.markAllRead())
            .type(ButtonType.Normal)
            .borderRadius(AppTheme.radiusButton)
        }
      }
      .width('100%')
      .constraintSize({ minHeight: 52 + SafeArea.topPadding })
      .padding({ left: 12, right: 12, top: SafeArea.topPadding, bottom: 6 })

      Row({ space: 8 }) {
        Text(`${this.filteredNotices().length}/${this.notices.length} 条通知`)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(AppTheme.currentTextPrimary)
        Blank()
        ActionLink({ label: '刷新', inline: true, action: () => this.load() })
      }
      .width('100%')
      .padding({ left: 16, right: 16 })

      Row({ space: 8 }) {
        ForEach(['全部', '未读', '已读'], (label: string, index: number) => {
          Button(label)
            .fontSize(12)
            .height(32)
            .responseRegion(AppTheme.touchRegion(32))
            .layoutWeight(1)
            .fontColor(this.filter === index ? AppTheme.currentAccent : AppTheme.currentTextSecondary)
            .backgroundColor(this.filter === index ? AppTheme.accentLight : AppTheme.currentCardBackground)
            .border({ width: 0.5, color: this.filter === index ? AppTheme.tint(AppTheme.currentAccent, '40') : AppTheme.currentBorder })
            .onClick(() => this.filter = index)
            .type(ButtonType.Normal)
            .borderRadius(AppTheme.radiusButton)
        }, (label: string) => label)
      }
      .width('92%')

      Row({ space: 10 }) {
        Column({ space: 2 }) {
          Text('系统提醒').fontSize(13).fontWeight(FontWeight.Medium).fontColor(AppTheme.currentTextPrimary)
          Text(this.notificationEnabled ? '已开启' : '未开启').fontSize(11).fontColor(AppTheme.currentTextMuted)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Button(this.notificationEnabled ? '关闭' : '开启')
          .fontSize(12)
          .height(34)
          .responseRegion(AppTheme.touchRegion(34))
          .width('auto')
          .fontColor(AppTheme.currentAccent)
          .backgroundColor(AppTheme.accentLight)
          .enabled(!this.changingNotification)
          .onClick(() => this.changeNotification())
          .type(ButtonType.Normal)
          .borderRadius(AppTheme.radiusButton)
      }
      .width('92%')
      .padding({ left: 12, right: 8, top: 8, bottom: 8 })
      .borderRadius(12)
      .backgroundColor(AppTheme.currentCardBackground)
      .border({ width: 0.5, color: AppTheme.currentBorder })

      if (this.loading) {
        LoadingView()
      } else if (this.error.length > 0) {
        Column({ space: 12 }) {
          ErrorView(this.error)
          ActionLink({ label: '重试', action: () => this.load() })
        }.padding({ left: 32, right: 32 })
      } else if (!this.filteredNotices().length) {
        ListRefresh({ refresh: () => this.load() }) {
          EmptyView(this.notices.length ? '没有符合筛选的通知' : '暂无通知')
        }
        Text(this.notices.length ? '切换筛选条件查看其他通知' : '新的通知会显示在这里')
          .fontSize(13).fontColor(AppTheme.currentTextMuted)
      } else {
        ListRefresh({ refresh: () => this.load() }) {
        List({ space: 10, scroller: this.listScroller }) {
          ForEach(this.filteredNotices(), (item: NoticeItem, index: number) => {
            ListItem() {
              Column({ space: 10 }) {
                Row({ space: 8 }) {
                  Circle({ width: 8, height: 8 })
                    .fill(item.read ? AppTheme.currentBorder : AppTheme.danger)
                  Text(item.read ? '已读' : '未读')
                    .fontSize(11)
                    .fontColor(item.read ? AppTheme.currentTextMuted : AppTheme.danger)
                    .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                    .borderRadius(6)
                    .backgroundColor(item.read ? AppTheme.currentBackground : AppTheme.dangerLight)
                  Blank()
                  Text(item.createdAt.replace('T', ' ').slice(0, 16))
                    .fontSize(11)
                    .fontColor(AppTheme.currentTextMuted)
                    .maxLines(1)
                }
                .width('100%')

                Text(item.title || '通知')
                  .fontSize(15)
                  .fontWeight(item.read ? FontWeight.Medium : FontWeight.Bold)
                  .fontColor(item.read ? AppTheme.currentTextSecondary : AppTheme.currentTextPrimary)
                  .width('100%')
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .onClick(() => {
                    this.expanded = this.expanded === item.id ? -1 : item.id;
                    if (!item.read) this.markRead(item);
                  })

                if (this.expanded === item.id) {
                  MarkdownText({ content: redactLog(item.content), link: url => this.openUrl(url), textSize: 13 })
                } else {
                  Text(redactLog(item.content))
                    .fontSize(13)
                    .lineHeight(19)
                    .fontColor(AppTheme.currentTextSecondary)
                    .maxLines(3)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .width('100%')
                }

                Divider().color(AppTheme.currentBorder)

                Row({ space: 6 }) {
                  Button(this.expanded === item.id ? '收起' : '展开')
                    .fontSize(12)
                    .height(34)
                    .responseRegion(AppTheme.touchRegion(34))
                    .width('auto')
                    .fontColor(AppTheme.currentAccent)
                    .backgroundColor(AppTheme.accentLight)
                    .onClick(() => {
                      this.expanded = this.expanded === item.id ? -1 : item.id;
                      if (!item.read) this.markRead(item);
                    })
                    .type(ButtonType.Normal)
                    .borderRadius(AppTheme.radiusButton)
                    if (this.expanded === item.id) {
                    Button('复制')
                      .fontSize(12)
                      .height(34)
                      .width('auto')
                      .fontColor(AppTheme.currentAccent)
                      .backgroundColor(AppTheme.accentLight)
                      .onClick(() => this.copyNotice(item))
                      .type(ButtonType.Normal)
                      .borderRadius(AppTheme.radiusButton)
                  }
                  if (!item.read) {
                    Button('标为已读')
                      .fontSize(12)
                      .height(34)
                      .width('auto')
                      .fontColor(AppTheme.currentAccent)
                      .backgroundColor(AppTheme.currentBackground)
                      .border({ width: 0.5, color: AppTheme.currentBorder })
                      .onClick(() => this.markRead(item))
                      .type(ButtonType.Normal)
                      .borderRadius(AppTheme.radiusButton)
                  }
                  if (item.url.length > 0) {
                    Button('查看链接')
                      .fontSize(12)
                      .height(34)
                      .width('auto')
                      .fontColor(AppTheme.currentAccent)
                      .backgroundColor(AppTheme.accentLight)
                      .onClick(() => this.openUrl(item.url))
                      .type(ButtonType.Normal)
                      .borderRadius(AppTheme.radiusButton)
                  }
                  Blank()
                  Button('删除')
                    .fontSize(12)
                    .height(34)
                    .responseRegion(AppTheme.touchRegion(34))
                    .width('auto')
                    .fontColor(AppTheme.danger)
                    .backgroundColor(AppTheme.dangerLight)
                    .onClick(() => this.deleteOne(item))
                    .type(ButtonType.Normal)
                    .borderRadius(AppTheme.radiusButton)
                }
                .width('100%')
              }
              .padding(14)
              .borderRadius(AppTheme.radiusCard)
              .backgroundColor(AppTheme.currentCardBackground)
              .border({ width: item.read ? 0.5 : 1, color: item.read ? AppTheme.currentBorder : AppTheme.tint(AppTheme.currentAccent, '40') })
              .shadow({ radius: 6, color: AppTheme.currentShadow, offsetY: 2 })
              .width('100%')
            }.swipeAction({ start: this.noticeSwipeStart(item), end: this.noticeSwipeEnd(item), edgeEffect: SwipeEdgeEffect.Spring })
          }, (item: NoticeItem, index: number) => `${item.id}-${item.read}-${item.createdAt}-${index}`)
        }
        .listDirection(Axis.Vertical)
        .scrollBar(BarState.Auto)
        .padding({ left: 16, right: 16, bottom: SafeArea.bottomPadding + 12 })
        .layoutWeight(1)
        .width('100%')
        }
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(AppTheme.currentBackground)
  }

  private openUrl(url: string): void {
    if (/^https?:\/\//i.test(url)) {
      router.pushUrl({ url: 'pages/SiteBrowserPage', params: { url: url, name: '通知详情' } });
    } else {
      promptAction.showToast({ message: '仅支持 HTTP 或 HTTPS 链接' });
    }
  }
}