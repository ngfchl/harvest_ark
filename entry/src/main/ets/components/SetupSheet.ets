import { API } from '../common/Api';
import { AppConfig } from '../common/AppConfig';
import { Http, HttpError } from '../common/Http';
import { AppTheme } from '../common/AppTheme';
import { SafeArea } from '../common/SafeArea';
import { FormField, FormHeader, FormSelect, FormSwitch } from './FormControls';

type JsonMap = Record<string, Object>;

@Component
export struct SetupSheet {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  defaults: JsonMap = {};
  close: () => void = () => {};
  complete: (username: string, password: string) => void = () => {};
  @State sqlite: boolean = false;
  @State host: string = '';
  @State port: string = '';
  @State db: string = '';
  @State user: string = '';
  @State pass: string = '';
  @State debug: boolean = false;
  @State ready: boolean = false;
  @State admin: string = 'admin';
  @State password: string = '';
  @State confirmation: string = '';
  @State busy: boolean = false;
  @State error: string = '';
  private active: boolean = true;

  aboutToAppear(): void {
    this.selectDatabase(false);
  }

  aboutToDisappear(): void {
    this.active = false;
  }

  private selectDatabase(sqlite: boolean): void {
    this.sqlite = sqlite;
    const config = this.defaults[sqlite ? 'sqlite' : 'pgsql'] as JsonMap;
    this.db = String(config?.['name'] || (sqlite ? 'db/data.sqlite3' : 'goharvest'));
    this.host = String(config?.['host'] || 'go-harvest-postgres');
    this.port = String(config?.['port'] || '5432');
    this.user = String(config?.['user'] || 'goharvest');
    this.pass = String(config?.['pass'] ?? '');
    this.error = '';
  }

  private validate(): string {
    if (this.ready) {
      if (!this.admin.trim()) return '请输入管理员用户名';
      if (this.password.length < 6) return '管理员密码至少需要 6 位';
      return this.password === this.confirmation ? '' : '两次输入的密码不一致';
    }
    if (!this.db.trim()) return this.sqlite ? '请输入数据库文件名' : '请输入数据库名称';
    if (!this.sqlite) {
      if (!this.host.trim() || !this.user.trim()) return '请填写数据库地址和用户名';
      if (!/^\d+$/.test(this.port) || Number(this.port) < 1 || Number(this.port) > 65535) return '端口应为 1–65535';
    }
    return '';
  }

  private async submit(): Promise<void> {
    if (this.busy) return;
    this.error = this.validate();
    if (this.error) return;
    this.busy = true;
    try {
      if (this.ready) {
        await Http.post<Object>(API.SETUP_INIT, {
          'admin_user': this.admin.trim(), 'admin_pass': this.password
        } as JsonMap);
        if (this.active) this.complete(this.admin.trim(), this.password);
      } else {
        const body: JsonMap = {
          'database_type': this.sqlite ? 'sqlite' : 'pgsql', 'debug': this.debug, 'name': this.db.trim()
        };
        if (!this.sqlite) {
          body['host'] = this.host.trim();
          body['port'] = this.port;
          body['user'] = this.user.trim();
          body['pass'] = this.pass;
        }
        await Http.post<Object>(API.SETUP_DATABASE, body);
        this.ready = true;
      }
    } catch (e) {
      this.error = e instanceof HttpError ? e.detail : '初始化失败，请检查服务器配置';
    } finally {
      this.busy = false;
    }
  }

  build() {
    Column({ space: 12 }) {
      FormHeader({ title: 'Go Harvest 初始化', close: this.close })
      Text(AppConfig.baseUrl).fontSize(13).fontColor(AppTheme.currentTextMuted).maxLines(2)
      Text(this.ready ? '2 / 2    创建管理员' : '1 / 2    配置数据库')
        .width('100%').fontWeight(FontWeight.Bold).fontColor(AppTheme.currentAccent)
      Scroll() {
        Column({ space: 14 }) {
          if (this.ready) {
            FormField({ label: '管理员用户名', value: this.admin, change: v => this.admin = v })
            FormField({ label: '管理员密码', hint: '至少 6 位', type: InputType.Password,
              value: this.password, change: v => this.password = v })
            FormField({ label: '确认密码', type: InputType.Password,
              value: this.confirmation, change: v => this.confirmation = v })
            Button('重新配置数据库').backgroundColor(AppTheme.currentBackground).fontColor(AppTheme.currentTextSecondary)
              .onClick(() => { this.error = ''; this.ready = false; })
              .type(ButtonType.Normal)
              .borderRadius(AppTheme.radiusButton)
          } else {
            FormSelect({ label: '数据库类型', values: ['PostgreSQL', 'SQLite'], selectedIndex: this.sqlite ? 1 : 0,
              change: index => this.selectDatabase(index === 1) })
            if (!this.sqlite) {
              FormField({ label: '数据库地址', value: this.host, change: v => this.host = v })
              FormField({ label: '端口', type: InputType.Number, value: this.port, change: v => this.port = v })
              FormField({ label: '用户名', value: this.user, change: v => this.user = v })
              FormField({ label: '密码', type: InputType.Password, value: this.pass, change: v => this.pass = v })
            }
            FormField({ label: this.sqlite ? '数据库文件' : '数据库名称', value: this.db, change: v => this.db = v })
            FormSwitch({ label: '数据库调试日志', checked: this.debug, change: v => this.debug = v })
          }
        }.width('100%').padding({ bottom: 12 })
      }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(215) }).align(Alignment.Top)
      if (this.error) {
        Text(this.error).fontSize(13).fontColor(AppTheme.danger)
      }
      Button(this.busy ? '正在提交…' : (this.ready ? '完成初始化' : '校验并同步数据库'))
        .width('100%').height(46).backgroundColor(AppTheme.currentAccent).onClick(() => this.submit())
        .type(ButtonType.Normal)
        .borderRadius(AppTheme.radiusButton)
    }.padding({ left: 20, right: 20, top: 8, bottom: SafeArea.bottomPadding + 12 })
    .alignItems(HorizontalAlign.Start).width('100%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).backgroundColor(AppTheme.currentCardBackground)
    .enabled(!this.busy)
  }
}
