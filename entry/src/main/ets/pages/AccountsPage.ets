import { LengthMetrics } from '@kit.ArkUI';
import { AccountService } from '../common/AccountService';
import { AccessControl } from '../common/AccessControl';
import { AppTheme } from '../common/AppTheme';
import { SafeArea } from '../common/SafeArea';
import { AccountAction, AccountEditor } from '../components/AccountEditor';
import { PageBar, ActionLink, RetryPanel, confirmAction } from '../components/PageControls';
import { LoadingView } from '../components/Widgets';
import { AuthorizedUser, isCurrentUser } from '../model/Accounts';
import { User } from '../model/Models';
import { AppState } from '../state/AppState';
import { ListRefresh, ListSwipeAction, performSwipeAction } from '../components/ListInteractions';

@Entry
@Component
struct AccountsPage {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  private listScroller: ListScroller = new ListScroller();
  @State admin: boolean = false;
  @State users: User[] = [];
  @State licenses: AuthorizedUser[] = [];
  @State query: string = '';
  @State loading: boolean = false;
  @State busy: boolean = false;
  @State error: string = '';
  @State sheet: boolean = false;
  @State revision: number = 0;
  private mode: AccountAction = AccountAction.Create;
  private selectedUser: User | null = null;
  private selectedLicense: AuthorizedUser | null = null;
  private active: boolean = false;

  aboutToAppear(): void {
    this.active = true;
    const params = this.getUIContext().getRouter().getParams() as Record<string, Object> | undefined;
    this.admin = params?.['admin'] === true;
    if (this.admin) {
      if (!AccessControl.loggedIn() || !AccessControl.superuser()) {
        AccessControl.enterPage(this.getUIContext(), false);
        return;
      }
      if (!AccessControl.admin()) {
        this.error = AppStorage.get<string>('adminAccessError') || '当前账号无授权管理权限';
        return;
      }
    } else if (!AccessControl.enterPage(this.getUIContext(), false)) return;
    this.load();
  }

  aboutToDisappear(): void {
    this.active = false;
  }

  private async load(): Promise<void> {
    if (this.loading || !this.active) return;
    this.loading = true;
    this.error = '';
    try {
      if (this.admin && !AccessControl.admin()) await AppState.I.checkAdminAccess();
      if (this.admin) AccessControl.requireAdmin();
      else AccessControl.requireSuperuser();
      if (this.admin) {
        this.licenses = await AccountService.licenses();
      } else {
        this.users = await AccountService.users();
      }
      this.revision++;
    } catch (e) {
      this.error = e instanceof Error ? e.message : '加载失败';
    } finally {
      this.loading = false;
    }
  }

  @Builder
  private userSwipeStart(user: User) {
    ListSwipeAction('编辑', false, this.busy || this.loading,
      () => performSwipeAction(this.listScroller, () => this.edit(AccountAction.Edit, user)))
  }

  @Builder
  private userSwipeEnd(user: User) {
    ListSwipeAction('启停', false, this.busy || this.loading || isCurrentUser(user, AppState.I.auth.user),
      () => performSwipeAction(this.listScroller, () => this.change(user, false)))
  }

  @Builder
  private licenseSwipeStart(user: AuthorizedUser) {
    ListSwipeAction('续期', false, this.busy || this.loading,
      () => performSwipeAction(this.listScroller, () => this.edit(AccountAction.Renew, null, user)))
  }

  @Builder
  private licenseSwipeEnd(user: AuthorizedUser) {
    ListSwipeAction('删除', true, this.busy || this.loading || user.id <= 0,
      () => performSwipeAction(this.listScroller, () => this.perform('删除授权',
        `确认删除 ${user.title()} 的授权？删除后无法恢复。`, () => AccountService.removeLicense(user), true)))
  }

  private edit(mode: AccountAction, user: User | null = null, license: AuthorizedUser | null = null): void {
    if (this.busy || this.loading || this.sheet) return;
    this.mode = mode;
    this.selectedUser = user;
    this.selectedLicense = license;
    this.sheet = true;
  }

