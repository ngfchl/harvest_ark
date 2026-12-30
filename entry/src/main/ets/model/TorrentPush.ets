import { ModelsSafe } from './Models';
import { SearchTorrent } from './SearchModels';

type JsonMap = Record<string, Object>;

export class DownloadCategory {
  name: string = '';
  path: string = '';

  static parse(raw: Object): DownloadCategory[] {
    if (!raw || typeof raw !== 'object') {
      return [];
    }
    const entries = raw as JsonMap;
    const categories: DownloadCategory[] = [];
    for (const key of Object.keys(entries)) {
      const value = entries[key];
      const category = new DownloadCategory();
      if (value && typeof value === 'object') {
        const data = value as JsonMap;
        category.name = ModelsSafe.str(data, ['name', 'category']) || (Array.isArray(raw) ? '' : key);
        category.path = ModelsSafe.str(data, ['savePath', 'save_path']);
      } else if (Array.isArray(raw)) {
        category.name = String(value ?? '');
      } else {
        category.name = key;
        category.path = String(value ?? '');
      }
      if (category.name && !categories.some(item => item.name === category.name)) {
        categories.push(category);
      }
    }
    return categories;
  }
}

export function tagNames(raw: Object): string[] {
  if (!Array.isArray(raw)) {
    return [];
  }
  const tags = (raw as Object[]).map(value => value && typeof value === 'object' ?
    ModelsSafe.str(value as JsonMap, ['name', 'tag']) : String(value ?? ''));
  return uniqueTags(tags.join(','));
}

export function uniqueTags(text: string): string[] {
  return Array.from(new Set<string>(text.split(/[,，]/).map(value => value.trim()).filter(value => !!value)));
}

export class TorrentPush {
  url: string = '';
  tid: string = '';
  siteId: string = '';
  generateUrl: boolean = false;
  savePath: string = '';
  category: string = '';
  tags: string = '';
  rename: string = '';
  paused: boolean = false;
  skipChecking: boolean = false;
  autoManagement: boolean = false;
  sequential: boolean = false;

  static fromResult(item: SearchTorrent, siteId: string): TorrentPush {
    const draft = new TorrentPush();
    draft.url = item.url || item.detailUrl;
    draft.tid = item.tid;
    draft.siteId = siteId || item.siteId;
    draft.tags = item.tags.join(', ');
    draft.generateUrl = draft.requiresSite || (!!draft.siteId && !/^(magnet:)|[?&](passkey|sign)=/i.test(item.url));
    return draft;
  }

  get requiresSite(): boolean {
    return this.siteId.toLowerCase().replace(/[^a-z0-9]/g, '') === 'mteam';
  }

  get valid(): boolean {
    return /^(https?:\/\/\S+|magnet:\?\S+)$/i.test(this.url.trim()) ||
      (this.generateUrl && !!this.siteId && !!this.tid);
  }

  payload(isQb: boolean): JsonMap {
    const body: JsonMap = {
      'urls': this.url.trim(), 'is_paused': this.paused, 'is_skip_checking': this.skipChecking
    };
    if (this.tid) {
      body['tid'] = this.tid;
      body['ids'] = this.tid;
    }
    if (this.siteId && (this.generateUrl || this.requiresSite)) {
      body['site_id'] = this.siteId;
    }
    if (this.savePath.trim()) {
      body['save_path'] = this.savePath.trim();
    }
    if (this.category.trim()) {
      body['category'] = this.category.trim();
    }
    if (this.rename.trim()) {
      body['rename'] = this.rename.trim();
    }
    const tags = uniqueTags(this.tags);
    if (tags.length) {
      body['tags'] = tags;
    }
    if (isQb) {
      body['use_auto_torrent_management'] = this.autoManagement;
      body['is_sequential_download'] = this.sequential;
      body['content_layout'] = 'Original';
    }
    return body;
  }
}
