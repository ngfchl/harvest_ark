export type ThemeScheme = 'neutral' | 'slate' | 'zinc' | 'gray' | 'stone';
export type ThemeColorRole = 'background' | 'foreground' | 'secondary';

export const THEME_SCHEMES: ThemeScheme[] = ['neutral', 'slate', 'zinc', 'gray', 'stone'];
export const THEME_SCHEME_LABELS: string[] = ['默认', '石板', '锌灰', '灰色', '暖灰'];

export class ThemeColorOverrides {
  background: string = '';
  foreground: string = '';
  secondary: string = '';

  copy(): ThemeColorOverrides {
    const value = new ThemeColorOverrides();
    value.background = this.background;
    value.foreground = this.foreground;
    value.secondary = this.secondary;
    return value;
  }
}

export class ThemePalette {
  accent: string = '#0369A1';
  onAccent: string = '#FFFFFF';
  background: string = '#F8FAFC';
  card: string = '#FFFFFF';
  surface: string = '#F1F5F9';
  foreground: string = '#0F172A';
  secondary: string = '#475569';
  muted: string = '#64748B';
  border: string = '#E2E8F0';
}

export function normalizeThemeScheme(value: Object | undefined): ThemeScheme {
  const text = String(value ?? '').toLowerCase();
  return THEME_SCHEMES.includes(text as ThemeScheme) ? text as ThemeScheme : 'neutral';
}

export function normalizeThemeColor(value: Object | undefined, fallback: string = ''): string {
  const text = String(value ?? '').trim().toUpperCase();
  return /^#[0-9A-F]{6}$/.test(text) ? text : fallback;
}

export function readThemeOverrides(raw: Record<string, Object> | undefined): ThemeColorOverrides {
  const value = new ThemeColorOverrides();
  value.background = normalizeThemeColor(raw?.['background']);
  value.foreground = normalizeThemeColor(raw?.['foreground']);
  value.secondary = normalizeThemeColor(raw?.['secondary']);
  return value;
}

export function writeThemeOverrides(value: ThemeColorOverrides): Record<string, Object> {
  return { 'background': value.background, 'foreground': value.foreground, 'secondary': value.secondary };
}

export function mixThemeColors(first: string, second: string, amount: number): string {
  const a = parseInt(first.substring(1), 16);
  const b = parseInt(second.substring(1), 16);
  const t = Math.max(0, Math.min(1, amount));
  const channel = (shift: number): number => Math.round(((a >> shift) & 255) * (1 - t) + ((b >> shift) & 255) * t);
  return '#' + [channel(16), channel(8), channel(0)].map(value => value.toString(16).padStart(2, '0')).join('').toUpperCase();
}

function luminance(color: string): number {
  const rgb = [0, 2, 4].map(offset => {
    const value = parseInt(color.substring(1 + offset, 3 + offset), 16) / 255;
    return value <= 0.04045 ? value / 12.92 : Math.pow((value + 0.055) / 1.055, 2.4);
  });
  return rgb[0] * 0.2126 + rgb[1] * 0.7152 + rgb[2] * 0.0722;
}

export function themeContrast(first: string, second: string): number {
  const a = luminance(first);
  const b = luminance(second);
  return (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05);
}

export function readableThemeText(background: string): string {
  const dark = '#0F172A';
  const light = '#FFFFFF';
  return themeContrast(dark, background) >= themeContrast(light, background) ? dark : light;
}

export function readableThemeAccent(accent: string, background: string): string {
  let value = normalizeThemeColor(accent, '#0369A1');
  for (let i = 0; i < 8 && themeContrast(value, background) < 4.5; i++) {
    const target = readableThemeText(background);
    value = mixThemeColors(value, target === '#FFFFFF' ? '#FFFFFF' : '#000000', 0.16);
  }
  return value;
}