  private async perform(title: string, message: string, task: () => Promise<void>, danger: boolean = false,
    reload: boolean = true): Promise<void> {
    if (this.busy || this.loading) return;
    this.busy = true;
    const context = this.getUIContext();
    try {
      if (!await confirmAction(context, title, message, danger) || !this.active) return;
      await task();
      if (!this.active) return;
      context.getPromptAction().showToast({ message: title + '成功' });
      if (reload) await this.load();
    } catch (e) {
      if (this.active) context.getPromptAction().showToast({ message: e instanceof Error ? e.message : '操作失败' });
    } finally {
      if (this.active) this.busy = false;
    }
  }

  private change(user: User, remove: boolean): void {
    const label = remove ? '删除' : user.isActive ? '停用' : '启用';
    this.perform(label + '用户', `确定${label}用户「${user.username}」？${remove ? '删除后无法恢复。' : ''}`,
      () => AccountService.change(user, remove), remove || user.isActive);
  }

  private filteredUsers(): User[] {
    const key = this.query.trim().toLowerCase();
    return this.users.filter(row => `${row.id} ${row.username} ${row.email}`.toLowerCase().includes(key));
  }

  private filteredLicenses(): AuthorizedUser[] {
    const key = this.query.trim().toLowerCase();
    return this.licenses.filter(row => `${row.id} ${row.username} ${row.email} ${row.marked}`.toLowerCase().includes(key));
  }

  private summary(): string {
    if (this.admin) {
      const expired = this.licenses.filter(row => row.expired()).length;
      const trials = this.licenses.filter(row => row.trial && !row.expired()).length;
      return `共 ${this.licenses.length} 人 · 试用中 ${trials} · 已过期 ${expired}`;
    }
    return `共 ${this.users.length} 人 · 已启用 ${this.users.filter(user => user.isActive).length}`;
  }

