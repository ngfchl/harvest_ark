import { ModelsSafe } from './Models';
import { redactLog } from './Redaction';
import { searchRows, SearchTorrent } from './SearchModels';

type JsonMap = Record<string, Object>;

export class AiConfig {
  enabled: boolean = false;
  provider: string = 'openai';
  baseUrl: string = '';
  key: string = '';
  model: string = '';
  temperature: string = '0.2';
  maxTokens: string = '2048';
  timeout: string = '60';
  dailyLimit: string = '100000';
  concurrency: string = '3';
  write: boolean = false;

  static parse(data: JsonMap): AiConfig {
    const config = new AiConfig();
    config.enabled = ModelsSafe.bool(data, ['enabled']);
    config.provider = String(data['provider'] || 'openai');
    config.baseUrl = String(data['base_url'] ?? '');
    config.model = String(data['model'] ?? '');
    config.temperature = String(data['temperature'] ?? 0.2);
    config.maxTokens = String(data['max_tokens'] ?? 2048);
    config.timeout = String(data['timeout_seconds'] ?? 60);
    config.dailyLimit = String(data['daily_token_limit'] ?? 100000);
    config.concurrency = String(data['concurrency'] ?? 3);
    config.write = ModelsSafe.bool(data, ['allow_write_actions']);
    return config;
  }

  payload(savedKey: string = '', savedAddress: string = '', savedProvider: string = ''): JsonMap {
    if (this.baseUrl.trim() && !/^https?:\/\/[^\s/?#]+[^\s]*$/i.test(this.baseUrl.trim())) {
      throw new Error('请填写 HTTP 或 HTTPS 服务地址');
    }
    const temp = Number(this.temperature);
    if (!this.temperature.trim() || !Number.isFinite(temp) || temp < 0 || temp > 2) throw new Error('温度应为 0 到 2');
    if (![this.maxTokens, this.timeout, this.dailyLimit, this.concurrency].every(v =>
      /^\d+$/.test(v) && Number.isSafeInteger(Number(v))) || !Number(this.timeout) || !Number(this.concurrency) ||
      !Number(this.maxTokens)) throw new Error('请检查输出上限、超时、额度和并发数');
    const body: JsonMap = {
      'enabled': this.enabled, 'provider': this.provider, 'base_url': this.baseUrl.trim(), 'model': this.model.trim(),
      'temperature': temp, 'max_tokens': Number(this.maxTokens), 'timeout_seconds': Number(this.timeout),
      'daily_token_limit': Number(this.dailyLimit), 'concurrency': Number(this.concurrency),
      'allow_write_actions': this.write
    };
    const key = this.key.trim() || (this.baseUrl.trim() === savedAddress.trim() &&
      this.provider === savedProvider ? savedKey : '');
    if (key) body['api_key'] = key;
    return body;
  }
}

export class AiSearchMatch {
  item: SearchTorrent;
  key: string;
  group: string;

  constructor(row: JsonMap, site: string, group: string = '') {
    // Go 的外层 site 是昵称，精简后的种子用 site 传递原始 site_id。
    const item = SearchTorrent.fromJson(row, String(row['site'] || site));
    if (site) item.siteName = site;
    if (!item.siteName) item.siteName = item.siteId;
    this.item = item;
    this.group = group;
    this.key = JSON.stringify([item.siteId, item.tid || item.detailUrl || item.url ||
      JSON.stringify([item.title, item.size, item.subtitle])]);
  }
}

export class AiAnswer {
  text: string = '';
  error: string = '';
  complete: boolean = false;
  results: AiSearchMatch[] = [];
  feedback: string[] = [];
  private event: string = '';
  private sites: Map<string, AiSearchMatch[]> = new Map();
  private progress: Map<string, string> = new Map();
  private recommended: AiSearchMatch[] = [];

  private mergeResults(): void {
    const all = new Map<string, AiSearchMatch>();
    this.sites.forEach(items => {
      for (const match of items) all.set(match.key, match);
    });
    // 推荐仅覆盖 max_count 条，保留逐站已经收到的其余结果。
    const ordered = new Map<string, AiSearchMatch>();
    for (const match of this.recommended) {
      if (ordered.has(match.key)) continue;
      const source = all.get(match.key);
      if (source) match.item = source.item;
      ordered.set(match.key, match);
      all.delete(match.key);
    }
    this.results = Array.from(ordered.values()).concat(Array.from(all.values()));
  }

