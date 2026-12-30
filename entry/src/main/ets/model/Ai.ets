import { ModelsSafe } from './Models';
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

export class AiAnswer {
  text: string = '';
  error: string = '';
  complete: boolean = false;
  results: SearchTorrent[] = [];
  feedback: string[] = [];
  private event: string = '';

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
    if (!data) return;
    if (this.event === 'delta') this.text += String(data['content'] ?? '');
    if (this.event === 'done') {
      this.text = String(data['text'] || this.text);
      this.complete = true;
    }
    if (this.event === 'error') this.error = String(data['message'] || 'AI 回答失败');
    if (this.event === 'site_search') {
      const site = String(data['site'] ?? '站点');
      const detail = ModelsSafe.bool(data, ['succeed']) ? '找到 ' + Number(data['count'] ?? 0) + ' 条' :
        String(data['error'] || '搜索失败');
      this.feedback = this.feedback.filter(value => !value.startsWith(site + ' · ')).concat([site + ' · ' + detail]);
      if (ModelsSafe.bool(data, ['succeed'])) {
        const results = this.results.filter(item => item.siteName !== site);
        for (const row of searchRows(data['torrents'])) {
          const item = SearchTorrent.fromJson(row, site);
          if (!item.siteName) item.siteName = site;
          if (item.title && !results.some(old => old.siteId === item.siteId && old.title === item.title)) results.push(item);
        }
        this.results = results;
      }
    }
    if (this.event === 'search_recommend' && data['groups']) {
      const groups = data['groups'] as JsonMap;
      const matches: SearchTorrent[] = [];
      for (const key of Object.keys(groups)) {
        for (const row of searchRows(groups[key])) {
          const result = SearchTorrent.fromJson(row);
          if (result.title && !matches.some(v => v.siteId === result.siteId && v.title === result.title)) {
            matches.push(result);
          }
        }
      }
      this.results = matches;
    }
  }
}

export class AiTurn {
  question: string = '';
  answer: string = '';
  status: string = '';
  matches: SearchTorrent[] = [];
  feedback: string[] = [];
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
    page.rows = append ? previous.concat(rows.filter(row => !previous.some(old => old['id'] === row['id']))) : rows;
    const next = Number(raw['next_cursor'] ?? 0);
    page.cursor = ModelsSafe.bool(raw, ['has_more']) && next > 0 && (!append || next !== cursor) ? next : 0;
    return page;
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
      turn.status = !row['status'] || row['status'] === 'done' ? '已完成' : '未完成';
      turn = null;
    }
  }
  return turns;
}
