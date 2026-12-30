/** 统一处理日志中可能出现的账号凭据及带密钥的 URL。 */
export function redactLog(value: string): string {
  let text = value.replace(/https?:\/\/[^\s"'<>\)]+/gi, (url: string) =>
    url.replace(/\/\/[^/\s@]+@/, '//[已隐藏]@').replace(/[?#].*$/, '?[已隐藏]'));
  // Cookie 和 Authorization 允许包含多个空格、分号和键值。
  text = text.replace(/((?:^|[\s,{])["']?(?:cookie|set-cookie|authorization)["']?\s*[:=]\s*)[^\r\n]*/gi,
    '$1[已隐藏]');
  text = text.replace(/(\bBearer\s+)[^\s"',;]+/gi, '$1[已隐藏]');
  text = text.replace(/(["']?(?:access_?token|refresh_?token|token|(?:admin_)?pass(?:word)?|passwd|passkey|authkey|api[_-]?key|secret(?:_key)?|rsskey)["']?\s*[:=]\s*)(?:"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|[^\s,;}&]+)/gi,
    '$1[已隐藏]');
  text = text.replace(/\beyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\b/g, '[已隐藏]');
  return text.replace(/[\w.+-]+@[\w.-]+\.[a-z]{2,}/gi, '[邮箱已隐藏]');
}
