/** Go Harvest 后端 API 端点，对应 core/http/api.dart（节选主要端点） */
export class API {
  // Token
  static readonly TOKEN_PAIR = '/api/token/pair';
  static readonly TOKEN_REFRESH = '/api/token/refresh';
  static readonly TOKEN_VERIFY = '/api/token/verify';

  static readonly SETUP_STATUS = '/api/setup/status';
  static readonly SETUP_DATABASE = '/api/setup/database';
  static readonly SETUP_INIT = '/api/setup/init';
  static readonly SETUP_IMPORT = '/api/setup/import';
  static readonly SETUP_SQLITE = '/api/setup/sqlite';
  static readonly SETUP_BACKUP = '/api/setup/backup';

  // 登录与用户
  static readonly LOGIN_URL = '/api/auth/login';
  static readonly USER_INFO = '/api/auth/userinfo';
  static readonly AUTH_INFO = '/api/auth/auth_info';
  static readonly AUTH_USER = '/api/auth/user';
  static readonly ADMIN_USER = '/api/auth/admin/users';
  static readonly ADMIN_SEND_TOKEN = '/api/auth/admin/send';
  static readonly ADMIN_RESET_TOKEN = '/api/auth/admin/reset/token';
  static readonly ADMIN_RESET_INVITE = '/api/auth/admin/reset/invite/';
  static readonly UPDATE_LOG = '/api/auth/update/log';
  static readonly UPDATE_SITES = '/api/auth/update/sites';
  static readonly DOCKER_UPDATE = '/api/option/update/';
  static readonly SERVER_STATUS = '/api/auth/server/status';
  static readonly SERVER_RESTART = '/api/auth/server/restart';

  // 仪表盘
  static readonly MYSITE_INFO_ALL = '/api/mysite/info';
  static readonly MYSITE_SIGN_ALL = '/api/mysite/sign';
  static readonly DASHBOARD_DATA = '/api/mysite/dashboard';
  static readonly MYSITE_STATUS_TODAY = '/api/mysite/status/today';
  static readonly MYSITE_STATUS_CHART_V2 = '/api/mysite/status/chart/v2';

  // 站点
  static readonly IMPORT_TOML = '/api/mysite/import/toml';
  static readonly WEBSITE_LIST = '/api/mysite/website';
  static readonly WEBSITE_TO_ADD = '/api/mysite/website/add';
  static readonly MYSITE_LIST = '/api/mysite/mysite';
  static readonly CLEAR_CACHE = '/api/mysite/cache/clear';
  static readonly WEBSITE_SEARCH = '/api/mysite/search';
  static readonly SEARCH_HISTORY = '/api/mysite/search_history';

  static siteInfo(id: number): string {
    return `/api/mysite/info/${id}`;
  }

  static siteSignIn(id: number): string {
    return `/api/mysite/sign/${id}`;
  }

  static siteRepeat(id: number): string {
    return `/api/mysite/repeat/${id}`;
  }

  // 下载器
  static readonly DOWNLOADER_LIST = '/api/option/downloaders';
  static readonly DOWNLOADER_PATHS = '/api/option/paths';
  static readonly DOWNLOADER_TORRENT_TRACKERS = '/api/option/downloaders/trackers';
  static readonly DOWNLOADER_TORRENT_DETAIL = '/api/option/downloaders/torrent/detail';
  static readonly DOWNLOADER_TORRENTS_WS = '/api/ws/downloader';
  static readonly DOWNLOADER_STATUS_WS = '/api/ws/downloader/speed';
  static readonly DOWNLOADER_MAIN = '/api/option/downloaders/main/';
  static readonly DOWNLOADER_CONTROL = '/api/option/downloaders/control/';
  static readonly DOWNLOADER_REAPEAT = '/api/option/repeat';
  static readonly DOWNLOADER_REPLACE_TRACKERS = '/api/option/downloaders/trackers/replace/';
  static readonly DOWNLOADER_REPLACE_DOMAIN = '/api/option/downloaders/trackers/replace-domain';
  static readonly DOWNLOADER_TOGGLE_LIMIT = '/api/option/downloaders/toggle_speed_limit/';
  static readonly MYSITE_SIGNIN = '/api/mysite/sign/';
  static readonly MYSITE_REPEAT = '/api/mysite/repeat/';
  static readonly PUSH_TORRENT_URL = '/api/option/push_torrent';
  static readonly DOWNLOADER_TAGS = '/api/option/downloaders/tags';
  static readonly DOWNLOADER_CATEGORY = '/api/option/downloaders/category';

  static downloaderMain(id: string): string {
    return `/api/option/downloaders/main/${id}`;
  }

  static downloaderTest(id: string): string {
    return `/api/option/downloaders/test/${id}`;
  }

