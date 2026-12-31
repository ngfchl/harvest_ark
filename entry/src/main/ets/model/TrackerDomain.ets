import { NoticeItem } from './Models';
import { redactLog } from './Redaction';

type JsonMap = Record<string, Object>;

export function trackerDomainRequest(oldValue: string, newValue: string, ids: string[]): JsonMap {
  const before = oldValue.trim();
  const after = newValue.trim();
  for (const domain of [before, after]) {
    const parts = domain.split('.');
    if (domain.length > 253 || parts.length < 2 ||
      parts.some(part => !/^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$/i.test(part))) {
      throw new Error('只填写完整域名，不含协议、端口、路径或通配符');
    }
  }
  if (before.toLowerCase() === after.toLowerCase()) throw new Error('新旧域名不能相同');
  // 空数组在 Go 中意味着所有下载器，不能把清空选择误当成全选。
  const selected = Array.from(new Set<string>(ids));
  if (!selected.length || selected.some(id => !/^[1-9]\d*$/.test(id) || !Number.isSafeInteger(Number(id)))) {
    throw new Error('请至少选择一台有效下载器');
  }
  return { 'old_domain': before, 'new_domain': after, 'downloader_ids': selected };
}

export function trackerNotice(raw: Object, taskId: string): string {
  if (!taskId) return '';
  const found = NoticeItem.extract(raw).find(item => item.content.split(/\r?\n/).some(line =>
    line.trim().replace(/^任务\s*ID\s*[:：]\s*/, '') === taskId));
  return found ? redactLog(found.title + '\n' + found.content) : '';
}

export function trackerSummary(result: JsonMap): string {
  const rows = result?.['downloaders'] as JsonMap[];
  if (!Array.isArray(rows) || !rows.length) throw new Error('未收到任务编号或替换明细，请先核对通知');
  return rows.map(row => {
    const name = String(row['name'] || '下载器 ' + String(row['downloader_id'] ?? ''));
    if (row['error']) return name + ' · ' + redactLog(String(row['error']));
    return name + ' · 替换 ' + Number(row['replaced'] ?? 0) + ' 个，跳过 ' + Number(row['bad_trackers'] ?? 0) + ' 条';
  }).join('\n');
}
