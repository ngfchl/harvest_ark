/** 持久化的主题模式。旧版显式深浅色设置保持原样。 */
export type ThemeMode = 'system' | 'light' | 'dark';

export function readThemeMode(mode: Object | undefined, legacyDark: Object | undefined): ThemeMode {
  if (mode === 'system') return 'system';
  if (mode === 'light') return 'light';
  if (mode === 'dark') return 'dark';
  if (typeof legacyDark === 'boolean') return legacyDark ? 'dark' : 'light';
  return 'system';
}

export function resolveDark(mode: ThemeMode, systemDark: boolean): boolean {
  return mode === 'system' ? systemDark : mode === 'dark';
}
