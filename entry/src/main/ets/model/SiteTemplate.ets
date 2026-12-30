type JsonMap = Record<string, Object>;

export class TemplateField {
  section: string;
  key: string;
  value: string;
  constructor(section: string, key: string, value: string) {
    this.section = section;
    this.key = key;
    this.value = value;
  }
}

function objectMap(value?: Object): boolean {
  return !!value && typeof value === 'object' && !Array.isArray(value);
}

function quoted(key: string): string {
  return /^[a-zA-Z0-9_-]+$/.test(key) ? key : JSON.stringify(key);
}

function toToml(data: JsonMap, section: string = ''): string {
  const lines: string[] = [];
  const sections: string[] = [];
  for (const key of Object.keys(data)) {
    const value = data[key];
    if (value === undefined || value === null || (!section && key === 'site')) continue;
    const path = (section ? section + '.' : '') + quoted(key);
    if (key === 'level' && !section && Array.isArray(value)) {
      (value as JsonMap[]).forEach((row, i) => {
        if (!objectMap(row)) throw new Error('等级数据格式异常');
        const label = String(row['level'] || row['name'] || 'Level' + (i + 1));
        sections.push(toToml(row, 'level.' + quoted(label)));
      });
    } else if (objectMap(value)) {
      sections.push(toToml(value as JsonMap, path));
    } else {
      const literal = key === 'url' && !section && typeof value === 'string' ? JSON.stringify([value]) : JSON.stringify(value);
      lines.push(quoted(key) + ' = ' + literal);
    }
  }
  if (section) lines.unshift('[' + section + ']');
  return [lines.join('\n'), ...sections].filter(v => !!v).join('\n\n');
}

export function templateText(raw: Object, depth: number = 0): string {
  if (!raw || depth > 5) return '';
  if (typeof raw === 'string') return raw.trim();
  if (!objectMap(raw)) return '';
  const map = raw as JsonMap;
  if (map['url'] || map['name']) return toToml(map);
  for (const key of ['content', 'toml', 'text', 'file', 'config', 'data', 'result']) {
    if (map[key]) return templateText(map[key], depth + 1);
  }
  return '';
}

export function basicTemplate(): string {
  return templateText({ 'name': '', 'nickname': '', 'url': ['https://'], 'logo': 'favicon.ico',
    'page_index': '/', 'page_search': [''], 'page_user': '', 'page_sign_in': '', 'sign_in': false,
    'get_info': true, 'search_torrents': false } as JsonMap);
}

// 站点模板使用单行标量、数组和带引号的表名。拒绝不认识的语法，避免保存时静默丢字段。
function splitOutside(value: string, delimiter: string): string[] {
  let quote = '';
  let start = 0;
  const parts: string[] = [];
  for (let i = 0; i < value.length; i++) {
    const ch = value[i];
    if (quote && ch === '\\' && quote === '"') i++;
    else if (quote && ch === quote) quote = '';
    else if (!quote && (ch === '"' || ch === "'")) quote = ch;
    else if (!quote && ch === delimiter) {
      parts.push(value.slice(start, i).trim());
      if (delimiter === '#') return parts;
      start = i + 1;
    }
  }
  if (quote) throw new Error('引号未闭合');
  parts.push(value.slice(start).trim());
  return parts;
}

function parseString(value: string): string {
  if (/^'[^']*'$/.test(value)) return value.slice(1, -1);
  if (value.startsWith('"') && value.endsWith('"')) {
    try {
      const parsed = JSON.parse(value) as Object;
      if (typeof parsed === 'string') return parsed;
    } catch {}
  }
  throw new Error('字符串格式错误');
}

function parseKey(key: string): string {
  if (/^[a-zA-Z0-9_-]+$/.test(key)) return key;
  const name = parseString(key);
  if (!name.trim()) throw new Error('键名不能为空');
  return name;
}

function parseValue(value: string): Object {
  if (value.startsWith('[') && value.endsWith(']')) {
    const list = splitOutside(value.slice(1, -1), ',');
    if (list[list.length - 1] === '') list.pop();
    return list.map(token => parseValue(token));
  }
  if (value === 'true' || value === 'false') return value === 'true';
  if (/^[+-]?(?:0|[1-9]\d*)(?:\.\d+)?(?:[Ee][+-]?\d+)?$/.test(value) && Number.isFinite(Number(value))) return Number(value);
  return parseString(value);
}

