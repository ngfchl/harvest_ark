import { AppState } from '../state/AppState';

/** 公共 UI 组件，对应 widgets/app_header_layout.dart、widgets/index.dart 等 */

@Builder
export function AppHeader(title: string, subtitle: string) {
  Column() {
    Text(title)
      .fontSize(22)
      .fontWeight(FontWeight.Bold)
    if (subtitle.length > 0) {
      Text(subtitle)
        .fontSize(13)
        .opacity(0.6)
        .margin({ top: 2 })
    }
  }
  .alignItems(HorizontalAlign.Start)
  .width('100%')
  .padding({ left: 16, right: 16, top: 12, bottom: 8 })
}

@Builder
export function EmptyView(text: string) {
  Column() {
    Text('🗓️')
      .fontSize(40)
    Text(text)
      .fontSize(14)
      .opacity(0.5)
      .margin({ top: 8 })
  }
  .justifyContent(FlexAlign.Center)
  .width('100%')
  .padding({ top: 60, bottom: 60 })
}

@Builder
export function LoadingView() {
  Column() {
    LoadingProgress()
      .width(36)
      .height(36)
  }
  .justifyContent(FlexAlign.Center)
  .width('100%')
  .padding({ top: 60, bottom: 60 })
}

@Builder
export function ErrorView(message: string) {
  Column() {
    Text('☹️')
      .fontSize(40)
    Text(message)
      .fontSize(13)
      .opacity(0.6)
      .margin({ top: 8 })
      .textAlign(TextAlign.Center)
  }
  .justifyContent(FlexAlign.Center)
  .width('100%')
  .padding({ top: 60, bottom: 60 })
}

/** 主题强调色：Flutter 端 sky #0EA5E9 为默认 accent */
export function accentColor(): ResourceColor {
  return AppState.I.theme.accent;
}

/** 文件大小格式化，对应 core/utils/formatters/file_size_formatter.dart */
export function formatSize(bytes: number): string {
  const units = ['B', 'KB', 'MB', 'GB', 'TB', 'PB', 'EB', 'ZB', 'YB'];
  let v = bytes;
  let i = 0;
  while (v >= 1024 && i < units.length - 1) {
    v /= 1024;
    i += 1;
  }
  return `${v.toFixed(i === 0 ? 0 : 2)} ${units[i]}`;
}

/** 速度格式化 */
export function formatSpeed(bytesPerSecond: number): string {
  return `${formatSize(bytesPerSecond)}/s`;
}

/** 数字格式化 */
export function formatNumber(value: number): string {
  return value.toLocaleString();
}

/** 紧凑数字格式化：超过 1W 用 w，超过 1K 用 k（对应 Flutter formatCompactNumber） */
export function formatCompact(value: number): string {
  if (!Number.isFinite(value)) {
    return '-';
  }
  const sign = value < 0 ? '-' : '';
  const abs = Math.abs(value);
  if (abs >= 1e12) return sign + abs.toExponential(2);
  if (abs >= 1e8) return sign + trimFixed(abs / 1e8, 1) + '亿';
  if (abs >= 10000) {
    return `${sign}${trimFixed(abs / 10000, 1)}W`;
  }
  if (abs >= 1000) {
    return `${sign}${trimFixed(abs / 1000, 1)}K`;
  }
  return `${sign}${trimFixed(abs, abs === Math.round(abs) ? 0 : 1)}`;
}

/** 紧凑字节格式化：B/KB/MB/GB/TB/PB（对应 Flutter formatCompactBytes） */
export function formatCompactBytes(bytes: number): string {
  if (!Number.isFinite(bytes)) return '-';
  if (bytes === 0) {
    return '0 B';
  }
  const neg = bytes < 0;
  let size = Math.abs(bytes);
  const units = ['B', 'KB', 'MB', 'GB', 'TB', 'PB', 'EB', 'ZB', 'YB'];
  let index = 0;
  while (size >= 1024 && index < units.length - 1) {
    size /= 1024;
    index++;
  }
  if (size > 9999) return bytes.toExponential(2) + ' B';
  return `${neg ? '-' : ''}${trimFixed(size, index > 1 ? 1 : 0)} ${units[index]}`;
}

/** 去除小数点后多余的零（对应 Flutter _trimFixed） */
function trimFixed(value: number, digits: number): string {
  let text = value.toFixed(digits);
  if (text.includes('.')) {
    text = text.replace(/0+$/, '').replace(/\.$/, '');
  }
  return text;
}

/** 比率格式化（对应 Flutter formatRatio） */
export function formatRatio(value: number, digits: number = 2): string {
  if (!Number.isFinite(value)) {
    return '-';
  }
  let text = value.toFixed(digits);
  if (text.includes('.')) {
    text = text.replace(/0+$/, '').replace(/\.$/, '');
  }
  return text;
}
