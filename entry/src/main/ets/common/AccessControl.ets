import { UIContext } from '@kit.ArkUI';
import { AppState } from '../state/AppState';
import { canAccessAccount } from '../model/Accounts';

export class AccessControl {
  static loggedIn(): boolean {
    return AppState.I.auth.loggedIn && !!AppState.I.auth.user && AppState.I.auth.user.isActive;
  }

  static superuser(): boolean {
    return AccessControl.loggedIn() && AppState.I.auth.user?.isSuperuser === true &&
      AppStorage.get<boolean>('superuser') === true;
  }

  static admin(): boolean {
    return canAccessAccount(AccessControl.loggedIn(), AppState.I.auth.user?.isSuperuser === true,
      AppStorage.get<boolean>('adminAccess') === true, true);
  }

  static requireLogin(): void {
    if (!AccessControl.loggedIn()) throw new Error('登录已失效，请重新登录');
  }

  static requireSuperuser(): void {
    if (!AccessControl.superuser()) throw new Error('当前账号无管理权限');
  }

  static requireAdmin(): void {
    if (!AccessControl.admin()) {
      const reason = AppStorage.get<string>('adminAccessError');
      throw new Error(reason || '当前账号无授权管理权限');
    }
  }

  static enterPage(context: UIContext, admin: boolean = false): boolean {
    try {
      if (admin) AccessControl.requireAdmin();
      else AccessControl.requireSuperuser();
      return true;
    } catch (error) {
      context.getPromptAction().showToast({ message: error instanceof Error ? error.message : '当前账号无操作权限' });
      context.getRouter().back();
      return false;
    }
  }
}