export function templateName(name: string): string {
  if (!name.trim() || name !== name.trim() || /^\.|\.$|[\x00-\x1f<>:"/\\|?*]/.test(name) || name.length > 80) {
    throw new Error('请输入有效的配置名，不能包含路径、首尾空格或特殊文件名字符');
  }
  return name;
}

export class SiteTemplate {
  name: string = '';
  urls: string[] = [];
  fields: TemplateField[] = [];
  levels: number = 0;
  duplicateLevels: number[] = [];
  private nameLine: number = -1;
  private urlLine: number = -1;
  private lines: string[] = [];

  constructor(source: string) {
    this.lines = source.replace(/^\uFEFF/, '').split(/\r?\n/);
    let section = '';
    const assigned = new Set<string>();
    const levelIds = new Set<number>();
    for (let i = 0; i < this.lines.length; i++) {
      try {
        const line = splitOutside(this.lines[i], '#')[0];
        if (!line) continue;
        if (line.startsWith('[') && line.endsWith(']')) {
          const path = splitOutside(line.slice(1, -1), '.').map(parseKey);
          if (path[0] === 'level' && path.length === 2) this.levels++;
          section = path.map(quoted).join('.');
          if (assigned.has(section)) throw new Error('重复的配置分组 ' + section);
          assigned.add(section);
          continue;
        }
        const pair = splitOutside(line, '=');
        if (pair.length !== 2) throw new Error('请使用 键 = 值 格式');
        const key = parseKey(pair[0]);
        const path = (section ? section + '.' : '') + quoted(key);
        if (assigned.has(path)) throw new Error('重复的字段 ' + path);
        assigned.add(path);
        const value = parseValue(pair[1]);
        this.fields.push(new TemplateField(section, key, pair[1]));
        if (!section && key === 'name') {
          if (typeof value !== 'string') throw new Error('配置名应为字符串');
          this.name = value;
          this.nameLine = i;
        } else if (!section && key === 'url') {
          if (typeof value === 'string') this.urls = [value];
          else if (Array.isArray(value) && (value as Object[]).every(v => typeof v === 'string')) this.urls = value as string[];
          else throw new Error('站点地址应为字符串或字符串列表');
          this.urlLine = i;
        } else if (section.startsWith('level.') && key === 'level_id') {
          if (typeof value !== 'number' || !Number.isInteger(value)) throw new Error('等级 ID 应为整数');
          if (value !== 0 && levelIds.has(value)) this.duplicateLevels.push(value);
          levelIds.add(value);
        }
      } catch (e) {
        throw new Error(`第 ${i + 1} 行 · ${e instanceof Error ? e.message : '配置格式异常'}`);
      }
    }
  }

  withBasics(name: string, urls: string[]): string {
    const lines = this.lines.slice();
    const beginning: string[] = [];
    const title = 'name = ' + JSON.stringify(name.trim());
    const addresses = 'url = ' + JSON.stringify(urls.map(v => v.trim()).filter(v => !!v));
    if (this.nameLine < 0) beginning.push(title);
    else lines[this.nameLine] = title;
    if (this.urlLine < 0) beginning.push(addresses);
    else lines[this.urlLine] = addresses;
    return beginning.concat(lines).join('\n');
  }

  validate(): void {
    templateName(this.name);
    if (this.duplicateLevels.length) throw new Error('重复的等级 ID ' + this.duplicateLevels.join('、') + '，请先在 TOML 编辑器中修正');
    if (!this.urls.length) throw new Error('至少填写一个站点地址');
    for (const address of this.urls) {
      const match = /^https?:\/\/(?:\[[\da-f:]+\]|[^\s/:?#@\\]+)(?::(\d{1,5}))?(?:\/[^\s?#\\]*)?$/i.exec(address);
      if (!match || (match[1] && (Number(match[1]) < 1 || Number(match[1]) > 65535))) {
        throw new Error('站点地址应为完整的 HTTP 或 HTTPS 地址，不能携带账号或查询参数');
      }
    }
    if (new Set<string>(this.urls).size !== this.urls.length) throw new Error('站点地址重复');
  }
}
