import { AppTheme } from '../common/AppTheme';
import { VolumeTile } from '../model/Dashboard';
import { readableThemeText, themeContrast } from '../model/ThemePalette';
import { formatCompactBytes } from './Widgets';

/** 矩形区域 */
class Rect {
  left: number = 0;
  top: number = 0;
  width: number = 0;
  height: number = 0;

  constructor(left: number, top: number, width: number, height: number) {
    this.left = left;
    this.top = top;
    this.width = width;
    this.height = height;
  }
}

/**
 * 站点体积分布。对应 Flutter treemap.dart 的矩形树图、更多/收起及站点 Tooltip。
 * 文本使用 ArkUI 原生 Text，避免 Canvas 字体单位导致名称和数据过小。
 */
@Component
export struct TreemapChart {
  @Prop @Watch('resetChart') items: VolumeTile[] = [];
  @Prop chartHeight: number = 240;
  @Prop displayLimit: number = 15;
  @Prop @Watch('closeTooltip') tooltipCloseSignal: number = 0;
  openAll: () => void = () => {};
  tooltipChanged: (visible: boolean, name: string, uploaded: number, downloaded: number) => void = () => {};
  @State layoutWidth: number = 320;
  @State displayCount: number = 15;
  @State tooltipVisible: boolean = false;
  @State tooltipName: string = '';
  @State tooltipUploaded: number = 0;
  @State tooltipDownloaded: number = 0;
  private tooltipTimer: number = -1;

  aboutToAppear(): void {
    this.displayCount = Math.max(15, this.displayLimit);
  }

  aboutToDisappear(): void {
    this.closeTooltip();
  }

  private resetChart(): void {
    this.displayCount = Math.max(15, this.displayLimit);
    this.closeTooltip();
  }

  private displayTiles(): VolumeTile[] {
    const count = Math.min(Math.max(15, this.displayCount), this.items.length);
    const result: VolumeTile[] = this.items.slice(0, count);
    if (count > 15) {
      const reduced = this.items.slice(count - 15, count);
      result.push(new VolumeTile('收起', reduced.reduce((sum, item) => sum + item.uploaded, 0), 0, 0, 'reduce'));
    }
    if (count < this.items.length) {
      const remaining = this.items.slice(count);
      result.push(new VolumeTile('更多', remaining.reduce((sum, item) => sum + item.uploaded, 0), 0,
        remaining.length, 'more'));
    }
    return result;
  }

  private rects(): Rect[] {
    return this.squarify(this.displayTiles().map(item => Math.max(item.uploaded, 0.0001)),
      new Rect(0, 0, this.layoutWidth, this.chartHeight));
  }

  private rectFor(index: number): Rect {
    return this.rects()[index] ?? new Rect(0, 0, 0, 0);
  }

  private tileColor(item: VolumeTile, index: number): string {
    if (item.action === 'more') return AppTheme.currentAccent;
    if (item.action === 'reduce') return AppTheme.currentTextMuted;
    const palette: string[] = ['#0EA5E9', '#22C55E', '#F59E0B', '#8B5CF6', '#E11D48', '#06B6D4',
      '#84CC16', '#F97316', '#EC4899', '#14B8A6', '#6366F1', '#EF4444'];
    return palette[index % palette.length];
  }

  private textColor(item: VolumeTile, index: number): string {
    return readableThemeText(this.tileColor(item, index));
  }

  private downloadTextColor(item: VolumeTile, index: number): string {
    const background = this.tileColor(item, index);
    const candidates: Record<string, string> = {
      '#0EA5E9': '#F59E0B', '#22C55E': '#E11D48', '#F59E0B': '#0EA5E9',
      '#8B5CF6': '#22C55E', '#E11D48': '#22C55E', '#06B6D4': '#F97316',
      '#84CC16': '#E11D48', '#F97316': '#0EA5E9', '#EC4899': '#22C55E',
      '#14B8A6': '#F59E0B', '#6366F1': '#F59E0B', '#EF4444': '#22C55E'
    };
    const color = candidates[background] ?? AppTheme.success;
    return themeContrast(color, background) >= 3 ? color : readableThemeText(background);
  }

  private showTooltip(item: VolumeTile): void {
    if (this.tooltipTimer >= 0) clearTimeout(this.tooltipTimer);
    this.tooltipName = item.name;
    this.tooltipUploaded = item.uploaded;
    this.tooltipDownloaded = item.downloaded;
    this.tooltipVisible = true;
    this.tooltipChanged(true, item.name, item.uploaded, item.downloaded);
    this.tooltipTimer = setTimeout(() => this.closeTooltip(), 12000);
  }

  private closeTooltip(): void {
    if (this.tooltipTimer >= 0) clearTimeout(this.tooltipTimer);
    this.tooltipTimer = -1;
    this.tooltipVisible = false;
    this.tooltipChanged(false, '', 0, 0);
  }

  private changeDisplay(item: VolumeTile): void {
    this.closeTooltip();
    if (item.action === 'more') this.displayCount = Math.min(this.items.length, this.displayCount + 15);
    else if (item.action === 'reduce') this.displayCount = Math.max(15, this.displayCount - 15);
    else return;
  }

