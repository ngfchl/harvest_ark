import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { CrossPlatform } from '../common/CrossPlatform';
import { AccessControl } from '../common/AccessControl';
import { ThemeMode, readThemeMode, resolveDark } from '../model/ThemeMode';
import { ThemeScheme, ThemeColorOverrides, normalizeThemeScheme, readThemeOverrides,
  writeThemeOverrides } from '../model/ThemePalette';
import { NoticeDelivery } from '../common/NoticeDelivery';
import { Http, HttpError } from '../common/Http';
import { SecureStorage } from '../common/SecureStorage';
import { router } from '@kit.ArkUI';
import { Logger } from '../common/Logger';
import { Prefs, StorageKeys } from '../common/Prefs';
import { API } from '../common/Api';
import { AppConfig } from '../common/AppConfig';
import { PreloadService } from '../common/PreloadService';
import { User } from '../model/Models';
import { AuthInfoStatus, canOpenAdminUsers } from '../model/Accounts';

/** 认证状态，对应 modules/auth/auth_provider.dart 的 AuthState */
export class AuthState {
  loading: boolean = false;
  loggedIn: boolean = false;
  accessToken: string = '';
  refreshToken: string = '';
  user: User | null = null;
}

/** 主题状态，对应 core/theme/theme_provider.dart 的 ThemeState */
export class ThemeState {
  mode: ThemeMode = 'system';
  dark: boolean = false;
  accent: string = '#0369A1';
  radius: number = 14;
  spacing: number = 12;
  scheme: ThemeScheme = 'neutral';
  lightColors: ThemeColorOverrides = new ThemeColorOverrides();
  darkColors: ThemeColorOverrides = new ThemeColorOverrides();

  static async load(): Promise<ThemeState> {
    const t = new ThemeState();
    const raw = await Prefs.getGlobalJson<Record<string, Object>>(StorageKeys.themeState);
    if (raw !== null) {
      t.mode = readThemeMode(raw['mode'], raw['dark']);
      if (/^#[\da-f]{6}$/i.test(String(raw['accent']))) t.accent = String(raw['accent']);
      t.radius = Number(raw['radius'] ?? 14);
      t.spacing = Number(raw['spacing'] ?? 12);
      t.scheme = normalizeThemeScheme(raw['scheme']);
      t.lightColors = readThemeOverrides(raw['lightColors'] as Record<string, Object> | undefined);
      t.darkColors = readThemeOverrides(raw['darkColors'] as Record<string, Object> | undefined);
    }
    return t;
  }

  async save(): Promise<void> {
    const obj: Record<string, Object> = { 'mode': this.mode, 'accent': this.accent,
      'radius': this.radius, 'spacing': this.spacing, 'scheme': this.scheme,
      'lightColors': writeThemeOverrides(this.lightColors), 'darkColors': writeThemeOverrides(this.darkColors) };
    await Prefs.setGlobalJson(StorageKeys.themeState, obj);
  }
}

/**
 * 全局应用状态（V2 可观察），集中管理认证与主题。
 * 对应 Flutter 端的 authProvider / themeProvider / loginHistoryProvider。
 */
@ObservedV2
export class AppState {
  @Trace auth: AuthState = new AuthState();
  @Trace theme: ThemeState = new ThemeState();
  @Trace loginHistory: Array<LoginHistoryEntry> = [];
  @Trace unreadNoticeCount: number = 0;
  sessionRevision: number = 0;
  private themeContext: common.UIAbilityContext | null = null;
  private systemDark: boolean = false;
  private authWrites: Promise<void> = Promise.resolve();
  private readonly accessAlias: string = 'session:access';
  private readonly refreshAlias: string = 'session:refresh';
  private static instance: AppState | null = null;

  static get I(): AppState {
    if (AppState.instance === null) {
      AppState.instance = new AppState();
    }
    return AppState.instance;
  }

  private queueAuthWrite(action: () => Promise<void>): Promise<void> {
    const pending = this.authWrites.then(action);
    this.authWrites = pending.catch(() => {});
    return pending;
  }

  private async clearLegacyTokens(): Promise<void> {
    await Prefs.removeGlobal(StorageKeys.accessToken);
    await Prefs.removeGlobal(StorageKeys.refreshToken);
  }

