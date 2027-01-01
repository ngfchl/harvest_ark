import { AppTheme } from '../common/AppTheme';
import { Http, HttpError } from '../common/Http';
import { API } from '../common/Api';
import { ActionLink, confirmAction } from './PageControls';

type JsonMap = Record<string, Object>;

@Component
export struct DashboardTools {
  close: () => void = () => {};
  changed: () => void = () => {};
  @State busy: boolean = false;
  @State message: string = '';
  @State taskId: string = '';
  @State failed: boolean = false;
  private disposed: boolean = false;

  aboutToDisappear(): void { this.disposed = true; }

  private async run(path: string, title: string): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    try {
      if (!await confirmAction(this.getUIContext(), title, '将对所有符合条件的站点提交后台任务，确定继续？') || this.disposed) return;
      this.message = '';
      this.taskId = '';
      this.failed = false;
      const result = await Http.get<JsonMap>(path);
      if (this.disposed) return;
      this.taskId = String(result?.['task_id'] ?? '');
      this.message = result?.['already_running'] ? '任务已在队列或运行中' : '任务已提交，请稍后查看执行记录';
    } catch (e) {
      if (this.disposed) return;
      this.failed = true;
      this.message = e instanceof HttpError ? e.detail : '请求失败，请先核对执行记录';
    } finally {
      if (!this.disposed) this.busy = false;
    }
  }

  build() {
    Column({ space: 8 }) {
      ActionLink({ label: '抓取站点信息', selected: true, disabled: this.busy,
        action: () => this.run(API.MYSITE_INFO_ALL, '批量抓取站点信息') })
      ActionLink({ label: '批量签到', disabled: this.busy,
        action: () => this.run(API.MYSITE_SIGN_ALL, '批量签到') })
      if (this.busy) {
        LoadingProgress().height(28).width(28)
      } else if (this.message) {
        Text(this.message).fontSize(13).fontColor(this.failed ? AppTheme.danger : AppTheme.currentTextPrimary)
      }
      if (this.taskId) {
        ActionLink({ label: '查看执行记录', action: () => {
          this.close();
          AppStorage.setOrCreate('openTaskResult', this.taskId);
          AppStorage.setOrCreate('shellTab', 4);
        } })
      }
    }.width(280).constraintSize({ maxWidth: '92%' }).padding(12)
    .backgroundColor(AppTheme.currentCardBackground).borderRadius(AppTheme.radiusCard)
    .border({ width: 0.5, color: AppTheme.currentBorder })
  }
}
