import { AppState } from '../state/AppState';
import { AppTheme } from '../common/AppTheme';

/**
 * 全局视觉组件：渐变背景、毛玻璃卡片、发光按钮等。
 * 对应 Flutter 端 liquid glass / app_surface 设计系统。
 */

/** 页面级渐变背景容器 */
@Builder
export function PageBackground(child: () => void) {
  Column() {
    child()
  }
  .width('100%')
  .height('100%')
  .linearGradient({
    direction: GradientDirection.Bottom,
    colors: [[AppTheme.darkBackground, 0], [AppTheme.background, 0]]
  })
  .backgroundColor(AppTheme.currentBackground)
}

/** 毛玻璃卡片容器：渐变背景 + 细边框 + 柔和阴影 */
@Builder
export function GlassCard(builder: () => void) {
  Column() {
    builder()
  }
  .padding(AppTheme.spaceInner)
  .borderRadius(AppTheme.radiusCard)
  .backgroundColor(AppTheme.currentCardBackground)
  .border({ width: 0.5, color: AppTheme.currentBorder })
  .shadow({
    radius: 8,
    color: '#0A000000',
    offsetY: 2
  })
}

/** 强调色发光按钮 */
@Builder
export function GlowButton(label: string, onClick: () => void) {
  Button(label)
    .fontSize(13)
    .height(40)
    .fontColor('#FFFFFF')
    .linearGradient({
      direction: GradientDirection.RightBottom,
      colors: [['#38BDF8', 0], ['#0EA5E9', 0.5], ['#0284C7', 1]]
    })
    .shadow({
      radius: 12,
      color: '#540EA5E9',
      offsetY: 4
    })
    .onClick(onClick)
    .type(ButtonType.Normal)
    .borderRadius(AppTheme.radiusButton)
}

/** 次级按钮（灰底） */
@Builder
export function SubtleButton(label: string, onClick: () => void) {
  Button(label)
    .fontSize(12)
    .height(44)
    .fontColor(AppTheme.currentTextMuted)
    .backgroundColor(AppTheme.currentSurface)
    .onClick(onClick)
    .type(ButtonType.Normal)
    .borderRadius(AppTheme.radiusButton)
}

/** 章节标题（左侧竖条装饰） */
@Builder
export function SectionTitle(title: string) {
  Row({ space: 8 }) {
    Column()
      .width(3)
      .height(16)
      .borderRadius(2)
      .linearGradient({
        direction: GradientDirection.Bottom,
        colors: [['#38BDF8', 0], ['#0EA5E9', 1]]
      })
    Text(title)
      .fontSize(16)
      .fontWeight(FontWeight.Bold)
      .fontColor(AppTheme.currentTextPrimary)
  }
  .alignSelf(ItemAlign.Start)
}

/** 统计数值渐变文本 */
@Builder
export function GradientValue(value: string, colorStart: string, colorEnd: string) {
  Text(value)
    .fontSize(20)
    .fontWeight(FontWeight.Bold)
    .fontColor(colorStart)
}

/** 状态圆点（带光晕） */
@Builder
export function StatusDot(active: boolean, color: string) {
  Stack() {
    Circle({ width: 14, height: 14 })
      .fill(AppTheme.tint(color, '33'))
    Circle({ width: 8, height: 8 })
      .fill(active ? color : AppTheme.textDisabled)
  }
  .width(14)
  .height(14)
}