  /** 启动时恢复登录态，并迁移旧版明文 JWT。 */
  async restore(context: common.UIAbilityContext): Promise<void> {
    Http.setUnauthorizedHandler(() => this.tryRefreshToken());
    Http.setExpiredHandler(() => this.expire());
    this.themeContext = context;
    this.theme = await ThemeState.load();
    this.systemDark = context.config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    await this.refreshSystemTheme();
    AppStorage.setOrCreate('systemDark', this.systemDark);
    this.applyThemeColorMode();
    const saved = await Prefs.getGlobalJson<Record<string, Object>>(StorageKeys.authState);
    await this.clearLegacyTokens();
    if (!saved) return;
    if (saved['server'] !== AppConfig.baseUrl || !AppConfig.validBaseUrl(AppConfig.baseUrl) ||
      saved['loggedIn'] !== true) {
      await this.logout();
      return;
    }
    const session = new AuthState();
    const legacy = typeof saved['accessToken'] === 'string';
    try {
      session.accessToken = legacy ? String(saved['accessToken']) : await SecureStorage.read(this.accessAlias);
      session.refreshToken = legacy ? String(saved['refreshToken'] ?? '') : await SecureStorage.read(this.refreshAlias);
    } catch {
      AppStorage.setOrCreate('loginMessage', '系统凭据暂不可读取，请重新登录');
      return;
    }
    const userJson = saved['user'] as Record<string, Object> | undefined;
    const username = String(saved['username'] ?? userJson?.['username'] ?? '');
    if (!username || !session.accessToken) {
      await this.logout();
      return;
    }
    session.user = new User();
    session.user.username = username;
    session.loggedIn = true;
    this.auth = session;
    this.sessionRevision++;
    Prefs.setScope(AppConfig.baseUrl, username);
    Http.beginSession(session.accessToken);
    await this.loadFeatures();
    if (legacy && session === this.auth) await this.saveAuth();
    if (session === this.auth) await this.getUser();
  }

  async login(server: string, username: string, password: string): Promise<void> {
    this.auth.loading = true;
    const revision = this.sessionRevision;
    try {
      const tokens = await Http.post<Record<string, Object>>(API.TOKEN_PAIR, {
        'username': username, 'password': password
      } as Record<string, Object>);
      if (revision !== this.sessionRevision || server !== AppConfig.baseUrl) throw new Error('登录已取消');
      if (!tokens || !tokens['access']) throw new Error('服务器未返回登录令牌');
      const session = new AuthState();
      session.accessToken = String(tokens['access']);
      session.refreshToken = String(tokens['refresh'] ?? '');
      session.loggedIn = true;
      session.user = new User();
      session.user.username = username;
      this.auth = session;
      this.sessionRevision++;
      Http.beginSession(session.accessToken);
      Prefs.setScope(server, username);
      await this.loadFeatures();
      await this.saveAuth();
      await this.getUser();
      if (session !== this.auth || !session.loggedIn) throw new Error('登录状态已失效');
      await this.addLoginHistory(server, username, password);
      if (session === this.auth) Logger.info('登录成功');
    } finally {
      this.auth.loading = false;
    }
  }

  private async expire(): Promise<void> {
    if (!this.auth.loggedIn) return;
    AppStorage.setOrCreate('loginMessage', '登录已过期或账号已停用，请重新登录');
    await this.logout();
    if (Number(router.getLength()) > 1) {
      router.back({ url: 'pages/Index' });
    }
  }

  /** 网络中断保留会话，服务端明确拒绝刷新才退出。 */
  async tryRefreshToken(): Promise<boolean> {
    const session = this.auth;
    const refresh = session.refreshToken;
    if (!session.loggedIn) return false;
    if (!refresh) {
      await this.expire();
      return false;
    }
    try {
      const tokens = await Http.post<Record<string, Object>>(API.TOKEN_REFRESH, {
        'refresh': refresh
      } as Record<string, Object>);
      if (this.auth !== session || !session.loggedIn) return false;
      const access = String(tokens?.['access'] ?? '');
      if (!access) {
        await this.expire();
        return false;
      }
      session.accessToken = access;
      session.refreshToken = String(tokens['refresh'] ?? '') || refresh;
      Http.setToken(access);
      await this.saveAuth();
      return session === this.auth;
    } catch (e) {
      if (this.auth === session && e instanceof HttpError &&
        (e.statusCode === 401 || e.statusCode === 403 ||
        /refresh token 无效|refresh.*过期|用户不存在|用户已被禁用/i.test(e.detail))) {
        await this.expire();
      }
      if (this.auth === session) Logger.warn('刷新令牌失败');
      return false;
    }
  }

