import { API } from '../common/Api';
import { AppTheme } from '../common/AppTheme';
import { Http, HttpError } from '../common/Http';
import { Prefs } from '../common/Prefs';
import { SafeArea } from '../common/SafeArea';
import { Downloader } from '../model/Models';
import { trackerDomainRequest, trackerNotice, trackerSummary } from '../model/TrackerDomain';
import { ActionLink, confirmAction } from './PageControls';
import { FormField, FormHeader, FormSwitch } from './FormControls';

@Component
export struct TrackerDomainSheet {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  downloaders: Downloader[] = [];
  initialId: string = '';
  close: () => void = () => {};
  @State selected: string[] = [];
  @State before: string = '';
  @State after: string = '';
  @State busy: boolean = false;
  @State submitted: boolean = false;
  @State taskId: string = '';
  @State error: string = '';
  @State result: string = '';
  private alive: boolean = true;
  private readonly storageKey: string = 'last_tracker_domain_task';

  aboutToAppear(): void {
    this.selected = [this.initialId];
    Prefs.getString(this.storageKey).then(value => {
      if (this.alive && !this.submitted && !this.busy) this.taskId = value;
    }).catch(() => {});
  }

  aboutToDisappear(): void { this.alive = false; }

  private async check(): Promise<void> {
    if (!this.taskId || this.busy) return;
    this.busy = true;
    this.error = '';
    try {
      const raw = await Http.get<Object>(API.NOTICE_HISTORY);
      if (this.alive) this.result = trackerNotice(raw, this.taskId) || '尚未收到结果，请稍后刷新或查看服务端通知。';
    } catch {
      if (this.alive) this.error = '读取通知失败，请稍后重试';
    } finally {
      if (this.alive) this.busy = false;
    }
  }

  private async replace(): Promise<void> {
    if (this.busy || this.submitted) return;
    this.busy = true;
    this.error = '';
    try {
      const chosen = this.downloaders.filter(d => this.selected.includes(d.id));
      const body = trackerDomainRequest(this.before, this.after, chosen.map(d => d.id));
      const names = chosen.map(d => d.name + ' (#' + d.id + ')').join('、');
      if (!await confirmAction(this.getUIContext(), '确认批量替换',
        names + '\n' + this.before.trim() + ' → ' + this.after.trim() +
        '\n将扫描以上 ' + chosen.length + ' 台下载器的全部种子，替换 Tracker 地址中的所有匹配文本。操作不可撤销，完成后由服务端发送通知。', true)) return;
      if (!this.alive) return;
      const response = await Http.put<Record<string, Object>>(API.DOWNLOADER_REPLACE_DOMAIN, body);
      if (!this.alive) return;
      this.submitted = true;
      this.taskId = String(response?.['task_id'] ?? '');
      this.result = '';
      if (this.taskId) {
        await Prefs.setString(this.storageKey, this.taskId).catch(() => {});
      } else {
        this.result = trackerSummary(response);
      }
    } catch (e) {
      if (!this.alive) return;
      if (e instanceof HttpError) {
        this.error = '未确认提交结果，重试前请先核对服务端通知。';
        if (e.statusCode === -1) this.submitted = true;
      } else {
        this.error = e instanceof Error ? e.message : '请检查替换参数';
      }
    } finally {
      if (this.alive) this.busy = false;
    }
  }

  build() {
    Column({ space: 12 }) {
      FormHeader({ title: '替换 Tracker 域名', actionLabel: this.submitted ? '完成' : '取消', close: this.close })
      Scroll() {
        Column({ space: 14 }) {
          if (this.taskId) {
            Text((this.submitted ? '后台任务已提交' : '最近一次任务') + '\n' + this.taskId)
              .fontSize(14).fontColor(AppTheme.currentTextPrimary).copyOption(CopyOptions.LocalDevice)
            ActionLink({ label: '查询任务结果', action: () => this.check() })
          }
          if (this.result) {
            Text(this.result).fontSize(14).fontColor(AppTheme.currentTextPrimary).copyOption(CopyOptions.LocalDevice)
          }
          if (!this.submitted) {
            FormField({ label: '旧 Tracker 域名', hint: 'old.example.org', value: this.before, change: v => this.before = v })
            FormField({ label: '新 Tracker 域名', hint: 'new.example.org', value: this.after, change: v => this.after = v })
            Text('服务端按文本替换整个 Tracker 地址中的匹配项，子域名、路径和查询参数也可能受到影响。')
              .fontSize(13).fontColor(AppTheme.warning)
            Row({ space: 12 }) {
              Text('下载器 · 已选 ' + this.selected.length + ' / ' + this.downloaders.length)
                .fontSize(14).fontColor(AppTheme.currentTextPrimary).layoutWeight(1)
              ActionLink({ label: this.selected.length === this.downloaders.length ? '清空' : '全选',
                inline: true, action: () => {
                  this.selected = this.selected.length === this.downloaders.length ? [] : this.downloaders.map(d => d.id);
                } })
            }.width('100%')
            ForEach(this.downloaders, (item: Downloader) => {
              FormSwitch({ label: item.name + ' (#' + item.id + ')', checked: this.selected.includes(item.id),
                change: checked => {
                  const rest = this.selected.filter(id => id !== item.id);
                  this.selected = checked ? rest.concat(item.id) : rest;
                } })
            }, (item: Downloader) => item.id)
          }
        }.width('100%').alignItems(HorizontalAlign.Start).padding({ bottom: 12 })
      }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(230) }).align(Alignment.Top).width('100%')
      if (this.error) {
        Text(this.error).fontSize(13).fontColor(AppTheme.danger)
      }
      if (!this.submitted) {
        ActionLink({ label: '检查替换范围', selected: true, disabled: !this.selected.length || !this.before.trim() ||
          !this.after.trim() || this.busy, action: () => this.replace() })
      }
    }.width('100%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).backgroundColor(AppTheme.currentCardBackground)
      .padding({ left: 18, right: 18, top: 8, bottom: SafeArea.bottomPadding + 12 }).enabled(!this.busy)
  }
}
