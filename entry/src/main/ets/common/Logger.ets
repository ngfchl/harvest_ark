import { LogIdentity } from '../model/LogStream';
import { redactLog } from '../model/Redaction';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0000;
const TAG = 'Harvest';

/** 轻量日志封装，对应 core/utils/logging/logger.dart */
export class LogLine extends LogIdentity {
  level: string;

  constructor(id: number, level: string, text: string, sequence: number = 0) {
    super();
    this.id = id;
    this.sequence = sequence;
    this.level = level.toUpperCase();
    this.text = redactLog(text);
  }

  static fromJson(row: Record<string, Object>): LogLine {
    const time = String(row['timestamp'] ?? row['logged_at'] ?? '');
    const level = String(row['level'] ?? '');
    const message = String(row['message'] ?? '');
    return new LogLine(Number(row['id'] ?? 0), level,
      String(row['display'] || row['raw'] || [time, level, message].filter(v => !!v).join(' | ')),
      Number(row['sequence'] ?? 0));
  }
}

export class Logger {
  private static buffer: LogLine[] = [];
  private static counter: number = 0;

  static entries(): LogLine[] {
    return Logger.buffer.slice().reverse();
  }

  static clear(): void {
    Logger.buffer = [];
  }

  private static append(level: string, msg: string): void {
    const text = `${new Date().toLocaleTimeString()} | ${level} | ${msg}`;
    Logger.buffer.push(new LogLine(++Logger.counter, level, text));
    if (Logger.buffer.length > 500) Logger.buffer.shift();
  }

  static debug(msg: string): void {
    Logger.append('DEBUG', msg);
    hilog.debug(DOMAIN, TAG, '%{public}s', redactLog(msg));
  }

  static info(msg: string): void {
    Logger.append('INFO', msg);
    hilog.info(DOMAIN, TAG, '%{public}s', redactLog(msg));
  }

  static warn(msg: string): void {
    Logger.append('WARN', msg);
    hilog.warn(DOMAIN, TAG, '%{public}s', redactLog(msg));
  }

  static error(msg: string): void {
    Logger.append('ERROR', msg);
    hilog.error(DOMAIN, TAG, '%{public}s', redactLog(msg));
  }
}
