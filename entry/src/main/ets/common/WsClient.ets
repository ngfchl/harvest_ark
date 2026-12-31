import { webSocket } from '@kit.NetworkKit';
import { AppConfig } from './AppConfig';
import { AppState } from '../state/AppState';
import { Logger } from './Logger';
import { Http } from './Http';
import { API } from './Api';

type Frame = Record<string, Object>;

export class WsClient {
  private sessionCleanup: () => void = () => this.disconnect();
  private socket: webSocket.WebSocket | null = null;
  private path: string = '';
  private params: Frame = {};
  private connected: boolean = false;
  private lastFrame: number = 0;
  private closed: boolean = true;
  private reconnectTimer: number = -1;
  private onMessage: ((data: Frame) => void) | null = null;
  private onStatus: ((connected: boolean) => void) | null = null;

  connect(path: string, onMessage: (data: Frame) => void, interval: number = 1, downloaderId: number = 0,
    onStatus?: (connected: boolean) => void): void {
    this.disconnect();
    this.closed = false;
    this.lastFrame = Date.now();
    Http.addSessionCleanup(this.sessionCleanup);
    this.path = path;
    this.params = { 'interval': interval };
    if (downloaderId > 0) {
      this.params['downloader_id'] = downloaderId;
    }
    this.onMessage = onMessage;
    this.onStatus = onStatus ?? null;
    this.open();
  }

  private open(): void {
    if (this.closed || this.socket !== null) {
      return;
    }
    const base = AppConfig.baseUrl.replace(/^https:/, 'wss:').replace(/^http:/, 'ws:');
    const token = AppState.I.auth.accessToken;
    const url = `${base}${this.path}${token ? `?token=${encodeURIComponent(token)}` : ''}`;
    try {
      const socket = webSocket.createWebSocket();
      this.socket = socket;
      socket.on('open', (error) => {
        if (socket !== this.socket) {
          return;
        }
        if (error) {
          this.retry();
          return;
        }
        this.connected = true;
        this.lastFrame = Date.now();
        this.onStatus?.(true);
        socket.send(JSON.stringify(this.params), (sendError) => {
          if (socket === this.socket && sendError) {
            this.retry();
          }
        });
      });
      socket.on('message', (error, data) => {
        if (socket !== this.socket || error || typeof data !== 'string') {
          return;
        }
        try {
          const frame = JSON.parse(data) as Frame;
          const payload = frame['data'];
          // 速度流的单台离线消息是 code=-1，data 仍含该下载器的 online=false。
          const offline = this.path === API.DOWNLOADER_STATUS_WS && Number(frame['code']) === -1;
          if ((Number(frame['code']) === 0 || offline) && payload && typeof payload === 'object') {
            this.lastFrame = Date.now();
            this.onMessage?.(payload as Frame);
          }
        } catch {
          Logger.warn('[WS] 无法解析下载器数据');
        }
      });
      socket.on('close', () => {
        if (socket === this.socket) {
          this.socket = null;
          this.retry();
        }
      });
      socket.on('error', () => {
        if (socket === this.socket) {
          this.retry();
        }
      });
      socket.connect(url, (error) => {
        if (socket === this.socket && error) {
          this.retry();
        }
      });
    } catch {
      this.retry();
    }
  }

  private release(): void {
    const socket = this.socket;
    this.socket = null;
    if (socket) {
      try {
        socket.close({ code: 1000, reason: 'client disconnect' }, () => {});
      } catch {
        Logger.warn('[WS] 连接已关闭');
      }
    }
    if (this.connected) {
      this.connected = false;
      this.onStatus?.(false);
    }
  }

  private retry(): void {
    this.release();
    if (this.closed || this.reconnectTimer >= 0) {
      return;
    }
    this.reconnectTimer = setTimeout(() => {
      this.reconnectTimer = -1;
      this.open();
    }, 3000);
  }

  disconnect(): void {
    this.closed = true;
    Http.removeSessionCleanup(this.sessionCleanup);
    if (this.reconnectTimer >= 0) {
      clearTimeout(this.reconnectTimer);
      this.reconnectTimer = -1;
    }
    this.onMessage = null;
    this.onStatus = null;
    this.release();
  }

  reconnectIfSilent(maxAge: number): boolean {
    if (this.closed || !this.connected || Date.now() - this.lastFrame < maxAge) return false;
    Logger.info('[WS] 数据静默超时，重新订阅');
    this.retry();
    return true;
  }

  get isConnected(): boolean {
    return this.connected;
  }
}
