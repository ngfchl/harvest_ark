import { AccountService } from '../common/AccountService';
import { AccessControl } from '../common/AccessControl';
import { AppTheme } from '../common/AppTheme';
import { SafeArea } from '../common/SafeArea';
import { AuthorizedUser, checkedEmail, checkedCount } from '../model/Accounts';
import { User } from '../model/Models';
import { FormField, FormHeader, FormSwitch } from './FormControls';
import { confirmAction } from './PageControls';

export enum AccountAction {
  Create, Edit, Password, Invite, License, Renew, Invites, AllInvites
}

const TITLES: string[] = ['新增用户', '编辑用户', '重置密码', '邀请用户', '新增授权', '续期授权', '重置邀请', '重置全部邀请'];

@Component
export struct AccountEditor {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  mode: AccountAction = AccountAction.Create;
  user: User | null = null;
  license: AuthorizedUser | null = null;
  close: () => void = () => {};
  saved: () => void = () => {};
  @State name: string = '';
  @State password: string = '';
  @State confirm: string = '';
  @State email: string = '';
  @State pay: string = '';
  @State days: string = '';
  @State trial: boolean = false;
  @State count: string = '3';
  @State error: string = '';
  @State saving: boolean = false;
  private active: boolean = false;

  aboutToAppear(): void {
    this.active = true;
    if ([AccountAction.Invite, AccountAction.License, AccountAction.Renew, AccountAction.Invites,
      AccountAction.AllInvites].includes(this.mode)) AccessControl.requireAdmin();
    else AccessControl.requireSuperuser();
    this.name = this.user?.username ?? '';
    this.pay = String(this.license?.pay ?? 168);
    this.days = String(this.license?.expire ?? 36600);
  }

  aboutToDisappear(): void {
    this.active = false;
    this.password = '';
    this.confirm = '';
  }

  private async submit(): Promise<void> {
    if (this.saving) return;
    this.error = '';
    this.saving = true;
    try {
      const context = this.getUIContext();
      const title = TITLES[this.mode];
      if (this.mode === AccountAction.Invite || this.mode === AccountAction.License) {
        const notify = this.mode === AccountAction.Invite;
        const email = checkedEmail(this.email);
        if (notify && !await confirmAction(context, title, `向 ${email} 发送试用邀请？`)) return;
        if (!this.active) return;
        await AccountService.invite(email, notify);
      } else if (this.mode === AccountAction.Renew && this.license) {
        const days = checkedCount(this.days, '授权天数', 1);
        const amount = checkedCount(this.pay, '付费金额', 1);
        if (!await confirmAction(context, title,
          `将为 ${this.license.title()} 重置授权令牌。${this.trial ? '试用' : '正式'}授权 ${days} 天，金额 ${amount}。`, true) || !this.active) return;
        await AccountService.renew(this.license, this.pay, this.days, this.trial);
      } else if (this.mode === AccountAction.Invites || this.mode === AccountAction.AllInvites) {
        const all = this.mode === AccountAction.AllInvites;
        if (!all && !this.license) throw new Error('请选择授权用户');
        const count = all ? checkedCount(this.count, '邀请数量', 0) : checkedCount(this.count, '邀请数量', 3, 5);
        if (!await confirmAction(context, title,
          `确定将${all ? '全部用户' : this.license?.title()}的邀请数量重置为 ${count}？`, true) || !this.active) return;
        await AccountService.resetInvites(all ? null : this.license, this.count);
      } else if (this.mode === AccountAction.Create || this.user) {
        await AccountService.save(this.user, this.name, this.password, this.confirm);
      } else {
        throw new Error('请选择用户');
      }
      if (!this.active) return;
      context.getPromptAction().showToast({ message: title + '成功' });
      this.saved();
    } catch (e) {
      if (this.active) this.error = e instanceof Error ? e.message : '提交失败，请重试';
    } finally {
      if (this.active) this.saving = false;
    }
  }

  build() {
    Scroll() {
      Column({ space: 14 }) {
        FormHeader({ title: TITLES[this.mode], close: this.close })
        if (this.license) {
          Text(this.license.title()).width('100%').fontColor(AppTheme.currentTextSecondary).fontSize(14)
        }
        if (this.mode === AccountAction.Invite || this.mode === AccountAction.License) {
          FormField({ label: '邮箱', hint: 'name@example.com', type: InputType.Email, value: this.email, change: v => this.email = v })
          Text(this.mode === AccountAction.Invite ? '确认后将发送试用邀请邮件。' : '只新增授权，稍后可单独发送邮件。')
            .fontColor(AppTheme.currentTextSecondary).fontSize(14).width('100%')
        } else if (this.mode === AccountAction.Renew) {
          FormField({ label: '付费金额', type: InputType.Number, value: this.pay, change: v => this.pay = v })
          FormField({ label: '授权天数', type: InputType.Number, value: this.days, change: v => this.days = v })
          FormSwitch({ label: '试用用户', checked: this.trial, change: v => this.trial = v })
        } else if (this.mode === AccountAction.Invites || this.mode === AccountAction.AllInvites) {
          FormField({ label: this.license ? '邀请数量（3 至 5）' : '每位用户的邀请数量', type: InputType.Number,
            value: this.count, change: v => this.count = v })
        } else {
          FormField({ label: '用户名', value: this.name, editable: this.mode !== AccountAction.Password, change: v => this.name = v })
          FormField({ label: this.user ? '新密码' : '密码', type: InputType.Password, value: this.password, change: v => this.password = v })
          FormField({ label: '确认密码', type: InputType.Password, value: this.confirm, change: v => this.confirm = v })
        }
        if (this.error) {
          Text(this.error).fontSize(14).fontColor(AppTheme.danger).width('100%')
        }
        Button(this.saving ? '正在提交…' : TITLES[this.mode]).height(46).width('100%')
          .backgroundColor(AppTheme.currentAccent).onClick(() => this.submit())
          .type(ButtonType.Normal)
          .borderRadius(AppTheme.radiusButton)
      }.width('100%').enabled(!this.saving)
      .padding({ top: 8, left: 20, right: 20, bottom: SafeArea.bottomPadding + 16 })
    }.width('100%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).align(Alignment.Top)
  }
}