  /** 拉取当前用户信息 */
  async getUser(): Promise<void> {
    const session = this.auth;
    try {
      const user = await Http.get<Record<string, Object>>(API.USER_INFO);
      if (session !== this.auth || !session.loggedIn) {
        return;
      }
      this.auth.user = User.fromJson(user);
      if (!this.auth.user.isActive && user['is_active'] !== undefined) {
        await this.expire();
        return;
      }
      AppStorage.setOrCreate('superuser', this.auth.user.isSuperuser);
      await this.checkAdminAccess();
    } catch (e) {
      if (session === this.auth) Logger.warn("获取用户信息失败");
    }
  }

  async checkAdminAccess(): Promise<boolean> {
    const session = this.auth;
    if (!session.loggedIn || !session.user || !session.user.isActive) {
      AppStorage.setOrCreate('adminAccess', false);
      AppStorage.setOrCreate('adminAccessError', '登录已失效，请重新登录');
      AppStorage.setOrCreate('authLicenseMessage', '登录后查看授权状态');
      AppStorage.setOrCreate('authLicenseState', 'unknown');
      return false;
    }
    let info: Object | null = null;
    let failure = '';
    try {
      info = await Http.get<Object>(API.AUTH_INFO);
    } catch (error) {
      failure = error instanceof HttpError ? error.detail : '无法连接授权服务，请重试';
    }
    if (session !== this.auth || !session.loggedIn || !session.user) return false;
    const status = new AuthInfoStatus(info, failure);
    AppStorage.setOrCreate('authLicenseMessage', status.message);
    AppStorage.setOrCreate('authLicenseState', status.state);
    const superuser = session.user.isSuperuser;
    AppStorage.setOrCreate('superuser', superuser);
    if (!superuser) {
      AppStorage.setOrCreate('adminAccess', false);
      AppStorage.setOrCreate('adminAccessError', '当前账号无授权管理权限');
      return false;
    }
    let allowed = false;
    let reason = '';
    if (status.state === 'error') reason = status.message;
    else if (status.state === 'expired') reason = '授权已过期，无法进入授权管理';
    else if (!canOpenAdminUsers(info)) reason = '授权管理仅限授权邮箱 ngfchl@126.com';
    else {
      allowed = true;
      reason = '';
    }
    AppStorage.setOrCreate('adminAccess', allowed);
    AppStorage.setOrCreate('adminAccessError', reason);
    return allowed;
  }

  /** 退出登录并清理本地状态 */
  async logout(): Promise<void> {
    PreloadService.clear();
    Logger.clear();
    this.sessionRevision++;
    this.auth = new AuthState();
    Http.beginSession('');
    NoticeDelivery.clear().catch(() => {});
    AppStorage.setOrCreate('noticeTapAccount', '');
    Prefs.clearScope();
    this.unreadNoticeCount = 0;
    AppStorage.setOrCreate('noticeUnread', 0);
    AppStorage.setOrCreate('openTaskResult', '');
    AppStorage.setOrCreate('shellDrawerOpen', false);
    AppStorage.setOrCreate('privacyMode', false);
    AppStorage.setOrCreate('superuser', false);
    AppStorage.setOrCreate('adminAccess', false);
    AppStorage.setOrCreate('adminAccessError', '');
    AppStorage.setOrCreate('authLicenseMessage', '');
    AppStorage.setOrCreate('authLicenseState', 'unknown');
    AppStorage.setOrCreate('shellTab', 2);
    AppStorage.setOrCreate('rssEnabled', false);
    AppStorage.setOrCreate('aiEnabled', false);
    AppStorage.setOrCreate('tmdbEnabled', false);
    AppStorage.setOrCreate('doubanEnabled', false);
    AppStorage.setOrCreate('refreshMinutes', 10);
    AppStorage.setOrCreate('credentialWarning', '');
    AppStorage.setOrCreate('forceLoginState', true);
    await this.queueAuthWrite(async () => {
      await Prefs.removeGlobal(StorageKeys.authState);
      await this.clearLegacyTokens();
      try {
        await SecureStorage.remove(this.accessAlias);
        await SecureStorage.remove(this.refreshAlias);
      } catch {
        AppStorage.setOrCreate('loginMessage', '已退出，系统凭据清理未完成');
      }
    });
  }

