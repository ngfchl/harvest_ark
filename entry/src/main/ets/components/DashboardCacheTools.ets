import { AppTheme } from '../common/AppTheme';
import { Http, HttpError } from '../common/Http';
import { API } from '../common/Api';
import { ActionLink, confirmAction } from './PageControls';

const CACHE_KEYS: Record<string, string> = {
  '首页数据': 'dashboard_data_*', '站点配置': 'website_list', '我的站点': 'my_site_list',
  '豆瓣': '*douban*', 'TMDB': '*tmdb_*', '影视令牌': 'tmdb_api_auth', 'RSS 数据': 'rss_data_list',
  '站点删种记录': 'repeat_404_cache:*-*', '辅种错误记录': 'repeat_error_cache:*-*',
  '辅种成功记录': 'repeat_success_cache:*-*', '辅种数据': 'repeat_info_hash_cache',
  '单下载器缓存': 'repeat_info_hash_cache:*-*'
};

type JsonMap = Record<string, Object>;

@Component
export struct DashboardCacheTools {
  close: () => void = () => {};
  changed: () => void = () => {};
  @State busy: boolean = false;
  @State target: number = -1;
  @State message: string = '';
  @State failed: boolean = false;
  private disposed: boolean = false;

  aboutToDisappear(): void { this.disposed = true; }

  private async clear(index: number): Promise<void> {
    if (this.busy) return;
    this.busy = true;
    this.target = index;
    const key = Object.keys(CACHE_KEYS)[index];
    try {
      if (!await confirmAction(this.getUIContext(), '清理' + key,
        `将清理服务器上的「${key}」缓存，所有用户共享的缓存都可能受影响。`, true) || this.disposed) return;
      this.message = '';
      this.failed = false;
      const result = await Http.get<JsonMap>(API.CLEAR_CACHE, { 'key': CACHE_KEYS[key] });
      if (this.disposed) return;
      this.message = key + '已清理' + (result?.['deleted'] !== undefined ? `，删除 ${result['deleted']} 项` : '');
      this.changed();
    } catch (e) {
      if (this.disposed) return;
      this.failed = true;
      this.message = e instanceof HttpError ? e.detail : '清理失败，请稍后重试';
    } finally {
      if (!this.disposed) this.busy = false;
    }
  }

  build() {
    Column({ space: 8 }) {
      GridRow({ columns: 2, gutter: { x: 8, y: 8 } }) {
        ForEach(Object.keys(CACHE_KEYS), (key: string, index: number) => {
          GridCol() {
            ActionLink({ label: key, danger: true, selected: this.target === index,
              disabled: this.busy, action: () => this.clear(index) })
          }
        }, (key: string) => key)
      }.width('100%')
      if (this.busy) LoadingProgress().height(24).width(24).alignSelf(ItemAlign.Center)
      else if (this.message) Text(this.message).fontSize(12)
        .fontColor(this.failed ? AppTheme.danger : AppTheme.currentTextPrimary)
    }.width(320).constraintSize({ maxWidth: '92%' }).padding(12)
    .backgroundColor(AppTheme.currentCardBackground).borderRadius(AppTheme.radiusCard)
    .border({ width: 0.5, color: AppTheme.currentBorder })
  }
}
