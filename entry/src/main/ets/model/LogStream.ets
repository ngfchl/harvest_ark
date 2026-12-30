export class LogIdentity {
  id: number = 0;
  sequence: number = 0;
  text: string = '';
}

export function logKey(line: LogIdentity): string {
  if (line.id > 0) return 'id-' + line.id;
  if (line.sequence > 0) return 'seq-' + line.sequence;
  return line.text;
}

export function mergeLogs<T extends LogIdentity>(rows: T[], incoming: T[], prepend: boolean = false): T[] {
  const seen = new Set<string>();
  const combined = prepend ? incoming.concat(rows) : rows.concat(incoming);
  return combined.filter(line => {
    const key = logKey(line);
    if (seen.has(key)) return false;
    seen.add(key);
    return true;
  });
}

export const LOG_RETRY_LIMIT = 5;
export const LOG_CACHE_LIMIT = 2000;

export function logRetryDelay(attempt: number): number {
  return attempt > LOG_RETRY_LIMIT ? -1 : Math.min(30000, 1000 * Math.pow(2, Math.max(0, attempt - 1)));
}