  private async saveAuth(): Promise<void> {
    const session = this.auth;
    const server = AppConfig.baseUrl;
    const access = session.accessToken;
    const refresh = session.refreshToken;
    const username = session.user?.username ?? '';
    if (!session.loggedIn || !username) return;
    await this.queueAuthWrite(async () => {
      if (session !== this.auth) return;
      try {
        await Prefs.removeGlobal(StorageKeys.authState);
        await this.clearLegacyTokens();
        await SecureStorage.write(this.accessAlias, access);
        if (refresh) await SecureStorage.write(this.refreshAlias, refresh);
        else await SecureStorage.remove(this.refreshAlias);
        if (session !== this.auth) return;
        await Prefs.setGlobalJson(StorageKeys.authState, {
          'server': server, 'username': username, 'loggedIn': true
        } as Record<string, Object>);
        AppStorage.setOrCreate('credentialWarning', '');
      } catch (error) {
        AppStorage.setOrCreate('credentialWarning', '系统凭据库不可用，下次启动需重新登录');
        Logger.warn('安全凭据保存失败 ' + String(error));
      }
    });
  }

  private async addLoginHistory(server: string, username: string, password: string): Promise<void> {
    const entry = new LoginHistoryEntry();
    entry.server = server;
    entry.username = username;
    entry.timestamp = Date.now();
    const existing = this.loginHistory.find(item => item.server === server && item.username === username);
    entry.alias = existing?.alias || SecureStorage.newHistoryAlias();
    try {
      await SecureStorage.write(entry.alias, password);
    } catch (error) {
      entry.alias = '';
      AppStorage.setOrCreate('credentialWarning', '历史账号需要手动输入密码');
      Logger.warn('历史密码保存失败 ' + String(error));
    }
    const updated = [entry].concat(this.loginHistory.filter(item => item !== existing));
    this.loginHistory = updated.slice(0, 20);
    await this.saveHistory();
    for (const old of updated.slice(20)) {
      if (old.alias) await SecureStorage.remove(old.alias).catch(() => {});
    }
  }

  private async saveHistory(): Promise<void> {
    await Prefs.setGlobalJson(StorageKeys.loginHistory,
      { 'list': this.loginHistory.map(e => e.toJson()) } as Record<string, Object>);
  }

  async historyPassword(entry: LoginHistoryEntry): Promise<string> {
    if (!entry.alias) return '';
    return SecureStorage.read(entry.alias);
  }

  async forgetHistory(entry: LoginHistoryEntry): Promise<void> {
    if (entry.alias) await SecureStorage.remove(entry.alias);
    this.loginHistory = this.loginHistory.filter(item => item.server !== entry.server || item.username !== entry.username);
    await this.saveHistory();
  }

  async loadLoginHistory(): Promise<void> {
    const raw = await Prefs.getGlobalJson<Record<string, Object>>(StorageKeys.loginHistory);
    const list = raw?.['list'] as Array<Record<string, Object>> | undefined;
    this.loginHistory = [];
    if (!Array.isArray(list)) return;
    let migrate = false;
    for (const item of list) {
      const entry = LoginHistoryEntry.fromJson(item);
      if (Object.keys(item).includes('password')) migrate = true;
      if (!entry.server || !entry.username || this.loginHistory.some(e =>
        e.server === entry.server && e.username === entry.username)) continue;
      if (Object.keys(item).includes('password') && String(item['password'] ?? '')) {
        try {
          entry.alias = SecureStorage.newHistoryAlias();
          await SecureStorage.write(entry.alias, String(item['password']));
        } catch {
          entry.alias = '';
          AppStorage.setOrCreate('credentialWarning', '旧版密码迁移失败，请重新输入');
        }
      }
      this.loginHistory.push(entry);
    }
    if (migrate) await this.saveHistory();
  }

