import { API } from './Api';
import { Http } from './Http';
import { AppState } from '../state/AppState';
import { User } from '../model/Models';
import { AccessControl } from './AccessControl';
import { accountRows, AuthorizedUser, checkedEmail, checkedCount, credentials, isCurrentUser } from '../model/Accounts';

type JsonMap = Record<string, Object>;

export class AccountService {
  static requireAccess(admin: boolean = false): void {
    if (admin) AccessControl.requireAdmin();
    else AccessControl.requireSuperuser();
  }

  static async users(): Promise<User[]> {
    AccountService.requireAccess();
    return accountRows(await Http.get<Object>(API.AUTH_USER)).map(User.fromJson).filter(u => u.id > 0 || !!u.username);
  }

  static async licenses(): Promise<AuthorizedUser[]> {
    AccountService.requireAccess(true);
    if (!await AppState.I.checkAdminAccess()) throw new Error('无法确认授权管理权限');
    return accountRows(await Http.get<Object>(API.ADMIN_USER)).map(row => new AuthorizedUser(row))
      .filter(u => u.id > 0 || !!u.email || !!u.username);
  }

  private static validId(id: number): string {
    if (!Number.isSafeInteger(id) || id <= 0) throw new Error('无效的用户编号');
    return String(id);
  }

  static async save(user: User | null, name: string, password: string, confirm: string): Promise<void> {
    AccountService.requireAccess();
    const data = credentials(name, password, confirm);
    if (user === null) {
      await Http.post<Object>(API.AUTH_USER, data);
    } else {
      await Http.put<Object>(`${API.AUTH_USER}/${AccountService.validId(user.id)}`, data);
      if (isCurrentUser(user, AppState.I.auth.user)) await AppState.I.getUser();
    }
  }

  static async change(user: User, remove: boolean): Promise<void> {
    AccountService.requireAccess();
    if (isCurrentUser(user, AppState.I.auth.user)) throw new Error('不能停用或删除当前账号');
    const url = `${API.AUTH_USER}/${AccountService.validId(user.id)}`;
    if (remove) {
      await Http.delete<Object>(url);
    } else {
      const body = user.toJson();
      body['is_active'] = !user.isActive;
      await Http.put<Object>(url, body);
    }
  }

  static async invite(address: string, notify: boolean): Promise<void> {
    AccountService.requireAccess(!notify);
    const query: Record<string, string> = { 'invite_email': checkedEmail(address) };
    if (!notify) query['notify'] = 'false';
    await Http.post<Object>(API.ADMIN_USER, null, query);
  }

  static async renew(user: AuthorizedUser, pay: string, days: string, trial: boolean): Promise<void> {
    AccountService.requireAccess(true);
    const body: JsonMap = { 'expire': checkedCount(days, '授权天数', 1),
      'pay': checkedCount(pay, '付费金额', 1), 'try_user': trial };
    await Http.post<Object>(API.ADMIN_RESET_TOKEN, body, { 'user_id': AccountService.validId(user.id) });
  }

  static async resetInvites(user: AuthorizedUser | null, count: string): Promise<void> {
    AccountService.requireAccess(true);
    if (user === null) {
      await Http.get<Object>(API.ADMIN_RESET_INVITE, { 'count': String(checkedCount(count, '邀请数量', 0)) });
    } else {
      AccountService.validId(user.id);
      await Http.put<Object>(API.ADMIN_USER, { 'id': user.id, 'email': user.email,
        'invite': checkedCount(count, '邀请数量', 3, 5) } as JsonMap);
    }
  }

  static async removeLicense(user: AuthorizedUser): Promise<void> {
    AccountService.requireAccess(true);
    await Http.delete<Object>(`${API.ADMIN_USER}/${AccountService.validId(user.id)}`);
  }

  static async sendEmail(user: AuthorizedUser): Promise<void> {
    AccountService.requireAccess(true);
    await Http.get<Object>(API.ADMIN_SEND_TOKEN, { 'user_id': AccountService.validId(user.id) });
  }
}
