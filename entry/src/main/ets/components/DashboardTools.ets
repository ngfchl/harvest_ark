import { AppTheme } from '../common/AppTheme';
import { Http, HttpError } from '../common/Http';
import { API } from '../common/Api';
import { SafeArea } from '../common/SafeArea';
import { ActionLink, confirmAction } from './PageControls';
import { FormHeader, FormSelect } from './FormControls';

const CACHE_KEYS: Record<string, string> = {
  '首页数据': 'dashboard_data_*', '站点配置': 'website_list', '我的站点': 'my_site_list',
  '豆瓣': '*douban*', 'TMDB': '*tmdb_*', '影视令牌': 'tmdb_api_auth', 'RSS 数据': 'rss_data_list',
  '站点删种记录': 'repeat_404_cache:*-*', '辅种错误记录': 'repeat_error_cache:*-*',
  '辅种成功记录': 'repeat_success_cache:*-*', '辅种数据': 'repeat_info_hash_cache',
  '单下载器缓存': 'repeat_info_hash_cache:*-*'
};

type JsonMap = Record<string, Object>;

@Component
export struct DashboardTools {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  close: () => void = () => {};
  changed: () => void = () => {};
  @State busy: boolean = false;
  @State target: number = 0;
  @State message: string = '';
  @State taskId: string = '';
  @State failed: boolean = false;
  private disposed: boolean = false;

  aboutToDisappear(): void {
    this.disposed = true;
  }

  private async run(path: string, title: string): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    const cache = path === API.CLEAR_CACHE;
    const key = Object.keys(CACHE_KEYS)[this.target];
    try {
      if (!await confirmAction(this.getUIContext(), title, cache ?
        `将清理服务器上的「${key}」缓存，所有用户共享的缓存都可能受影响。` :
        '将对所有符合条件的站点提交后台任务，确定继续？', cache) || this.disposed) return;
      this.message = '';
      this.taskId = '';
      this.failed = false;
      const result = await Http.get<JsonMap>(path, cache ? { 'key': CACHE_KEYS[key] } : undefined);
      if (this.disposed) return;
      if (cache) {
        this.message = key + '缓存已清理' + (result?.['deleted'] !== undefined ? `，删除 ${result['deleted']} 项` : '');
        this.changed();
      } else {
        this.taskId = String(result?.['task_id'] ?? '');
        this.message = result?.['already_running'] ? '任务已在队列或运行中' : '任务已提交，请稍后查看执行记录';
      }
    } catch (e) {
      if (this.disposed) return;
      this.failed = true;
      this.message = e instanceof HttpError ? e.detail : '请求失败，请先核对执行记录';
    } finally {
      if (!this.disposed) this.busy = false;
    }
  }

  build() {
    Column({ space: 14 }) {
      FormHeader({ title: '仪表盘工具', actionLabel: '完成', close: this.close })
      Scroll() {
        Column({ space: 14 }) {
          Text('站点任务').fontSize(16).fontWeight(FontWeight.Medium).fontColor(AppTheme.currentTextPrimary)
          Text('向服务器提交任务。查看最新统计请使用仪表盘的刷新按钮。')
            .fontSize(13).fontColor(AppTheme.currentTextSecondary)
          Row({ space: 8 }) {
            ActionLink({ label: '抓取站点信息', grow: true, action: () => this.run(API.MYSITE_INFO_ALL, '批量抓取站点信息') }).layoutWeight(1).width('100%')
            ActionLink({ label: '批量签到', grow: true, action: () => this.run(API.MYSITE_SIGN_ALL, '批量签到') }).layoutWeight(1).width('100%')
          }
          Divider().color(AppTheme.currentBorder)
          FormSelect({ label: '服务器缓存', values: Object.keys(CACHE_KEYS), selectedIndex: this.target, change: i => this.target = i })
          ActionLink({ label: '清理所选缓存', danger: true, action: () => this.run(API.CLEAR_CACHE, '清理所选缓存') })
          if (this.busy) {
            LoadingProgress().height(32).width(32)
          } else if (this.message) {
            Text(this.message).fontSize(14).fontColor(this.failed ? AppTheme.danger : AppTheme.currentTextPrimary)
          }
          if (this.taskId) {
            Text(this.taskId).fontSize(13).fontColor(AppTheme.currentTextMuted).copyOption(CopyOptions.LocalDevice)
            ActionLink({ label: '查看执行记录', action: () => {
              this.close();
              AppStorage.setOrCreate('openTaskResult', this.taskId);
              AppStorage.setOrCreate('shellTab', 4);
            } })
          }
        }.width('100%').alignItems(HorizontalAlign.Start).padding({ bottom: 16 })
      }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(100) }).align(Alignment.Top)
    }.width('100%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).padding({ left: 20, right: 20, top: 8, bottom: SafeArea.bottomPadding + 8 })
    .enabled(!this.busy).backgroundColor(AppTheme.currentCardBackground)
  }
}