  private async loadFeatures(): Promise<void> {
    const session = this.auth;
    const privacy = await Prefs.getString('privacy_mode') === 'true';
    const raw = await Prefs.getJson<Record<string, Object>>('feature_toggles');
    const media = await Prefs.getJson<Record<string, Object>>('media_info_settings');
    const minutes = Number(await Prefs.getString('app_auto_refresh_interval_minutes'));
    if (session !== this.auth) return;
    AppStorage.setOrCreate('privacyMode', privacy);
    AppStorage.setOrCreate('rssEnabled', raw?.['rss_enabled'] === true);
    AppStorage.setOrCreate('aiEnabled', raw?.['ai_enabled'] === true);
    AppStorage.setOrCreate('tmdbEnabled', media?.['tmdb_enabled'] === true);
    AppStorage.setOrCreate('doubanEnabled', media?.['douban_enabled'] === true);
    AppStorage.setOrCreate('refreshMinutes', Number.isInteger(minutes) && minutes >= 1 && minutes <= 1440 ? minutes : 10);
  }

  async saveMedia(tmdb: boolean, douban: boolean): Promise<void> {
    const session = this.auth;
    await Prefs.setJson('media_info_settings', { 'tmdb_enabled': tmdb, 'douban_enabled': douban } as Record<string, Object>);
    if (session !== this.auth) return;
    AppStorage.setOrCreate('tmdbEnabled', tmdb);
    AppStorage.setOrCreate('doubanEnabled', douban);
  }

  async saveRefresh(minutes: number): Promise<void> {
    const session = this.auth;
    await Prefs.setString('app_auto_refresh_interval_minutes', String(minutes));
    if (session === this.auth) AppStorage.setOrCreate('refreshMinutes', minutes);
  }

  async saveFeatures(rss: boolean, ai: boolean): Promise<void> {
    const session = this.auth;
    await Prefs.setJson('feature_toggles', { 'rss_enabled': rss, 'ai_enabled': ai } as Record<string, Object>);
    if (session !== this.auth) return;
    AppStorage.setOrCreate('rssEnabled', rss);
    AppStorage.setOrCreate('aiEnabled', ai);
  }

  getSystemDark(): boolean {
    return this.systemDark;
  }

  private applyThemeColorMode(): void {
    const context = this.themeContext;
    if (!context) return;
    const constants = ConfigurationConstant.ColorMode;
    const mode = this.theme.mode === 'system' ? constants.COLOR_MODE_NOT_SET :
      (this.theme.mode === 'dark' ? constants.COLOR_MODE_DARK : constants.COLOR_MODE_LIGHT);
    this.theme.dark = resolveDark(this.theme.mode, this.systemDark);
    try {
      context.getApplicationContext().setColorMode(mode);
    } catch {
      Logger.warn('应用深浅色模式同步失败');
    }
  }

  async refreshSystemTheme(): Promise<void> {
    try {
      const native = await CrossPlatform.systemTheme();
      if (native === 'dark' || native === 'light') this.updateSystemTheme(native === 'dark');
    } catch {}
  }

  onThemeConfigurationChanged(colorMode: ConfigurationConstant.ColorMode | undefined): void {
    if (CrossPlatform.hasNativeBridge()) {
      this.refreshSystemTheme();
      return;
    }
    if (this.theme.mode !== 'system' || colorMode === undefined ||
      colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET) return;
    this.updateSystemTheme(colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
  }

  private updateSystemTheme(dark: boolean): void {
    this.systemDark = dark;
    AppStorage.setOrCreate('systemDark', dark);
    if (this.theme.mode !== 'system' || this.theme.dark === dark) return;
    this.theme.dark = dark;
    AppStorage.setOrCreate('themeRevision', Date.now());
  }

  async setTheme(theme: ThemeState): Promise<void> {
    await this.refreshSystemTheme();
    await theme.save();
    this.theme = theme;
    this.applyThemeColorMode();
    AppStorage.setOrCreate('themeRevision', Date.now());
  }
}

/** 登录历史条目（含可观察字段） */
@ObservedV2
export class LoginHistoryEntry {
  @Trace server: string = '';
  @Trace username: string = '';
  @Trace alias: string = '';
  @Trace timestamp: number = 0;

  static fromJson(json: Record<string, Object>): LoginHistoryEntry {
    const e = new LoginHistoryEntry();
    e.server = String(json['server'] ?? '');
    e.username = String(json['username'] ?? '');
    const alias = String(json['alias'] ?? '');
    e.alias = /^history:[a-f\d-]{36}$/i.test(alias) ? alias : '';
    e.timestamp = Number(json['timestamp'] ?? 0);
    return e;
  }

  toJson(): Record<string, Object> {
    return {
      'server': this.server,
      'username': this.username,
      'alias': this.alias,
      'timestamp': this.timestamp
    };
  }
}
