import { BusinessError } from '@kit.BasicServicesKit';
import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { AppConfig } from './AppConfig';
import { API } from './Api';
import { Logger } from './Logger';

/** HTTP 错误，对应 core/http/http_error.dart */
export class HttpError extends Error {
  statusCode: number;
  detail: string;

  constructor(statusCode: number, detail: string) {
    super(detail);
    this.statusCode = statusCode;
    this.detail = detail;
  }
}

type ParamMap = Record<string, string>;

export class HttpLineStream {
  private client: http.HttpRequest | null = null;
  private finish: (() => void) | null = null;
  private abort: (() => void) | null = null;
  cancelled: boolean = false;

  cancel(): void {
    this.cancelled = true;
    this.abort?.();
    this.release();
  }

  private release(): void {
    this.abort = null;
    this.finish?.();
    this.finish = null;
    this.client?.destroy();
    this.client = null;
  }

  async read(url: string, header: ParamMap, body: string | undefined, onLine: (line: string) => void): Promise<number> {
    if (this.cancelled) return 0;
    const client = http.createHttp();
    this.client = client;
    const decoder = util.TextDecoder.create('utf-8');
    let pending = '';
    const ended = new Promise<void>((resolve) => {
      this.finish = resolve;
    });
    // 首个响应头之前停止时，不能依赖被 destroy 的请求再回调。
    const aborted = new Promise<number>((resolve) => {
      this.abort = () => resolve(0);
    });
    try {
      client.on('dataReceive', (chunk: ArrayBuffer) => {
        if (this.client !== client) {
          return;
        }
        pending += decoder.decodeToString(new Uint8Array(chunk), { stream: true });
        const lines = pending.split('\n');
        pending = lines.pop() ?? '';
        for (const line of lines) {
          if (!this.cancelled) {
            onLine(line.trim());
          }
        }
      });
      client.on('dataEnd', () => {
        if (this.client === client) {
          this.finish?.();
        }
      });
      const response = client.requestInStream(url, {
        method: body === undefined ? http.RequestMethod.GET : http.RequestMethod.POST,
        header: header,
        extraData: body,
        usingCache: false,
        connectTimeout: 15000,
        readTimeout: 90000
      });
      const status = await Promise.race([response, aborted]);
      if (status >= 200 && status < 300) {
        await ended;
        if (!this.cancelled && pending.trim()) {
          onLine(pending.trim());
        }
      }
      return status;
    } finally {
      this.release();
    }
  }
}

/** 后端统一响应包装格式 */
export class ApiResponse {
  code: number = -1;
  msg: string = '';
  data: Object | null = null;
}

/**
 * 基于 @ohos.net.http 的请求封装，对应 core/http/dio_client.dart：
 * - 统一拼接 baseUrl
 * - 自动附带 Authorization: Bearer <accessToken>
 * - 401 时回调触发 token 刷新
 * - 自动解包 {code, msg, data} 响应格式
 */
export class Http {
  private static accessToken: string = '';
  private static onUnauthorized: (() => Promise<boolean>) | null = null;
  private static session: number = 0;
  private static streams: Set<HttpLineStream> = new Set();
  private static expired: (() => Promise<void>) | null = null;
  private static cleanups: Set<() => void> = new Set();

  static addSessionCleanup(cleanup: () => void): void {
    Http.cleanups.add(cleanup);
  }

  static removeSessionCleanup(cleanup: () => void): void {
    Http.cleanups.delete(cleanup);
  }

  static setExpiredHandler(handler: () => Promise<void>): void {
    Http.expired = handler;
  }

  private static async expire(session: number, token: string): Promise<void> {
    if (session === Http.session && token && Http.accessToken === token) {
      await Http.expired?.();
    }
  }

  static beginSession(token: string): void {
    Http.session++;
    for (const stream of Http.streams) stream.cancel();
    Http.streams.clear();
    const callbacks = Array.from(Http.cleanups);
    Http.cleanups.clear();
    for (const cleanup of callbacks) cleanup();
    Http.refreshing = null;
    Http.accessToken = token;
  }

