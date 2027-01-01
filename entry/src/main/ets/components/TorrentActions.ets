import { LengthMetrics } from '@kit.ArkUI';
import { Http, HttpError } from '../common/Http';
import { API } from '../common/Api';
import { SafeArea } from '../common/SafeArea';
import { AppTheme } from '../common/AppTheme';
import { Torrent } from '../model/Models';
import { TORRENT_ACTIONS, TorrentEdit, torrentActions, targetIds, checkTorrentResult } from '../model/TorrentControl';
import { FormField, FormHeader, FormSwitch } from './FormControls';
import { ActionLink, confirmAction } from './PageControls';

type JsonMap = Record<string, Object>;

@Component
export struct TorrentActions {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  targets: Torrent[] = [];
  deviceId: number = 0;
  deviceName: string = '';
  tr: boolean = false;
  close: () => void = () => {};
  valid: () => boolean = () => false;
  saved: (message: string) => void = () => {};
  @State draft: TorrentEdit = new TorrentEdit();
  @State busy: boolean = false;
  @State error: string = '';
  @State preview: boolean = false;
  private alive: boolean = true;

  aboutToDisappear(): void { this.alive = false; }

  private choose(action: string): void {
    const draft = new TorrentEdit();
    draft.action = action;
    this.error = '';
    this.preview = false;
    if (this.targets.length === 1) {
      if (action === 'location') draft.value = this.targets[0].downloadDir;
      if (action === 'category') draft.value = this.targets[0].category;
      if (action === 'auto') draft.enabled = !this.targets[0].autoManagement;
      if (action === 'force') draft.enabled = !this.targets[0].forceStart;
      if (action === 'tracker') draft.oldTracker = this.targets[0].tracker;
    }
    this.draft = draft;
  }

  private scope(): string {
    const names = this.targets.slice(0, 3).map(item => item.name || item.identity).join('、');
    return this.deviceName + ' (#' + this.deviceId + ') · ' + this.targets.length + ' 个种子\n' +
      names.slice(0, 120) + (this.targets.length > 3 || names.length > 120 ? '…' : '');
  }

  private async submit(): Promise<void> {
    if (this.busy || !this.alive) return;
    this.busy = true;
    this.error = '';
    const action = this.draft.action;
    try {
      const ids = targetIds(this.targets, this.tr);
      const body = this.draft.payload(ids, this.tr);
      if (ids.length !== this.targets.length || !this.valid()) throw new Error('目标已变化，请返回列表重新选择');
      const destructive = action === 'delete' || action === 'tracker' || action === 'batch_tracker';
      const title = action === 'delete' && this.draft.enabled ? '删除种子及文件' : TORRENT_ACTIONS[action];
      if (!await confirmAction(this.getUIContext(), '确认' + title,
        this.draft.summary(this.tr) + '\n' + this.scope(), destructive) || !this.alive) return;
      if (!this.valid()) throw new Error('列表已变化，请重新选择');
      const result = ['tracker', 'batch_tracker'].includes(action) ?
        await Http.put<JsonMap>(API.DOWNLOADER_REPLACE_TRACKERS + this.deviceId, body) :
        await Http.post<JsonMap>(API.DOWNLOADER_CONTROL + this.deviceId, body);
      const message = checkTorrentResult(result, action, ids.length);
      if (this.alive) this.saved(message);
    } catch (e) {
      if (this.alive) this.error = e instanceof HttpError ?
        '操作结果未确认，可能已部分执行，请刷新后核对' : (e as Error).message;
    } finally {
      if (this.alive) this.busy = false;
    }
  }