  @Builder
  private userCard(user: User) {
    Column({ space: 8 }) {
      Row({ space: 10 }) {
        Text(user.username || '未命名用户').fontSize(17).fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.currentTextPrimary).layoutWeight(1)
        Text(user.isActive ? '已启用' : '已停用').fontSize(13)
          .fontColor(user.isActive ? AppTheme.currentTextSecondary : AppTheme.danger)
      }.width('100%')
      Text((isCurrentUser(user, AppState.I.auth.user) ? '当前账号 · ' : '') +
        (user.isSuperuser ? '超级用户' : user.isStaff ? '管理员' : '普通用户') + (user.email ? ' · ' + user.email : ''))
        .fontSize(14).fontColor(AppTheme.currentTextSecondary)
      if (user.id > 0) {
        Row({ space: 8 }) {
          ActionLink({ label: '编辑', grow: true, action: () => this.edit(AccountAction.Edit, user) }).layoutWeight(1).width('100%')
          ActionLink({ label: '重置密码', grow: true, action: () => this.edit(AccountAction.Password, user) }).layoutWeight(1).width('100%')
          if (!isCurrentUser(user, AppState.I.auth.user)) {
            ActionLink({ label: user.isActive ? '停用' : '启用', grow: true, action: () => this.change(user, false) }).layoutWeight(1).width('100%')
            ActionLink({ label: '删除', danger: true, grow: true, action: () => this.change(user, true) }).layoutWeight(1).width('100%')
          }
        }
      }
    }.alignItems(HorizontalAlign.Start).width('100%').padding(14)
    .backgroundColor(AppTheme.currentCardBackground).borderRadius(AppTheme.radiusCard)
  }

  @Builder
  private licenseCard(user: AuthorizedUser) {
    Column({ space: 8 }) {
      Row({ space: 10 }) {
        Text(user.title()).fontSize(16).fontWeight(FontWeight.Bold).layoutWeight(1).fontColor(AppTheme.currentTextPrimary)
        Text(user.expired() ? '已过期' : user.trial ? '试用' : '正式').fontSize(13)
          .fontColor(user.expired() ? AppTheme.danger : AppTheme.currentTextSecondary)
      }.width('100%')
      Text((user.expiresAt.includes('已过期') ? user.expiresAt : '到期 ' + (user.expiresAt || '未知')) + ' · 邀请 ' + user.invite)
        .fontSize(14).fontColor(AppTheme.currentTextSecondary)
      if (user.marked || user.updatedAt) {
        Text([user.marked, user.updatedAt].filter(s => !!s).join(' · ')).fontSize(13).fontColor(AppTheme.currentTextMuted)
      }
      if (user.id > 0) {
        Row({ space: 8 }) {
          ActionLink({ label: '续期', grow: true, action: () => this.edit(AccountAction.Renew, null, user) }).layoutWeight(1).width('100%')
          ActionLink({ label: '重置邀请', grow: true, action: () => this.edit(AccountAction.Invites, null, user) }).layoutWeight(1).width('100%')
          if (user.email) {
            ActionLink({ label: '发邮件', grow: true, action: () => this.perform('发送授权邮件', `确定发送到 ${user.email}？`,
              () => AccountService.sendEmail(user), false, false) }).layoutWeight(1).width('100%')
          }
          ActionLink({ label: '删除', danger: true, grow: true, action: () => this.perform('删除授权',
            `确认删除 ${user.title()} 的授权？删除后无法恢复。`, () => AccountService.removeLicense(user), true) }).layoutWeight(1).width('100%')
        }
      }
    }.alignItems(HorizontalAlign.Start).width('100%').padding(14)
    .backgroundColor(AppTheme.currentCardBackground).borderRadius(AppTheme.radiusCard)
  }

  @Builder
  private editor() {
    AccountEditor({ mode: this.mode, user: this.selectedUser, license: this.selectedLicense,
      close: () => this.sheet = false, saved: () => { this.sheet = false; this.load(); } })
  }

  build() {
    Column() {
      PageBar({ title: this.admin ? '授权管理' : '用户中心', actionLabel: '刷新', busy: this.busy || this.loading,
        action: () => this.load() })
      if (this.loading) {
        LoadingView()
      } else if (this.error) {
        RetryPanel({ message: this.error, retry: () => this.load() })
      } else {
        Column({ space: 12 }) {
          Row({ space: 8 }) {
            Text(this.summary()).layoutWeight(1).fontColor(AppTheme.currentTextSecondary).fontSize(14)
            Button(this.admin ? '新增授权' : '新增用户').height(42).width('auto').fontSize(14).backgroundColor(AppTheme.currentAccent)
              .onClick(() => this.edit(this.admin ? AccountAction.License : AccountAction.Create))
              .type(ButtonType.Normal)
              .borderRadius(AppTheme.radiusButton)
          }.width('100%')
          if (this.admin) {
            ActionLink({ label: '重置全部邀请', danger: true, action: () => this.edit(AccountAction.AllInvites) })
          }
          TextInput({ text: this.query, placeholder: this.admin ? '查找邮箱、用户名、编号或备注' : '查找用户名、编号或邮箱' })
            .fontSize(14).height(44).fontColor(AppTheme.currentTextPrimary).backgroundColor(AppTheme.currentCardBackground)
            .onChange(value => this.query = value)
          if (!(this.admin ? this.filteredLicenses().length : this.filteredUsers().length)) {
            Text(this.query.trim() ? '没有匹配的用户' : '暂无用户').fontColor(AppTheme.currentTextSecondary).padding(24)
          }
          ListRefresh({ refresh: () => this.load() }) {
          List({ space: 10, scroller: this.listScroller }) {
            if (this.admin) {
              ForEach(this.filteredLicenses(), (row: AuthorizedUser) => {
                ListItem() { this.licenseCard(row) }.swipeAction({ start: this.licenseSwipeStart(row), end: this.licenseSwipeEnd(row), edgeEffect: SwipeEdgeEffect.Spring })
              }, (row: AuthorizedUser) => `${this.revision}-${row.id}-${row.title()}`)
            } else {
              ForEach(this.filteredUsers(), (user: User) => {
                ListItem() { this.userCard(user) }.swipeAction({ start: this.userSwipeStart(user), end: this.userSwipeEnd(user), edgeEffect: SwipeEdgeEffect.Spring })
              }, (user: User) => `${this.revision}-${user.id}-${user.username}`)
            }
          }.height('100%').width('100%')
          }
        }.layoutWeight(1).width('100%').enabled(!this.busy)
        .padding({ left: 16, right: 16, bottom: SafeArea.bottomPadding + 10 })
      }
    }.width('100%').height('100%').backgroundColor(AppTheme.currentBackground)
    .bindSheet(this.sheet, this.editor(), { radius: AppTheme.sheetRadius,
      height: SheetSize.FIT_CONTENT, showClose: false, backgroundColor: AppTheme.currentCardBackground, onDisappear: () => this.sheet = false
    })
  }
}
