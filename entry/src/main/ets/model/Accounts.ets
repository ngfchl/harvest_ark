import { User, ModelsSafe } from './Models';

type JsonMap = Record<string, Object>;

export const ADMIN_USER_AUTHORIZED_EMAIL = 'ngfchl@126.com';

// 对应 admin_user_access.dart，授权邮箱固定，不允许其他账号通过角色获得入口。
export function canOpenAdminUsers(info: Object | null | undefined): boolean {
  if (!info || typeof info !== 'object' || Array.isArray(info)) return false;
  const name = (info as JsonMap)['username'];
  return typeof name === 'string' && name.trim().toLowerCase() === ADMIN_USER_AUTHORIZED_EMAIL;
}

export function licenseExpired(expiresAt: string, now: number = Date.now()): boolean {
  const value = expiresAt.trim();
  if (!value) return false;
  if (/已过期|授权过期|expired/i.test(value) && !/未过期/.test(value)) return true;
  if (!/^\d{4}-\d{2}-\d{2}/.test(value) && !/^\d{10,13}$/.test(value)) return false;
  const numeric = /^\d{10,13}$/.test(value);
  const parsed = numeric ? new Date(Number(value) * (value.length === 10 ? 1000 : 1)) :
    new Date(value.replace(' ', 'T'));
  if (Number.isNaN(parsed.getTime())) return false;
  if (!numeric && /^\d{4}-\d{2}-\d{2}$/.test(value)) parsed.setHours(23, 59, 59, 999);
  return parsed.getTime() < now;
}

export class AuthInfoStatus {
  state: string = 'unknown';
  message: string = '授权状态未获取';
  username: string = '';
  expiresAt: string = '';

  constructor(info: Object | null = null, error: string = '', now: number = Date.now()) {
    const failure = error.trim();
    if (failure) {
      this.state = 'error';
      this.message = '授权信息获取失败 · ' + failure;
      return;
    }
    if (!info || typeof info !== 'object' || Array.isArray(info)) return;
    const row = info as JsonMap;
    this.username = ModelsSafe.str(row, ['username', 'user_name', 'email']);
    this.expiresAt = ModelsSafe.str(row, ['time_expire', 'timeExpire', 'expires_at', 'expiresAt']);
    const trial = ModelsSafe.bool(row, ['try_user', 'tryUser', 'trial']);
    if (licenseExpired(this.expiresAt, now)) {
      this.state = 'expired';
      this.message = this.expiresAt.includes('过期') ? '授权已过期' : `授权已过期 · ${this.expiresAt}`;
    } else if (trial) {
      this.state = 'trial';
      this.message = this.expiresAt ? `试用授权 · ${this.expiresAt}` : '试用授权';
    } else if (this.username || this.expiresAt) {
      this.state = 'valid';
      this.message = this.expiresAt ? `授权有效 · ${this.expiresAt}` : `授权有效 · ${this.username}`;
    } else {
      this.message = '授权信息不完整';
    }
  }
}

export function canShowAdminUsersEntry(active: boolean, user: User | null, info: Object | null | undefined): boolean {
  if (!active || !user || !user.isActive || !user.isSuperuser || !canOpenAdminUsers(info)) return false;
  const row = info as JsonMap;
  const expiresAt = ModelsSafe.str(row, ['time_expire', 'timeExpire']);
  return !licenseExpired(expiresAt);
}

export function accountRows(data: Object): JsonMap[] {
  let rows = data;
  if (data && typeof data === 'object' && !Array.isArray(data)) {
    const map = data as JsonMap;
    for (const key of ['users', 'list', 'results', 'items', 'data']) {
      if (Array.isArray(map[key])) {
        rows = map[key];
        break;
      }
    }
  }
  if (!Array.isArray(rows)) throw new Error('用户列表格式异常');
  return (rows as JsonMap[]).filter(row => row && typeof row === 'object' && !Array.isArray(row));
}

export function isCurrentUser(user: User, current: User | null): boolean {
  return current !== null && ((user.id > 0 && current.id === user.id) ||
    (!!user.username && current.username === user.username));
}

export function checkedEmail(input: string): string {
  const value = input.trim();
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value)) throw new Error('请填写有效的邮箱地址');
  return value;
}

export function checkedCount(input: string, label: string, min: number, max: number = Number.MAX_SAFE_INTEGER): number {
  const value = Number(input);
  if (!/^\d+$/.test(input.trim()) || !Number.isSafeInteger(value) || value < min || value > max) {
    throw new Error(max === Number.MAX_SAFE_INTEGER ? `${label}应为不小于 ${min} 的整数` : `${label}应为 ${min} 到 ${max} 之间的整数`);
  }
  return value;
}

export function credentials(name: string, password: string, confirm: string): JsonMap {
  if (!name.trim()) throw new Error('请填写用户名');
  if (!password.trim()) throw new Error('请填写密码');
  if (password !== confirm) throw new Error('两次输入的密码不一致');
  return { 'username': name.trim(), 'password': password };
}

export class AuthorizedUser {
  id: number;
  username: string;
  email: string;
  pay: number;
  invite: number;
  trial: boolean;
  marked: string;
  expire: number;
  expiresAt: string;
  updatedAt: string;

  constructor(row: JsonMap) {
    this.id = Number(row['id'] ?? 0);
    this.username = ModelsSafe.str(row, ['username']);
    this.email = ModelsSafe.str(row, ['email']);
    this.pay = ModelsSafe.number(row, ['pay']) || 168;
    this.invite = ModelsSafe.number(row, ['invite']);
    this.trial = ModelsSafe.bool(row, ['try_user', 'tryUser']);
    this.marked = ModelsSafe.str(row, ['marked']);
    this.expire = ModelsSafe.number(row, ['expire', 'expire_days']) || 36600;
    this.expiresAt = ModelsSafe.str(row, ['time_expire', 'timeExpire']);
    this.updatedAt = ModelsSafe.str(row, ['updated_at', 'updatedAt', 'update_time', 'time_update', 'last_update']);
  }

  expired(): boolean {
    return licenseExpired(this.expiresAt);
  }

  title(): string {
    return this.email || this.username || `用户 #${this.id}`;
  }
}

export function canAccessAccount(active: boolean, superuser: boolean, adminAccess: boolean, adminRequired: boolean): boolean {
  return active && superuser && (!adminRequired || adminAccess);
}