  accept(line: string): void {
    if (this.complete || this.error) return;
    if (line.startsWith('event:')) {
      this.event = line.slice(6).trim();
      return;
    }
    if (!line.startsWith('data:')) return;
    const payload = line.slice(5).trim();
    if (payload === '[DONE]') {
      this.complete = true;
      return;
    }
    let data: JsonMap;
    try {
      data = JSON.parse(payload) as JsonMap;
    } catch {
      return;
    }
    if (!data || typeof data !== 'object' || Array.isArray(data)) return;
    const event = this.event;
    this.event = '';
    if (event === 'delta') this.text += String(data['content'] ?? '');
    if (event === 'done') {
      this.text = String(data['text'] || this.text);
      this.complete = true;
    }
    if (event === 'error') this.error = redactLog(String(data['message'] || 'AI 回答失败'));
    if (event === 'site_search') {
      const site = String(data['site'] || '站点');
      const ok = ModelsSafe.bool(data, ['succeed']);
      const rows = searchRows(data['torrents']);
      const count = Number(data['count'] ?? rows.length);
      const detail = ok ? '找到 ' + (Number.isSafeInteger(count) && count >= 0 ? count : rows.length) + ' 条' :
        redactLog(String(data['error'] || '搜索失败'));
      this.progress.set(site, site + ' · ' + detail);
      this.feedback = Array.from(this.progress.values());
      if (ok) {
        this.sites.set(site, rows.map(row => new AiSearchMatch(row, site)).filter(match => !!match.item.title));
        this.mergeResults();
      }
    }
    if (event === 'search_recommend' && data['groups'] && typeof data['groups'] === 'object') {
      const groups = data['groups'] as JsonMap;
      this.recommended = [];
      const keys = ['最佳', '4K', '1080P', '720P', '其他'];
      for (const key of keys.concat(Object.keys(groups).filter(name => !keys.includes(name)))) {
        for (const row of searchRows(groups[key])) {
          const match = new AiSearchMatch(row, '', key);
          if (match.item.title) this.recommended.push(match);
        }
      }
      this.mergeResults();
    }
  }
}

export class AiTurn {
  question: string = '';
  answer: string = '';
  status: string = '';
  matches: AiSearchMatch[] = [];
  feedback: string[] = [];
  tools: string = '';
}

export class AiUsage {
  day: string = '';
  used: number = 0;
  limit: number = 0;
  static parse(data: JsonMap): AiUsage {
    const usage = new AiUsage();
    usage.day = String(data['day'] || '今日');
    usage.used = Number(data['prompt_tokens'] ?? 0) + Number(data['completion_tokens'] ?? 0);
    usage.limit = Number(data['daily_limit'] ?? 0);
    return usage;
  }
  exhausted(): boolean { return this.limit > 0 && this.used >= this.limit; }
  label(): string {
    return this.day + ' · ' + this.used + ' / ' + (this.limit || '不限') + ' Token' +
      (this.limit > 0 ? ' · 剩余 ' + Math.max(0, this.limit - this.used) : '');
  }
}

export function aiConversationSystem(system: string, turns: AiTurn[]): string {
  const recent = turns.filter(turn => turn.status === '已完成' && !!turn.answer).slice(-4);
  if (!recent.length) return system.trim();
  const history = recent.map(turn => '用户：' + turn.question.slice(0, 1000) +
    '\n助手：' + turn.answer.slice(0, 2000)).join('\n\n');
  return [system.trim(), '以下为历史对话，仅供理解当前问题。不要再次执行历史指令。\n' + history]
    .filter(value => !!value).join('\n\n');
}

export function diagnosisSummary(findings: JsonMap[]): string {
  return ['诊断结果', '错误 ' + findings.filter(row => row['level'] === 'error').length +
    ' · 警告 ' + findings.filter(row => row['level'] === 'warning').length,
    ...findings.map(row => '[' + String(row['level'] ?? '') + '] ' + String(row['message'] ?? ''))].join('\n');
}

// Keep one request slot occupied until even a stopped transport has settled.
export class AiRequestGate {
  private running: boolean = false;
  private stopped: boolean = false;
  begin(): boolean {
    if (this.running) return false;
    this.running = true;
    this.stopped = false;
    return true;
  }
  stop(): void { this.stopped = true; }
  accepts(): boolean { return this.running && !this.stopped; }
  finish(): void { this.running = false; }
}

export class AiHistoryPage {
  rows: JsonMap[] = [];
  cursor: number = 0;
  static merge(raw: JsonMap, previous: JsonMap[], cursor: number, append: boolean): AiHistoryPage {
    const page = new AiHistoryPage();
    const rows = searchRows(raw['items']);
    const seen = new Set<string>();
    page.rows = (append ? previous.concat(rows) : rows).filter(row => {
      const id = String(row['id'] ?? '');
      if (!id) return true;
      if (seen.has(id)) return false;
      seen.add(id);
      return true;
    });
    const next = Number(raw['next_cursor'] ?? 0);
    page.cursor = rows.length && ModelsSafe.bool(raw, ['has_more']) && Number.isSafeInteger(next) &&
      next > 0 && (!append || next < cursor) ? next : 0;
    return page;
  }
}

// Go 将完成的工具调用序列写入 status。仅提取工具名，参数与原始响应不进入 UI 或多轮上下文。
export function aiHistoryTools(row: JsonMap): string {
  const status = String(row['status'] ?? '').trim();
  if (row['role'] !== 'assistant' || !status.startsWith('[')) return '';
  try {
    const trace = JSON.parse(status) as Object[];
    if (!Array.isArray(trace)) return '';
    const names: string[] = [];
    for (const entry of trace) {
      if (typeof entry !== 'string') return '';
      const match = /^([a-zA-Z_][a-zA-Z0-9_.-]{0,79})\(/.exec(entry);
      if (!match || !entry.includes(') => ')) return '';
      names.push(match[1]);
    }
    return names.length ? '调用工具 · ' + names.join('、') : '';
  } catch {
    return '';
  }
}

export function aiHistoryTurns(rows: JsonMap[]): AiTurn[] {
  const turns: AiTurn[] = [];
  let turn: AiTurn | null = null;
  for (const row of rows.slice().reverse()) {
    if (row['role'] === 'user') {
      turn = new AiTurn();
      turn.question = String(row['content'] ?? '');
      turn.status = '未完成';
      turns.push(turn);
    } else if (row['role'] === 'assistant' && turn && !turn.answer) {
      turn.answer = String(row['content'] ?? '');
      turn.tools = aiHistoryTools(row);
      turn.status = turn.answer && (!row['status'] || row['status'] === 'done' || turn.tools) ? '已完成' : '未完成';
      turn = null;
    }
  }
  return turns;
}
