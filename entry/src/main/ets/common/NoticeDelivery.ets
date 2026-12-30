import { common, wantAgent } from '@kit.AbilityKit';
import { notificationManager } from '@kit.NotificationKit';
import { AppConfig } from './AppConfig';
import { Prefs } from './Prefs';
import { AppState } from '../state/AppState';
import { NoticeItem } from '../model/Models';
import { redactLog } from '../model/Redaction';

export class NoticeDelivery {
  private static context: common.UIAbilityContext | null = null;
  private static pending: Promise<void> = Promise.resolve();

  static init(context: common.UIAbilityContext): void {
    NoticeDelivery.context = context;
  }

  static account(): string {
    return JSON.stringify([AppConfig.baseUrl, AppState.I.auth.user?.username ?? '']);
  }

  private static queue(work: () => Promise<void>): Promise<void> {
    const next = NoticeDelivery.pending.then(work);
    NoticeDelivery.pending = next.catch(() => {});
    return next;
  }

  static async enabled(): Promise<boolean> {
    return await Prefs.getString('local_notice_enabled') === 'true' &&
      await notificationManager.isNotificationEnabled().catch(() => false);
  }

  static async setEnabled(enabled: boolean): Promise<boolean> {
    if (!AppState.I.auth.loggedIn || !NoticeDelivery.context) return false;
    const revision = AppState.I.sessionRevision;
    if (enabled && !await notificationManager.isNotificationEnabled()) {
      await notificationManager.requestEnableNotification(NoticeDelivery.context);
    }
    if (revision !== AppState.I.sessionRevision) return false;
    const allowed = enabled && await notificationManager.isNotificationEnabled();
    if (revision !== AppState.I.sessionRevision) return false;
    await Prefs.setString('local_notice_enabled', String(allowed));
    if (!allowed) await NoticeDelivery.clear();
    return allowed;
  }

  static sync(items: NoticeItem[]): Promise<void> {
    const revision = AppState.I.sessionRevision;
    return NoticeDelivery.queue(async () => {
      if (revision !== AppState.I.sessionRevision || !AppState.I.auth.loggedIn) return;
      const unread = items.filter(n => !n.read);
      const ids = items.map(n => n.id).filter(id => Number.isSafeInteger(id) && id > 0 && id <= 2147483647);
      const maxId = ids.reduce((max, id) => Math.max(max, id), 0);
      const marker = await Prefs.getString('local_notice_last_id');
      if (revision !== AppState.I.sessionRevision) return;
      const enabled = await NoticeDelivery.enabled();
      if (revision !== AppState.I.sessionRevision) return;
      if (enabled) {
        await notificationManager.setBadgeNumber(unread.length).catch(() => {});
        // 只有真实的新未读通知才发出系统提醒，首次读取仅记住水位。
        if (marker && Number.isSafeInteger(Number(marker))) {
          const newUnread = unread.filter(n => n.id > Number(marker) && n.id <= 2147483647)
            .sort((a, b) => a.id - b.id);
          for (const item of newUnread) {
            if (revision !== AppState.I.sessionRevision) return;
            await NoticeDelivery.publish(item, revision);
            if (revision !== AppState.I.sessionRevision) return;
            await Prefs.setString('local_notice_last_id', String(item.id));
          }
        }
      }
      if (revision === AppState.I.sessionRevision && (!marker || maxId > Number(marker))) {
        await Prefs.setString('local_notice_last_id', String(maxId));
      }
    });
  }

  private static async publish(item: NoticeItem, revision: number): Promise<void> {
    const context = NoticeDelivery.context;
    if (!context || revision !== AppState.I.sessionRevision) return;
    const agent = await wantAgent.getWantAgent({
      wants: [{
        bundleName: context.abilityInfo.bundleName,
        abilityName: context.abilityInfo.name,
        action: 'harvest.notice.history',
        parameters: { 'noticeAccount': NoticeDelivery.account(), 'noticeId': item.id }
      }],
      operationType: wantAgent.OperationType.START_ABILITY,
      requestCode: item.id,
      wantAgentFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
    });
    if (revision !== AppState.I.sessionRevision) return;
    const privacy = AppStorage.get<boolean>('privacyMode') === true;
    await notificationManager.publish({
      id: item.id,
      notificationSlotType: notificationManager.SlotType.SERVICE_INFORMATION,
      content: {
        notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: {
          title: privacy ? 'Harvest 通知' : redactLog(item.title).slice(0, 100) || 'Harvest 通知',
          text: privacy ? '收到一条新通知' : redactLog(item.content).slice(0, 250) || '点击查看详情'
        }
      },
      tapDismissed: true,
      wantAgent: agent
    });
  }

  static cancel(id: number): Promise<void> {
    return NoticeDelivery.queue(async () => {
      if (Number.isSafeInteger(id) && id > 0 && id <= 2147483647) {
        await notificationManager.cancel(id).catch(() => {});
      }
    });
  }

  static clear(): Promise<void> {
    return NoticeDelivery.queue(async () => {
      await notificationManager.cancelAll().catch(() => {});
      await notificationManager.setBadgeNumber(0).catch(() => {});
    });
  }
}
