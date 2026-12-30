/** 保持结果内容可以在一个原生 Text 中跨行选择。 */
export class MarkdownSpan {
  text: string;
  style: number;
  url: string;

  constructor(text: string, style: number = 0, url: string = '') {
    this.text = text;
    this.style = style;
    this.url = url;
  }
}

export function safeMarkdownLink(value: string): string {
  return /^https?:\/\/[^/\s@?#]+(?:[/?#][^\s]*)?$/i.test(value) ? value : '';
}

function inline(line: string, style: number, out: MarkdownSpan[]): void {
  const pattern = /(!?)\[([^\]\n]*)\]\(([^)\s]+)\)|(\*\*|__)(.+?)\4|`([^`]+)`|(\*|_)([^\n]+?)\7/g;
  let end = 0;
  let match: RegExpExecArray | null;
  while ((match = pattern.exec(line)) !== null) {
    if (match.index > end) out.push(new MarkdownSpan(line.slice(end, match.index), style));
    if (match[2] !== undefined) {
      const url = safeMarkdownLink(match[3]);
      if (match[1] === '!') out.push(new MarkdownSpan(match[2] || '图片', 0));
      else out.push(new MarkdownSpan(match[2] || match[3], url ? 5 : style, url));
    } else if (match[5] !== undefined) {
      out.push(new MarkdownSpan(match[5], 2));
    } else if (match[6] !== undefined) {
      out.push(new MarkdownSpan(match[6], 3));
    } else {
      out.push(new MarkdownSpan(match[8], 4));
    }
    end = pattern.lastIndex;
  }
  if (end < line.length) out.push(new MarkdownSpan(line.slice(end), style));
}

export function markdownSpans(value: string): MarkdownSpan[] {
  const out: MarkdownSpan[] = [];
  const lines = value.replace(/\r\n?/g, '\n').split('\n');
  let fence = '';
  for (let index = 0; index < lines.length; index++) {
    let line = lines[index];
    const codeFence = /^\s*(`{3,}|~{3,})/.exec(line);
    if (codeFence && (!fence || codeFence[1][0] === fence[0] && codeFence[1].length >= fence.length)) {
      fence = fence ? '' : codeFence[1];
      continue;
    }
    if (fence) {
      out.push(new MarkdownSpan(line, 3));
    } else {
      const heading = /^(#{1,6})\s+(.+)$/.exec(line);
      let style = 0;
      if (heading) {
        style = 1;
        line = heading[2];
      } else if (/^\s*[-+*]\s+/.test(line)) {
        line = line.replace(/^(\s*)[-+*]\s+/, '$1• ');
      } else if (/^\s*>\s?/.test(line)) {
        line = line.replace(/^\s*>\s?/, '│ ');
        style = 4;
      }
      inline(line, style, out);
    }
    if (index < lines.length - 1) out.push(new MarkdownSpan('\n', fence ? 3 : 0));
  }
  return out;
}

export function formattedResult(value: string): string {
  const trimmed = value.trim();
  if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
    try {
      return '```json\n' + JSON.stringify(JSON.parse(trimmed), null, 2) + '\n```';
    } catch {
      // Markdown 开头也可能是链接或普通文本。
    }
  }
  return trimmed;
}