  static downloaderControl(id: string): string {
    return `/api/option/downloaders/control/${id}`;
  }

  static downloaderPreferences(id: string): string {
    return `/api/option/downloaders/preferences/${id}`;
  }

  // 任务
  static readonly TASK_LIST = '/api/option/tasks';
  static readonly TASK_OPERATE = '/api/option/schedule';
  static readonly TASK_EXEC_URL = '/api/option/exec';
  static readonly CRONTAB_LIST = '/api/option/crontabs';
  static readonly TASK_RESULTS_BASE = '/api/option/task-results';

  static taskExec(id: number): string {
    return `${API.TASK_EXEC_URL}?task_id=${id}`;
  }

  static taskResults(): string {
    return `${API.TASK_RESULTS_BASE}/`;
  }

  static taskResultDetail(taskId: string): string {
    return `${API.TASK_RESULTS_BASE}/${encodeURIComponent(taskId)}`;
  }

  // 设置中心
  static readonly OPTION_OPERATE = '/api/option/options';
  static readonly WECHAT_QR = '/api/option/wechatbot/qrcode';
  static readonly NOTIFY_TEST = '/api/option/test';
  static readonly SYSTEM_CONFIG = '/api/auth/config';
  static readonly SPEED_TEST = '/api/option/speedtest';
  static readonly COOKIE_CLOUD = '/api/mysite/cookie/cloud';
  static readonly COOKIE_PTPP = '/api/mysite/cookie/ptpp';
  static readonly COOKIE_PTD = '/api/mysite/cookie/ptd';
  static readonly TELEGRAM_WEBHOOK = '/api/option/tg/webhook';
  static readonly BULK_UPGRADE = '/api/mysite/bulk/upgrade';
  static readonly SERVER_LOGS = '/api/auth/logs';
  static readonly SERVER_LOG_STREAM = '/api/auth/logs/stream';
  static readonly SYSTEM_LOGGING = '/api/logging';

  // 消息记录
  static readonly NOTICE_HISTORY = '/api/option/notice';
  static readonly NOTICE_READ_ALL = '/api/option/notice/read';

  static noticeDetail(id: number): string {
    return `${API.NOTICE_HISTORY}/${id}`;
  }

  static noticeRead(id: number): string {
    return `${API.NOTICE_HISTORY}/${id}/read`;
  }

  // 豆瓣
  static readonly DOUBAN_TOP250 = '/api/option/douban/top250';
  static readonly DOUBAN_HOT = '/api/option/douban/hot';
  static readonly DOUBAN_NOW_PLAYING = '/api/option/douban/now_playing';
  static readonly DOUBAN_RANK = '/api/option/douban/rank';
  static readonly DOUBAN_SEARCH = '/api/option/douban/search';
  static readonly TMDB_SEASON = '/api/tmdb/season';
  static readonly TMDB_EPISODE = '/api/tmdb/episode';
  static readonly DOUBAN_CELEBRITY = '/api/option/douban/celebrity';
  static readonly DOUBAN_SUBJECT = '/api/option/douban/subject';

  // TMDB
  static readonly TMDB_SEARCH = '/api/tmdb/search';
  static readonly TMDB_POPULAR_MOVIES = '/api/tmdb/popular/movies';
  static readonly TMDB_POPULAR_TVS = '/api/tmdb/popular/tvs';
  static readonly TMDB_PLAYING_MOVIES = '/api/tmdb/playing/movies';
  static readonly TMDB_UPCOMING_MOVIES = '/api/tmdb/upcoming/movies';
  static readonly TMDB_TOP_MOVIES = '/api/tmdb/top_rated/movies';
  static readonly TMDB_TOP_TVS = '/api/tmdb/top_rated/tvs';
  static readonly TMDB_ON_THE_AIR = '/api/tmdb/on_the_air/tvs';
  static readonly TMDB_AIRING_TODAY = '/api/tmdb/airing_today/tvs';
  static readonly TMDB_MOVIE = '/api/tmdb/movie';
  static readonly TMDB_TV = '/api/tmdb/tv';
  static readonly TMDB_EXTERNAL_IDS = '/api/tmdb/external_ids';
  static readonly TMDB_PERSON = '/api/tmdb/person';

  // AI 管理
  static readonly AI_PROVIDERS = '/api/ai/providers';
  static readonly AI_CHAT = '/api/ai/assistant/chat';
  static readonly AI_HISTORY = '/api/ai/assistant/history';
  static readonly AI_DIAGNOSTICS = '/api/ai/diagnostics/run';
  static readonly AI_USAGE = '/api/ai/usage';
  static readonly AI_SITES = '/api/ai/search_sites';

  // 订阅（RSS）
  static readonly SUB_RSS = '/api/option/rss';
  static readonly QB_RSS = '/api/option/downloaders/rss';
}