  private static refreshing: Promise<boolean> | null = null;

  static setToken(token: string): void {
    Http.accessToken = token;
  }

  static setUnauthorizedHandler(handler: () => Promise<boolean>): void {
    Http.onUnauthorized = handler;
  }

  static sessionKey(): string { return String(Http.session); }

  static imageHeaders(): Record<string, string> {
    const result: Record<string, string> = {};
    if (Http.accessToken) result['Authorization'] = 'Bearer ' + Http.accessToken;
    return result;
  }

  private static headers(token: string): ParamMap {
    const headers: ParamMap = { 'Content-Type': 'application/json' };
    if (token) {
      headers['Authorization'] = `Bearer ${token}`;
    }
    return headers;
  }

  private static async refresh(token: string): Promise<boolean> {
    if (!token || !Http.accessToken || !Http.onUnauthorized) {
      return false;
    }
    if (token !== Http.accessToken) {
      return true;
    }
    if (Http.refreshing !== null) {
      return Http.refreshing;
    }
    const task = Http.onUnauthorized();
    Http.refreshing = task;
    try {
      return await task;
    } finally {
      if (Http.refreshing === task) {
        Http.refreshing = null;
      }
    }
  }

  static async postExternal(address: string, data: Record<string, Object>): Promise<Object> {
    const client = http.createHttp();
    try {
      const response = await client.request(address, {
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
        extraData: JSON.stringify(data),
        usingCache: false,
        expectDataType: http.HttpDataType.STRING,
        maxLimit: 1024 * 1024,
        connectTimeout: 15000,
        readTimeout: 30000
      });
      const body = typeof response.result === 'string' ? response.result : '';
      let parsed: Object = body;
      if (body) {
        try {
          parsed = JSON.parse(body) as Object;
        } catch {
          parsed = body;
        }
      }
      if (response.responseCode < 200 || response.responseCode >= 300) {
        const detail = typeof parsed === 'string' && parsed ? parsed.slice(0, 200) : '站点返回 HTTP ' + response.responseCode;
        throw new HttpError(response.responseCode, detail);
      }
      return parsed;
    } catch (error) {
      if (error instanceof HttpError) throw error;
      throw new HttpError(-1, '无法连接站点，请检查网络和站点地址');
    } finally {
      client.destroy();
    }
  }

  static async postStream(path: string, data: object, stream: HttpLineStream,
    onLine: (line: string) => void): Promise<void> {
    return Http.streamRequest(path, JSON.stringify(data), stream, onLine);
  }

  static async getStream(path: string, stream: HttpLineStream, onLine: (line: string) => void): Promise<void> {
    return Http.streamRequest(path, undefined, stream, onLine);
  }

  private static async streamRequest(path: string, body: string | undefined, stream: HttpLineStream,
    onLine: (line: string) => void): Promise<void> {
    const url = AppConfig.apiUrl(path);
    const session = Http.session;
    Http.streams.add(stream);
    try {
      for (let attempt = 0; attempt < 2 && !stream.cancelled; attempt++) {
        const token = Http.accessToken;
        const headers = Http.headers(token);
        headers['Accept'] = 'text/event-stream';
        headers['Accept-Encoding'] = 'identity';
        headers['Cache-Control'] = 'no-cache';
        let receivedEvent = false;
        const status = await stream.read(url, headers, body, (line: string) => {
          if (session === Http.session) {
            if (line.startsWith('event:') || line.startsWith('data:')) receivedEvent = true;
            onLine(line);
          }
        });
        if (session !== Http.session) {
          stream.cancel();
          return;
        }
        if (stream.cancelled || (status >= 200 && status < 300)) {
          return;
        }
        if (body !== undefined && receivedEvent) {
          throw new HttpError(status, '流式响应中断，服务端可能已经执行，请先检查历史记录');
        }
        if (status === 401 && attempt === 1) await Http.expire(session, token);
        if (status !== 401 || attempt !== 0 || !await Http.refresh(token) || session !== Http.session) {
          throw new HttpError(status, `流式请求失败 (${status})`);
        }
      }
    } finally {
      Http.streams.delete(stream);
    }
  }

