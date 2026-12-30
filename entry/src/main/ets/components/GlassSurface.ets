import { AppState } from '../state/AppState';
import { AppTheme } from '../common/AppTheme';

@Component
export struct GlassSurface {
  @Prop cornerRadius: number = AppTheme.radiusCard;
  @Prop highlightInset: number = 6;
  @Prop pressed: boolean = false;
  @BuilderParam body: () => void = this.emptyBody;

  @Builder
  private emptyBody() {
  }

  @Builder
  private glassHighlights() {
    Column()
      .width('100%')
      .height('100%')
      .borderRadius(this.cornerRadius)
      .linearGradient({
        angle: 125,
        colors: [
          [AppState.I.theme.dark ? '#20FFFFFF' : '#70FFFFFF', 0],
          [Color.Transparent, 0.34],
          [Color.Transparent, 0.62],
          [AppTheme.tint(AppTheme.navigationAccent, AppState.I.theme.dark ? '16' : '12'), 1]
        ]
      })
    Column()
      .width('74%')
      .height(1)
      .borderRadius(1)
      .backgroundColor(AppTheme.navigationGlassHighlight)
      .position({ x: '13%', y: this.highlightInset })
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      this.glassHighlights()
      Column()
        .width('100%')
        .height('100%')
        .borderRadius(this.cornerRadius)
        .backgroundColor(AppTheme.tint(AppTheme.navigationAccent, AppState.I.theme.dark ? '24' : '1C'))
        .border({ width: 1, color: AppTheme.tint(AppTheme.navigationAccent, '48') })
        .opacity(this.pressed ? 1 : 0)
        .animation({ duration: 160, curve: Curve.EaseOut })
      this.body()
    }
    .width('100%')
    .height('100%')
    .backgroundEffect({
      radius: 28,
      saturation: 1.28,
      brightness: AppState.I.theme.dark ? 1.08 : 1.02,
      color: AppTheme.navigationGlassBackground,
      adaptiveColor: AdaptiveColor.DEFAULT,
      inactiveColor: AppTheme.navigationGlassBackground
    })
    .borderRadius(this.cornerRadius)
    .clip(true)
    .border({ width: 0.8, color: AppTheme.navigationGlassBorder })
    .shadow({
      radius: 22,
      color: AppState.I.theme.dark ? '#70000000' : '#280F172A',
      offsetY: 8
    })
    .shadow({
      radius: 6,
      color: AppState.I.theme.dark ? '#30000000' : '#100F172A',
      offsetY: 2
    })
  }
}
