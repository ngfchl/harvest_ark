import { API } from '../common/Api';

type JsonMap = Record<string, Object>;

export enum ImportKind {
  Ptpp, Ptd, Backup, Sqlite, Toml
}

export const IMPORT_NAMES: string[] = ['PTPP 站点', 'PT-depiler 站点', '完整备份', '旧版数据库', '站点配置'];
export const IMPORT_PATHS: string[] = [API.COOKIE_PTPP, API.COOKIE_PTD, API.SETUP_BACKUP, API.SETUP_SQLITE, API.IMPORT_TOML];
export const IMPORT_SUFFIXES: string[] = ['.zip', '.ptd,.json,.zip', '.zip', '.sqlite3', '.toml'];

export function validateImport(kind: ImportKind, name: string, size: number, header: Uint8Array): void {
  const suffix = name.substring(name.lastIndexOf('.')).toLowerCase();
  if (!IMPORT_SUFFIXES[kind].split(',').includes(suffix) || /[\x00-\x1f"\\/]/.test(name) || name.length <= suffix.length) {
    throw new Error('请选择有效的 ' + IMPORT_SUFFIXES[kind] + ' 文件');
  }
  if (size <= 0 || !header.length) throw new Error('所选文件为空');
  if (size > 256 * 1024 * 1024) throw new Error('单个文件不能超过 256 MiB');
  if (kind === ImportKind.Sqlite) {
    const magic = 'SQLite format 3\x00';
    if (size < 100 || !magic.split('').every((ch, i) => header[i] === ch.charCodeAt(0))) {
      throw new Error('文件不是有效的 SQLite 3 数据库');
    }
  } else if (kind === ImportKind.Toml) {
    if (header.includes(0)) throw new Error('TOML 应为文本文件');
  } else {
    const zip = size >= 22 && header[0] === 80 && header[1] === 75 && header[2] === 3 && header[3] === 4;
    if (kind === ImportKind.Ptd && suffix !== '.zip') {
      let i = header[0] === 239 && header[1] === 187 && header[2] === 191 ? 3 : 0;
      while ([9, 10, 13, 32].includes(header[i])) i++;
      if (header[i] === 123 || header[i] === 91 || (suffix === '.ptd' && zip)) return;
      throw new Error('请选择 PT-depiler 的 JSON 或 ZIP 备份');
    }
    if (!zip) throw new Error('请检查 ZIP 文件格式');
  }
}

export class ImportResult {
  message: string = '';
  taskId: string = '';
  successes: number = 0;
  failed: string[] = [];

  constructor(kind: ImportKind, message: string, data: Object | null) {
    this.message = message || '请求已提交';
    if (kind === ImportKind.Toml) {
      if (!Array.isArray(data)) throw new Error('无法确认导入结果，请刷新站点配置');
      for (const row of data as JsonMap[]) {
        if (row['succeed'] === true) this.successes++;
        else this.failed.push(String(row['name'] ?? '') + ' · ' + String(row['msg'] ?? '未导入'));
      }
      this.message = '已导入 ' + this.successes + ' 个配置，未导入 ' + this.failed.length + ' 个';
    } else if (data && typeof data === 'object') {
      const row = data as JsonMap;
      const task = row['task'] as JsonMap | undefined;
      this.taskId = String(task?.['task_id'] ?? row['task_id'] ?? '');
    }
  }
}