  /** 解包后端响应：若为 {code, msg, data} 格式则提取 data，否则原样返回 */
  private static unwrap<T>(body: string): T {
    if (body.length === 0) {
      return undefined as T;
    }
    const parsed = JSON.parse(body) as Object;
    // 检测是否为包装格式（含 code 字段且为数字）
    if (parsed !== null && typeof parsed === 'object' && !Array.isArray(parsed)) {
      const record = parsed as Record<string, Object>;
      if (typeof record['code'] === 'number' || typeof record['succeed'] === 'boolean') {
        const code = Number(record['code'] ?? 0);
        if (code !== 0 || record['succeed'] === false) {
          const msg = Http.errorMessage(record, '请求失败');
          throw new HttpError(code, msg);
        }
        // code === 0，提取 data 字段
        const data = record['data'];
        return (data === null || data === undefined ? undefined : data) as T;
      }
    }
    return parsed as T;
  }

  private static errorMessage(body: Record<string, Object>, fallback: string): string {
    for (const key of ['msg', 'message', 'detail', 'error']) {
      const value = body[key];
      if (typeof value === 'string' && value.trim()) {
        return value.trim().slice(0, 300);
      }
    }
    return fallback;
  }

  // 文件传输保留 multipart 响应的 msg（异步任务编号）或直接返回 ZIP 字节。
  static async transfer(path: string, parts?: http.MultiFormData[]): Promise<ApiResponse> {
    const session = Http.session;
    const url = AppConfig.apiUrl(path);
    for (let attempt = 0; attempt < 2; attempt++) {
      const client = http.createHttp();
      try {
        const token = Http.accessToken;
        const headers = Http.headers(token);
        headers['Content-Type'] = parts ? 'multipart/form-data' : 'application/octet-stream';
        const options: http.HttpRequestOptions = {
          method: parts ? http.RequestMethod.POST : http.RequestMethod.GET,
          header: headers, usingCache: false,
          expectDataType: http.HttpDataType.ARRAY_BUFFER, maxLimit: 100 * 1024 * 1024,
          connectTimeout: 15000, readTimeout: 180000
        };
        if (parts) options.multiFormDataList = parts;
        const response = await client.request(url, options);
        if (session !== Http.session) throw new HttpError(-1, '账号已切换');
        const status = response.responseCode;
        if (status === 401 && attempt === 0 && await Http.refresh(token) && session === Http.session) continue;
        if (status === 401 && attempt === 1) await Http.expire(session, token);
        if (session !== Http.session) throw new HttpError(-1, '账号已切换');
        const ok = status >= 200 && status < 300;
        const bytes = new Uint8Array(response.result as ArrayBuffer);
        const result = new ApiResponse();
        if (!parts && ok && bytes.length >= 22 && bytes[0] === 80 && bytes[1] === 75 &&
          bytes[2] === 3 && bytes[3] === 4) {
          result.code = 0;
          result.data = response.result;
          return result;
        }
        if (!bytes.length || bytes.length > 1024 * 1024) throw new HttpError(status, '文件响应为空或格式错误');
        const body = util.TextDecoder.create('utf-8').decodeToString(bytes);
        const record = JSON.parse(body) as Record<string, Object>;
        if (!ok || !record || (record['code'] !== undefined ? record['code'] !== 0 : record['succeed'] !== true) || record['succeed'] === false) {
          throw new HttpError(status, record ? Http.errorMessage(record, '文件传输失败') : '无效响应');
        }
        if (!parts) throw new HttpError(status, '服务器未返回有效的 ZIP 备份');
        result.code = 0;
        result.msg = String(record['msg'] ?? '');
        result.data = record['data'] ?? null;
        return result;
      } catch (e) {
        if (e instanceof HttpError) throw e;
        throw new HttpError(-1, parts ? '上传中断，请先核对服务端记录再重试' : '导出失败，请检查网络及备份大小');
      } finally {
        client.destroy();
      }
    }
    throw new HttpError(401, '请重新登录');
  }