export function baseThemePalette(scheme: ThemeScheme, dark: boolean): ThemePalette {
  const value = new ThemePalette();
  const key = normalizeThemeScheme(scheme) + (dark ? ':dark' : ':light');
  switch (key) {
    case 'neutral:dark':
      value.background = '#0D1B2E'; value.card = '#10243B'; value.surface = '#1E293B';
      value.foreground = '#E2E8F0'; value.secondary = '#C1D0E0'; value.muted = '#9FB4CC'; value.border = '#2C4763';
      break;
    case 'slate:light':
      value.background = '#F4F7FB'; value.card = '#FFFFFF'; value.surface = '#E8EEF5';
      value.foreground = '#172033'; value.secondary = '#46566C'; value.muted = '#64748B'; value.border = '#D9E2EC';
      break;
    case 'slate:dark':
      value.background = '#0B1420'; value.card = '#142235'; value.surface = '#1D2D42';
      value.foreground = '#E6EDF5'; value.secondary = '#C2CFDD'; value.muted = '#91A3B8'; value.border = '#2B4058';
      break;
    case 'zinc:light':
      value.background = '#F7F7F8'; value.card = '#FFFFFF'; value.surface = '#F0F0F2';
      value.foreground = '#18181B'; value.secondary = '#52525B'; value.muted = '#71717A'; value.border = '#E4E4E7';
      break;
    case 'zinc:dark':
      value.background = '#101012'; value.card = '#1C1C1F'; value.surface = '#27272B';
      value.foreground = '#F4F4F5'; value.secondary = '#D4D4D8'; value.muted = '#A1A1AA'; value.border = '#3F3F46';
      break;
    case 'gray:light':
      value.background = '#F7F8F9'; value.card = '#FFFFFF'; value.surface = '#EFF1F3';
      value.foreground = '#1F2937'; value.secondary = '#4B5563'; value.muted = '#6B7280'; value.border = '#E5E7EB';
      break;
    case 'gray:dark':
      value.background = '#111317'; value.card = '#1B1F26'; value.surface = '#262C35';
      value.foreground = '#F3F4F6'; value.secondary = '#D1D5DB'; value.muted = '#9CA3AF'; value.border = '#374151';
      break;
    case 'stone:light':
      value.background = '#FAF9F7'; value.card = '#FFFFFF'; value.surface = '#F3F1ED';
      value.foreground = '#292524'; value.secondary = '#57534E'; value.muted = '#78716C'; value.border = '#E7E5E4';
      break;
    case 'stone:dark':
      value.background = '#171513'; value.card = '#24201C'; value.surface = '#332D27';
      value.foreground = '#F5F2EE'; value.secondary = '#D6CFC7'; value.muted = '#A8A29E'; value.border = '#44403C';
      break;
    default:
      break;
  }
  return value;
}

export function resolveThemePalette(accent: string, dark: boolean, scheme: ThemeScheme,
  overrides: ThemeColorOverrides): ThemePalette {
  const value = baseThemePalette(scheme, dark);
  value.accent = normalizeThemeColor(accent, '#0369A1');
  value.onAccent = readableThemeText(value.accent);
  if (overrides.background) {
    value.background = overrides.background;
    if (!overrides.foreground) value.foreground = readableThemeText(value.background);
    value.card = mixThemeColors(value.background, value.foreground, dark ? 0.035 : 0.018);
    value.surface = mixThemeColors(value.background, value.foreground, 0.07);
    value.border = mixThemeColors(value.background, value.foreground, 0.18);
  }
  if (overrides.foreground) value.foreground = overrides.foreground;
  if (overrides.secondary) value.secondary = overrides.secondary;
  else if (overrides.background || overrides.foreground) {
    value.secondary = mixThemeColors(value.foreground, value.background, 0.22);
  }
  value.muted = mixThemeColors(value.secondary, value.background, 0.22);
  if (themeContrast(value.secondary, value.background) < 4.5 && !overrides.secondary) {
    value.secondary = value.foreground;
  }
  if (themeContrast(value.muted, value.background) < 3 && !overrides.secondary) value.muted = value.secondary;
  return value;
}