  @Builder
  private fields() {
    if (this.draft.action === 'delete') {
      FormSwitch({ label: '同时删除本地数据文件', checked: this.draft.enabled, change: v => this.draft.enabled = v })
      Text(this.draft.summary(this.tr)).fontSize(13)
        .fontColor(this.draft.enabled ? AppTheme.danger : AppTheme.currentTextSecondary)
    } else if (this.draft.action === 'location') {
      FormField({ label: '下载器上的保存路径', value: this.draft.value, change: v => this.draft.value = v })
      if (this.tr) {
        FormSwitch({ label: '同时移动现有文件', checked: this.draft.enabled, change: v => this.draft.enabled = v })
      }
    } else if (this.draft.action === 'category') {
      FormField({ label: '分类名称（留空清除）', value: this.draft.value, change: v => this.draft.value = v })
    } else if (['add_tags', 'remove_tags'].includes(this.draft.action)) {
      FormField({ label: '标签（多个用逗号分隔）', value: this.draft.value, change: v => this.draft.value = v })
    } else if (['auto', 'force'].includes(this.draft.action)) {
      FormSwitch({ label: TORRENT_ACTIONS[this.draft.action], checked: this.draft.enabled, change: v => this.draft.enabled = v })
    } else if (['upload', 'download'].includes(this.draft.action)) {
      FormField({ label: '每个种子的速率（' + (this.tr ? 'kB/s' : 'KiB/s') + '，0 不限）', value: this.draft.value,
        type: InputType.Number, change: v => this.draft.value = v })
    } else if (this.draft.action === 'share') {
      Text(this.tr ? '当前后端仅支持正数分享率，不支持做种时长及取消分享率限制。' :
        '三项一起更新。-1 表示不限，-2 表示跟随全局设置。').fontSize(13).fontColor(AppTheme.currentTextSecondary)
      FormField({ label: '分享率', value: this.draft.value, change: v => this.draft.value = v })
      if (!this.tr) {
        FormField({ label: '做种时长（分钟）', value: this.draft.minutes, change: v => this.draft.minutes = v })
        FormField({ label: '非活跃做种时长（分钟）', value: this.draft.inactive, change: v => this.draft.inactive = v })
      }
    } else if (this.draft.action === 'tracker' || this.draft.action === 'batch_tracker') {
      Text(this.draft.action === 'tracker' ?
        '仅替换当前种子中与旧地址匹配的 Tracker，其他 Tracker 保持不变。' :
        '将选中种子的全部 Tracker 替换为下方地址，可能移除原有备用地址。')
        .fontSize(13).fontColor(AppTheme.danger)
      if (this.draft.action === 'tracker') {
        FormField({ label: '旧 Tracker 地址', hint: '当前种子的 announce 地址', value: this.draft.oldTracker,
          change: v => this.draft.oldTracker = v })
      }
      FormField({ label: '新 Tracker 地址', hint: 'https://…/announce', value: this.draft.value,
        change: v => this.draft.value = v })
      if (this.draft.action === 'batch_tracker') {
        Text('批量范围为 ' + this.targets.length + ' 个已选种子。').fontSize(12)
          .fontColor(AppTheme.currentTextSecondary)
      }
    }
  }

  build() {
    Column({ space: 12 }) {
      FormHeader({ title: this.draft.action ? TORRENT_ACTIONS[this.draft.action] : '种子操作', close: this.close })
      Text(this.scope()).fontSize(13).fontColor(AppTheme.currentTextSecondary).width('100%').maxLines(3)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Scroll() {
        Column({ space: 12 }) {
          if (!this.draft.action) {
            Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(10) } }) {
              ForEach(torrentActions(this.tr).filter(action => action !== 'batch_tracker'), (action: string) => {
                if (action !== 'tracker' || this.targets.length === 1) {
                  ActionLink({ label: TORRENT_ACTIONS[action], inline: true, danger: action === 'delete',
                    action: () => this.choose(action) })
                }
              }, (action: string) => action)
              if (this.targets.length > 1) {
                ActionLink({ label: TORRENT_ACTIONS['batch_tracker'], inline: true,
                  action: () => this.choose('batch_tracker') })
              }
            }.width('100%')
            Text('当前服务端不支持超级做种与导出种子文件。').fontSize(12).fontColor(AppTheme.currentTextMuted)
          } else {
            this.fields()
            if (this.targets.length > 1 || ['tracker', 'batch_tracker'].includes(this.draft.action)) {
              ActionLink({ label: this.preview ? '收起范围' : '查看选中范围', action: () => this.preview = !this.preview })
              if (this.preview) {
                List({ space: 6 }) {
                  Repeat<Torrent>(this.targets).each((row: RepeatItem<Torrent>) => {
                    ListItem() {
                      Text((row.item.trackerHosts.join('、') || '—') + '  ·  ' + row.item.name)
                        .fontSize(13).fontColor(AppTheme.currentTextPrimary).width('100%')
                    }
                  }).key((item: Torrent) => item.identity).virtualScroll()
                }.constraintSize({ maxHeight: 160 }).width('100%')
              }
            }
          }
        }.width('100%').alignItems(HorizontalAlign.Start)
      }.width('100%').constraintSize({ maxHeight: SafeArea.sheetBodyHeight(254) }).align(Alignment.TopStart)
      if (this.error) {
        Text(this.error).fontSize(13).fontColor(AppTheme.danger).maxLines(3)
      }
      if (this.draft.action) {
        Row({ space: 10 }) {
          ActionLink({ label: '返回操作', inline: true, action: () => this.choose('') })
          Blank()
          ActionLink({ label: this.busy ? '提交中…' : '下一步', inline: true, selected: true,
            danger: this.draft.action === 'delete', action: () => this.submit() })
        }.width('100%')
      }
    }.width('100%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).enabled(!this.busy)
    .padding({ top: 10, left: 16, right: 16, bottom: SafeArea.bottomPadding + 12 })
  }
}