  private static async request<T>(method: http.RequestMethod, path: string,
    data?: object | null, query?: ParamMap, retried = false): Promise<T> {
    const client = http.createHttp();
    try {
      let url = AppConfig.apiUrl(path);
      if (query) {
        const qs = Object.keys(query)
          .map(k => `${encodeURIComponent(k)}=${encodeURIComponent(query[k])}`)
          .join('&');
        if (qs.length > 0) {
          url += (url.includes('?') ? '&' : '?') + qs;
        }
      }
      const session = Http.session;
      const anonymous = path === API.TOKEN_PAIR || path === API.TOKEN_REFRESH || path.startsWith('/api/setup/') &&
        [API.SETUP_STATUS, API.SETUP_INIT, API.SETUP_DATABASE].includes(path);
      const token = anonymous ? '' : Http.accessToken;
      const resp = await client.request(url, {
        method: method,
        header: Http.headers(token),
        extraData: data === null || data === undefined ? undefined : JSON.stringify(data),
        connectTimeout: 15000,
        usingCache: false,
        expectDataType: http.HttpDataType.STRING,
        // 下载器全量列表和分文件明细可能远超系统默认的 5 MiB。
        maxLimit: path.startsWith(API.DOWNLOADER_MAIN) || path.startsWith(API.DOWNLOADER_TORRENT_DETAIL) ||
          path.startsWith(API.QB_RSS + '/') ?
          64 * 1024 * 1024 : 5 * 1024 * 1024,
        // 单站抓取和签到在后端同步执行，后端允许最长 10 分钟。
        readTimeout: path.startsWith('/api/mysite/info/') || path.startsWith('/api/mysite/sign/') ? 610000 :
          path.startsWith('/api/ai/') || path.startsWith('/api/setup/') ||
          path.startsWith(API.SUB_RSS) || path.startsWith(API.PUSH_TORRENT_URL + '/') || path === API.DOCKER_UPDATE ? 120000 : 30000,
      });
      if (session !== Http.session) {
        throw new HttpError(-1, '账号已切换');
      }
      if (resp.responseCode === 401 && !retried && path !== API.TOKEN_REFRESH && path !== API.TOKEN_PAIR &&
        await Http.refresh(token) && session === Http.session) {
        return Http.request<T>(method, path, data, query, true);
      }
      if (resp.responseCode === 401 && retried) await Http.expire(session, token);
      if (session !== Http.session) throw new HttpError(-1, '账号已切换');
      if (path !== API.SERVER_LOGS) {
        Logger.debug(`${method} ${path.split('?')[0]} · ${resp.responseCode}`);
      }
      if (resp.responseCode < 200 || resp.responseCode >= 300) {
        let message = `请求失败（${resp.responseCode}）`;
        try {
          message = Http.errorMessage(JSON.parse(resp.result as string) as Record<string, Object>, message);
        } catch {
          // 反向代理可能返回 HTML，不展示原始响应。
        }
        throw new HttpError(resp.responseCode, message);
      }
      const body = resp.result as string;
      if (body.length === 0) {
        return undefined as T;
      }
      return Http.unwrap<T>(body);
    } catch (e) {
      if (e instanceof HttpError) {
        throw e;
      }
      Logger.error(`请求异常 ${path.split('?')[0]} · ${Number((e as BusinessError).code ?? -1)}`);
      throw new HttpError(-1, '无法连接服务器或响应格式异常');
    } finally {
      client.destroy();
    }
  }

  static get<T>(path: string, query?: ParamMap): Promise<T> {
    return Http.request<T>(http.RequestMethod.GET, path, null, query);
  }

  static post<T>(path: string, data?: object | null, query?: ParamMap): Promise<T> {
    return Http.request<T>(http.RequestMethod.POST, path, data ?? null, query);
  }

  static put<T>(path: string, data?: object | null): Promise<T> {
    return Http.request<T>(http.RequestMethod.PUT, path, data ?? null);
  }

  static delete<T>(path: string, data?: object): Promise<T> {
    return Http.request<T>(http.RequestMethod.DELETE, path, data);
  }
}
