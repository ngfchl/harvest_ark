import { API } from '../common/Api';
import { AppTheme } from '../common/AppTheme';
import { Http, HttpError } from '../common/Http';
import { AppState } from '../state/AppState';
import { YAOWAN_AUTH_ENDPOINT, authResponseMessage, matchingYaowanSites, parseSiteAuthResponse,
  siteAuthUpdatePayload } from '../model/SiteAuth';
import { FormField } from './FormControls';
import { ActionLink, confirmAction } from './PageControls';

@Component
export struct SiteAuthTool {
  @State expanded: boolean = false;
  @State username: string = '';
  @State password: string = '';
  @State token: string = '';
  @State uid: string = '';
  @State busy: boolean = false;
  @State updating: boolean = false;
  @State message: string = '';
  @State error: string = '';
  @State matchingCount: number = -1;
  private disposed: boolean = false;
  private serial: number = 0;

  aboutToDisappear(): void {
    this.disposed = true;
    this.serial++;
    this.password = '';
    this.token = '';
    this.uid = '';
  }

  private toast(text: string): void {
    this.getUIContext().getPromptAction().showToast({ message: text });
  }

  private async fetchToken(): Promise<void> {
    if (this.busy || this.updating) return;
    if (!this.username.trim() || !this.password) {
      this.error = '请输入药丸用户名和密码';
      return;
    }
    const session = AppState.I.sessionRevision;
    const serial = ++this.serial;
    this.busy = true;
    this.error = '';
    this.message = '';
    this.token = '';
    this.uid = '';
    this.matchingCount = -1;
    try {
      const response = await Http.postExternal(YAOWAN_AUTH_ENDPOINT, {
        'identification': this.username.trim(), 'password': this.password, 'remember': 1
      });
      if (this.disposed || serial !== this.serial || session !== AppState.I.sessionRevision) return;
      const result = parseSiteAuthResponse(response);
      if (!result.found) throw new Error(authResponseMessage(response) || '未识别到 Token 或 UID');
      this.token = result.token;
      this.uid = result.uid;
      this.message = '已获取药丸授权信息';
      this.password = '';
    } catch (error) {
      if (!this.disposed && serial === this.serial) {
        this.error = error instanceof HttpError ? error.detail : error instanceof Error ? error.message : 'Token 获取失败';
      }
    } finally {
      if (!this.disposed && serial === this.serial) this.busy = false;
    }
  }

  private async updateSites(): Promise<void> {
    if (!this.token || this.updating || this.busy) return;
    const session = AppState.I.sessionRevision;
    this.updating = true;
    this.error = '';
    this.message = '';
    try {
      const raw = await Http.get<Object>(API.MYSITE_LIST);
      if (this.disposed || session !== AppState.I.sessionRevision) return;
      const matches = matchingYaowanSites(raw);
      this.matchingCount = matches.length;
      if (!matches.length) {
        this.message = '未找到药丸站点，未修改任何配置';
        return;
      }
      const names = matches.map(row => String(row['nickname'] || row['name'] || row['site'])).join('、');
      const confirmed = await confirmAction(this.getUIContext(), '更新药丸站点授权',
        `将把 Token${this.uid ? ' 与 UID' : ''}写入 ${matches.length} 个匹配站点：${names}。其他配置保持不变。`, true);
      if (!confirmed || this.disposed || session !== AppState.I.sessionRevision) return;
      let completed = 0;
      for (const row of matches) {
        if (this.disposed || session !== AppState.I.sessionRevision) return;
        try {
          await Http.put<Object>(`${API.MYSITE_LIST}/${Number(row['id'])}`, siteAuthUpdatePayload(row, this.token, this.uid));
          completed++;
        } catch (error) {
          this.error = `${String(row['nickname'] || row['site'])} 更新失败：` +
            (error instanceof HttpError ? error.detail : '请求失败');
        }
      }
      if (!this.disposed && session === AppState.I.sessionRevision) {
        this.message = `已更新 ${completed}/${matches.length} 个药丸站点的授权信息`;
        this.toast(this.message);
      }
    } catch (error) {
      if (!this.disposed) this.error = error instanceof HttpError ? error.detail : '站点列表加载失败';
    } finally {
      if (!this.disposed) this.updating = false;
    }
  }

  build() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Text('药丸 Token').fontSize(16).fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.currentTextPrimary).layoutWeight(1)
        ActionLink({ label: this.expanded ? '收起' : '展开', inline: true, action: () => this.expanded = !this.expanded })
      }.width('100%')
      if (this.expanded) {
        Text('使用药丸账号密码获取 Token，并回填匹配的站点。密码不会保存。')
          .fontSize(13).fontColor(AppTheme.currentTextMuted).width('100%')
        FormField({ label: '药丸用户名', value: this.username, change: (value: string) => this.username = value })
        FormField({ label: '药丸密码', value: this.password, type: InputType.Password,
          change: (value: string) => this.password = value })
        Text(YAOWAN_AUTH_ENDPOINT).fontSize(12).fontColor(AppTheme.currentTextMuted)
          .copyOption(CopyOptions.LocalDevice).width('100%')
        ActionLink({ label: this.busy ? '正在获取…' : '获取 Token', action: () => this.fetchToken() })
        if (this.token || this.uid) {
          Divider().color(AppTheme.currentBorder)
          if (this.token) Text('Token 已获取').fontSize(14).fontColor(AppTheme.currentTextPrimary)
          if (this.uid) Text('UID ' + this.uid).fontSize(14).fontColor(AppTheme.currentTextPrimary)
          ActionLink({ label: this.updating ? '正在更新…' : '匹配并回填药丸站点', action: () => this.updateSites() })
        }
        if (this.matchingCount >= 0) {
          Text('匹配药丸站点 ' + this.matchingCount + ' 个').fontSize(13).fontColor(AppTheme.currentTextSecondary)
        }
        if (this.message) Text(this.message).fontSize(13).fontColor(AppTheme.currentTextSecondary)
        if (this.error) Text(this.error).fontSize(13).fontColor(AppTheme.danger).copyOption(CopyOptions.LocalDevice)
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding(16).borderRadius(AppTheme.radiusCard)
    .backgroundColor(AppTheme.currentCardBackground).enabled(!this.busy && !this.updating)
  }
}
