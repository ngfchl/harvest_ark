import { fileIo as fs, picker } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { API } from './Api';
import { Http } from './Http';
import { AppState } from '../state/AppState';
import { IMPORT_PATHS, IMPORT_SUFFIXES, ImportKind, ImportResult, validateImport } from '../model/Transfer';

function multipart(name: string, contentType: string, data: Object, remoteFileName: string = '',
  filePath: string = ''): http.MultiFormData {
  const record: Record<string, Object> = { 'contentType': contentType, 'data': data };
  record['name'] = name;
  if (remoteFileName) record['remoteFileName'] = remoteFileName;
  if (filePath) record['filePath'] = filePath;
  return record as Object as http.MultiFormData;
}

class SelectedFile {
  name: string;
  size: number;
  path: string;

  constructor(name: string, size: number, path: string) {
    this.name = name;
    this.size = size;
    this.path = path;
  }
}

// 系统选择器提供临时 URI。只在应用私有缓存区暂存已校验文件，网络层按路径流式上传。
export class DataTransfer {
  private context: common.UIAbilityContext;
  private picker: picker.DocumentViewPicker;
  private session: number = AppState.I.sessionRevision;

  constructor(context: common.UIAbilityContext) {
    this.context = context;
    this.picker = new picker.DocumentViewPicker(context);
  }

  private checkSession(): void {
    if (this.session !== AppState.I.sessionRevision || !AppState.I.auth.loggedIn) throw new Error('账号已切换');
  }

  private async stage(kind: ImportKind, uri: string, files: SelectedFile[]): Promise<void> {
    const file = await fs.open(uri, fs.OpenMode.READ_ONLY);
    try {
      const stat = await fs.stat(file.fd);
      const head = new ArrayBuffer(Math.min(4096, stat.size));
      const count = stat.size > 0 ? await fs.read(file.fd, head, { offset: 0 }) : 0;
      const decoded = decodeURIComponent(uri.split('/').pop()?.split('?')[0] ?? '');
      const fileName = decoded || 'import';
      const name = kind === ImportKind.Toml ? fileName.replace(/\.toml$/i, '.toml') : fileName;
      validateImport(kind, name, stat.size, new Uint8Array(head, 0, count));
      if (files.some(item => item.name === name)) throw new Error('不能同时导入两个同名文件');
      const path = this.context.cacheDir + '/harvest-import-' + util.generateRandomUUID();
      files.push(new SelectedFile(name, stat.size, path));
      await fs.copyFile(file.fd, path);
      if ((await fs.stat(path)).size !== stat.size) throw new Error('文件读取不完整');
    } finally {
      await fs.close(file);
    }
  }

  async upload(kind: ImportKind, overwrite: boolean, confirm: (text: string) => Promise<boolean>): Promise<ImportResult | null> {
    const options = new picker.DocumentSelectOptions();
    options.fileSuffixFilters = [IMPORT_SUFFIXES[kind]];
    options.maxSelectNumber = kind === ImportKind.Toml ? 20 : 1;
    const uris = await this.picker.select(options);
    if (!uris.length) return null;
    const files: SelectedFile[] = [];
    try {
      this.checkSession();
      for (const uri of uris) await this.stage(kind, uri, files);
      const names = files.map(f => f.name + ' · ' + Math.ceil(f.size / 1024) + ' KiB');
      if (!await confirm(names.join('\n'))) return null;
      this.checkSession();
      const parts: http.MultiFormData[] = [];
      if (kind === ImportKind.Toml) {
        parts.push(multipart('overwrite', 'text/plain', String(overwrite)));
      }
      for (const file of files) {
        parts.push(multipart(kind === ImportKind.Toml ? 'files' : 'file', 'application/octet-stream', new ArrayBuffer(0),
          file.name, file.path));
      }
      const response = await Http.transfer(IMPORT_PATHS[kind], parts);
      return new ImportResult(kind, response.msg, response.data);
    } finally {
      for (const file of files) {
        try {
          await fs.unlink(file.path);
        } catch {
          // 复制失败时缓存文件可能不存在。
        }
      }
    }
  }

  async saveTemplate(name: string, text: string, upload: boolean, overwrite: boolean): Promise<boolean> {
    this.checkSession();
    const bytes = new util.TextEncoder().encodeInto(text).buffer as ArrayBuffer;
    validateImport(ImportKind.Toml, name, bytes.byteLength, new Uint8Array(bytes));
    if (!upload) return this.writeFile(name, bytes);
    const parts: http.MultiFormData[] = [
      multipart('overwrite', 'text/plain', String(overwrite)),
      multipart('files', 'application/octet-stream', bytes, name)
    ];
    const response = await Http.transfer(API.IMPORT_TOML, parts);
    const result = new ImportResult(ImportKind.Toml, response.msg, response.data);
    if (result.successes !== 1 || result.failed.length) throw new Error(result.failed[0] || '请刷新站点配置确认结果');
    return true;
  }

  async exportBackup(): Promise<boolean> {
    const response = await Http.transfer(API.SETUP_BACKUP);
    return this.writeFile('go-harvest-backup-' + new Date().toISOString().slice(0, 19).replace(/:/g, '-') + '.zip',
      response.data as ArrayBuffer);
  }

  private async writeFile(name: string, bytes: ArrayBuffer): Promise<boolean> {
    const options = new picker.DocumentSaveOptions();
    options.newFileNames = [name];
    const targets = await this.picker.save(options);
    if (!targets.length) return false;
    this.checkSession();
    const file = await fs.open(targets[0], fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    try {
      let written = 0;
      while (written < bytes.byteLength) {
        const count = await fs.write(file.fd, written ? bytes.slice(written) : bytes);
        if (!count) throw new Error('文件未写入完成，请检查可用空间');
        written += count;
      }
      await fs.fsync(file.fd);
      return true;
    } finally {
      await fs.close(file);
    }
  }
}
