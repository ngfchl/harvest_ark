type JsonMap = Record<string, Object>;

export function taskJsonObject(text: string): JsonMap {
  const source = text.trim() || '{}';
  const parsed = JSON.parse(source) as Object;
  if (!parsed || Array.isArray(parsed) || typeof parsed !== 'object') throw new Error('kwargs 必须是 JSON 对象');
  return parsed as JsonMap;
}

export function taskJsonArray(text: string): Object[] {
  const source = text.trim() || '[]';
  const parsed = JSON.parse(source) as Object;
  if (!Array.isArray(parsed)) throw new Error('args 必须是 JSON 数组');
  return (parsed as Object[]).slice();
}

export function taskStringList(value: Object | undefined): string[] {
  if (value === undefined || value === null) return [];
  if (Array.isArray(value)) {
    return (value as Object[]).map(item => String(item ?? '').trim()).filter(item => !!item);
  }
  const text = String(value).trim();
  if (!text) return [];
  return text.split(/[\n|,]/).map(item => item.trim()).filter(item => !!item);
}

function firstValue(kwargs: JsonMap, args: Object[], index: number, keys: string[]): Object | undefined {
  for (const key of keys) {
    if (kwargs[key] !== undefined && kwargs[key] !== null) return kwargs[key];
  }
  return index >= 0 && index < args.length ? args[index] : undefined;
}

function boolValue(value: Object | undefined, fallback: boolean): boolean {
  if (value === undefined || value === null) return fallback;
  if (typeof value === 'boolean') return value;
  if (typeof value === 'number') return value !== 0;
  return ['true', '1', 'yes', 'on'].includes(String(value).trim().toLowerCase());
}

export class MigrationParameters {
  source: string = '';
  target: string = '';
  folders: string[] = [];
  skipChecking: boolean = false;
  removeSource: boolean = false;
  removeDistExcept: boolean = true;

  static from(argsText: string, kwargsText: string): MigrationParameters {
    const args = taskJsonArray(argsText);
    const kwargs = taskJsonObject(kwargsText);
    const item = new MigrationParameters();
    item.source = String(firstValue(kwargs, args, 0, ['source_downloader_id', 'source_id', 'from_downloader_id']) ?? '');
    item.target = String(firstValue(kwargs, args, 1, ['dist_downloader_id', 'target_downloader_id', 'to_downloader_id']) ?? '');
    item.folders = taskStringList(firstValue(kwargs, args, 2, ['folder_map', 'folders', 'folderMap']));
    item.skipChecking = boolValue(firstValue(kwargs, args, 3, ['skip_checking', 'skipChecking']), false);
    item.removeSource = boolValue(firstValue(kwargs, args, 4, ['remove_source_torrents', 'removeSourceTorrents']), false);
    item.removeDistExcept = boolValue(firstValue(kwargs, args, 5,
      ['remove_dist_except_torrents', 'removeDistExceptTorrents']), true);
    return item;
  }

  apply(kwargsText: string): string {
    const kwargs = taskJsonObject(kwargsText);
    kwargs['source_downloader_id'] = Number(this.source);
    kwargs['dist_downloader_id'] = Number(this.target);
    kwargs['folder_map'] = this.folders.slice();
    kwargs['skip_checking'] = this.skipChecking;
    kwargs['remove_source_torrents'] = this.removeSource;
    kwargs['remove_dist_except_torrents'] = this.removeDistExcept;
    return JSON.stringify(kwargs);
  }
}