  @Builder
  private tile(item: VolumeTile, rect: Rect, index: number) {
    if (rect.width > 2 && rect.height > 2) {
      Column({ space: 2 }) {
        if (item.action === 'more' || item.action === 'reduce') {
          Text(item.action === 'more' ? '＋' : '−').fontSize(22).fontWeight(FontWeight.Bold)
            .fontColor(this.textColor(item, index))
          Text(item.action === 'more' ? `更多 ${item.remaining}` : '收起').fontSize(12)
            .fontWeight(FontWeight.Medium).fontColor(this.textColor(item, index)).maxLines(1)
        } else {
          if (rect.width >= 46 && rect.height >= 28) {
            Text(item.name).fontSize(14).fontWeight(FontWeight.Bold).fontColor(this.textColor(item, index))
              .width('100%').maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).textAlign(TextAlign.Center)
          }
          if (rect.width >= 52 && rect.height >= 52) {
            Text('↑ ' + formatCompactBytes(item.uploaded)).fontSize(12).fontWeight(FontWeight.Medium)
              .fontColor(this.textColor(item, index)).width('100%').maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis }).textAlign(TextAlign.Center)
          }
          if (rect.width >= 58 && rect.height >= 72 && item.downloaded > 0) {
            Text('↓ ' + formatCompactBytes(item.downloaded) +
              (item.downloaded > item.uploaded ? ` (${Math.round(item.downloaded / item.uploaded * 100)}%)` : ''))
              .fontSize(12).fontWeight(FontWeight.Medium).fontColor(this.downloadTextColor(item, index))
              .width('100%').maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).textAlign(TextAlign.Center)
          }
        }
      }
      .justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
      .position({ x: rect.left + 1.5, y: rect.top + 1.5 })
      .width(Math.max(1, rect.width - 3)).height(Math.max(1, rect.height - 3))
      .padding({ left: 4, right: 4 }).borderRadius(6).clip(true)
      .backgroundColor(this.tileColor(item, index))
      .border({ width: 0.6, color: '#38FFFFFF' })
      .accessibilityText(item.action === 'site' ?
        `${item.name}，上传 ${formatCompactBytes(item.uploaded)}，下载 ${formatCompactBytes(item.downloaded)}` :
        (item.action === 'more' ? `显示更多 ${item.remaining} 个站点` : '收起站点'))
      .onClick(() => {
        if (item.action === 'site') {
          if (this.tooltipVisible && this.tooltipName === item.name) this.closeTooltip();
          else this.showTooltip(item);
        } else {
          this.changeDisplay(item);
        }
      })
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      ForEach(this.displayTiles(), (item: VolumeTile, index: number) => {
        this.tile(item, this.rectFor(index), index)
      }, (item: VolumeTile, index: number) => `${this.displayCount}-${index}-${item.name}`)
      if (this.displayTiles().length === 0) {
        Text('暂无数据').fontSize(14).fontColor(AppTheme.currentTextMuted).width('100%')
          .height(this.chartHeight).textAlign(TextAlign.Center).padding({ top: 80 })
      }
    }
    .width('100%').height(this.chartHeight)
    .onAreaChange((_oldValue: Area, newValue: Area) => {
      const width = Math.max(1, Number(newValue.width));
      if (Math.abs(width - this.layoutWidth) > 0.5) {
        this.layoutWidth = width;
        this.closeTooltip();
      }
    })
  }

  /** squarify 布局算法（对应 Flutter _squarify） */
  private squarify(values: number[], rect: Rect): Rect[] {
    if (values.length === 0) return [];
    if (values.length === 1) return [rect];
    const total = values.reduce((sum, value) => sum + value, 0);
    const area = rect.width * rect.height;
    const areas = values.map(value => value / total * area);
    return this.layout(areas, rect);
  }

  private layout(areas: number[], rect: Rect): Rect[] {
    if (areas.length === 0) return [];
    if (areas.length === 1) return [rect];
    const width = rect.width;
    const height = rect.height;
    if (width <= 0 || height <= 0) return areas.map(() => new Rect(rect.left, rect.top, rect.width, rect.height));
    const shorter = Math.min(width, height);
    let row: number[] = [areas[0]];
    let i = 1;
    while (i < areas.length) {
      const candidate = [...row, areas[i]];
      if (this.worst(candidate, shorter) <= this.worst(row, shorter)) {
        row = candidate;
        i++;
      } else {
        break;
      }
    }
    const rowSum = row.reduce((sum, value) => sum + value, 0);
    const rowRects: Rect[] = [];
    let offset = 0;
    for (const area of row) {
      const fraction = area / rowSum;
      if (width >= height) {
        const cellHeight = height * fraction;
        rowRects.push(new Rect(rect.left, rect.top + offset, rowSum / height, cellHeight));
        offset += cellHeight;
      } else {
        const cellWidth = width * fraction;
        rowRects.push(new Rect(rect.left + offset, rect.top, cellWidth, rowSum / width));
        offset += cellWidth;
      }
    }
    let remaining: Rect;
    if (width >= height) {
      const rowWidth = rowSum / height;
      remaining = new Rect(rect.left + rowWidth, rect.top, Math.max(width - rowWidth, 0), height);
    } else {
      const rowHeight = rowSum / width;
      remaining = new Rect(rect.left, rect.top + rowHeight, width, Math.max(height - rowHeight, 0));
    }
    return [...rowRects, ...this.layout(areas.slice(i), remaining)];
  }

  private worst(row: number[], shorter: number): number {
    if (shorter <= 0) return Number.MAX_VALUE;
    const sum = row.reduce((total, value) => total + value, 0);
    if (sum <= 0) return Number.MAX_VALUE;
    const rowWidth = sum / shorter;
    if (rowWidth <= 0) return Number.MAX_VALUE;
    let worst = 0;
    for (const area of row) {
      const cellLength = area / rowWidth;
      if (cellLength <= 0) continue;
      const ratio = rowWidth > cellLength ? rowWidth / cellLength : cellLength / rowWidth;
      if (ratio > worst) worst = ratio;
    }
    return worst;
  }
}
