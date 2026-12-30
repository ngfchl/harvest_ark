import { drawing } from '@kit.ArkGraphics2D';
import { LengthMetrics } from '@kit.ArkUI';
import { AppState, ThemeState } from '../state/AppState';
import { ThemePalette, readableThemeAccent, resolveThemePalette } from '../model/ThemePalette';

/**
 * 全局主题色板常量，对应 Flutter 端 core/theme/app_theme.dart 的色彩系统。
 * 所有页面应优先引用此处的常量，避免硬编码颜色值。
 */
export class AppTheme {
  // 主强调色（sky blue）
  static readonly accent = '#0EA5E9';
  static get onAccent(): string {
    return AppTheme.currentPalette.onAccent;
  }
  static readonly touchTarget = 44;
  static get accentLight(): string {
    return AppTheme.tint(AppTheme.currentAccent, '1A');
  }

  static iconColorFilter(color: string): drawing.ColorFilter {
    const rgb = Number.parseInt(color.replace('#', '').slice(-6), 16);
    return drawing.ColorFilter.createBlendModeColorFilter({
      alpha: 255,
      red: (rgb >> 16) & 255,
      green: (rgb >> 8) & 255,
      blue: rgb & 255
    }, drawing.BlendMode.SRC_IN);
  }

  // ArkUI 的透明度在 RGB 前面（#AARRGGBB）。
  static tint(color: string, alpha: string): string {
    return /^#(?:[\da-f]{6}|[\da-f]{8})$/i.test(color) ? `#${alpha}${color.slice(-6)}` : color;
  }

  static get navigationAccent(): string {
    return readableThemeAccent(AppTheme.currentAccent, AppTheme.currentPalette.card);
  }

  static get navigationInactiveColor(): string {
    return AppTheme.currentPalette.secondary;
  }

  static get navigationGlassBackground(): string {
    return AppTheme.tint(AppTheme.currentPalette.card, AppState.I.theme.dark ? 'A0' : 'BD');
  }

  static get navigationGlassBorder(): string {
    return AppTheme.tint(AppTheme.currentPalette.border, AppState.I.theme.dark ? 'B0' : 'E0');
  }

  static get navigationGlassHighlight(): string {
    return AppTheme.tint(AppTheme.currentPalette.foreground, AppState.I.theme.dark ? '28' : '18');
  }

  static get currentSurface(): string {
    return AppTheme.currentPalette.surface;
  }
  static readonly accentMedium = '#330EA5E9';

  // 语义色
  static get success(): string {
    return AppState.I.theme.dark ? '#4ADE80' : '#15803D';
  }
  static get successLight(): string {
    return AppTheme.tint(AppTheme.success, '1A');
  }
  static get danger(): string {
    return AppState.I.theme.dark ? '#FB7185' : '#BE123C';
  }
  static get dangerLight(): string {
    return AppTheme.tint(AppTheme.danger, '1A');
  }
  static get warning(): string {
    return AppState.I.theme.dark ? '#FBBF24' : '#B45309';
  }
  static get warningLight(): string {
    return AppTheme.tint(AppTheme.warning, '1A');
  }
  static get info(): string {
    return AppTheme.navigationAccent;
  }
  static get violet(): string {
    return AppState.I.theme.dark ? '#C4B5FD' : '#6D28D9';
  }
  static readonly cyan = '#22D3EE';
  static readonly orange = '#F97316';

  // 中性色（浅色模式）
  static readonly textPrimary = '#0F172A';
  static readonly textSecondary = '#475569';
  static readonly textMuted = '#64748B';
  static get textDisabled(): string {
    return AppState.I.theme.dark ? '#8094AD' : '#94A3B8';
  }
  static readonly border = '#E2E8F0';
  static readonly borderLight = '#F1F5F9';
  static readonly background = '#F8FAFC';
  static readonly cardBackground = '#FFFFFF';
  static readonly surfaceMuted = '#F1F5F9';
  static readonly surfaceHover = '#F8FAFC';
  static readonly divider = '#201F2937';

  // 中性色（深色模式）
  static readonly darkTextPrimary = '#E2E8F0';
  static readonly darkTextSecondary = '#88A4C4';
  static readonly darkTextMuted = '#9FB4CC';
  static readonly darkBorder = '#1E3A5F';
  static readonly darkBackground = '#0D1B2E';
  static readonly darkCardBackground = '#10243B';
  static readonly darkSurfaceMuted = '#1E293B';
  static readonly darkChipBackground = '#172F47';
  static readonly darkChipBorder = '#45617D';

  // 下载器类型色
  static readonly qbittorrent = '#0EA5E9';
  static readonly transmission = '#F97316';

  // ═══════════════════════════════════════════
  //  视觉质感 token（对应 Flutter 端 liquid glass / shadow 设计）
  // ═══════════════════════════════════════════

  // 渐变定义（方向：topLeft → bottomRight）
  static readonly gradientAccent = 'linear-gradient(135deg, #38BDF8 0%, #0EA5E9 50%, #0284C7 100%)';
  static readonly gradientSuccess = 'linear-gradient(135deg, #4ADE80 0%, #22C55E 100%)';
  static readonly gradientDanger = 'linear-gradient(135deg, #FB7185 0%, #E11D48 100%)';
  static readonly gradientWarning = 'linear-gradient(135deg, #FBBF24 0%, #F59E0B 100%)';
  static readonly gradientViolet = 'linear-gradient(135deg, #A78BFA 0%, #8B5CF6 100%)';
  static readonly gradientCard = 'linear-gradient(180deg, #FFFFFF 0%, #F8FAFC 100%)';
  static readonly gradientDarkCard = 'linear-gradient(180deg, #10243B 0%, #0D1B2E 100%)';
  static readonly gradientGlass = 'linear-gradient(135deg, #4DFFFFFF 0%, #14FFFFFF 52%, #140EA5E9 100%)';
  static readonly gradientGlassDark = 'linear-gradient(135deg, #2EFFFFFF 0%, #1410243B 52%, #2422D3EE 100%)';
  static readonly gradientPageLight = 'linear-gradient(180deg, #F8FAFC 0%, #F1F5F9 100%)';
  static readonly gradientPageDark = 'linear-gradient(180deg, #0D1B2E 0%, #0A1628 100%)';

  // 阴影定义
  static readonly shadowCard = '0 2px 8px #0A000000, 0 1px 2px #05000000';
  static readonly shadowCardHover = '0 8px 24px #14000000, 0 2px 6px #08000000';
  static readonly shadowNavBar = '0 10px 24px #26000000, 0 2px 6px #12000000';
  static readonly shadowNavBarDark = '0 10px 24px #66000000, 0 2px 6px #26000000';
  static readonly shadowGlow = '0 0 8px #540EA5E9';
  static readonly shadowGlowDark = '0 0 8px #5422D3EE';

  // 玻璃态边框高光
  static readonly glassHighlight = '#85FFFFFF';
  static readonly glassHighlightDark = '#59FFFFFF';

  // 圆角规范
  static get radiusCard(): number {
    return AppState.I.theme.radius;
  }
  static readonly radiusChip = 4;
  static get radiusButton(): number {
    return AppTheme.radiusCard;
  }
  static readonly radiusPanel = 10;
  static get radiusSheet(): number {
    return AppTheme.radiusCard;
  }
  static get sheetRadius(): LengthMetrics {
    return LengthMetrics.vp(AppTheme.radiusSheet);
  }
  static sheetRadiusFor(radius: number): LengthMetrics {
    return LengthMetrics.vp(radius);
  }

  // 间距规范
  static readonly spaceCard = 10;
  static get spaceInner(): number {
    return AppState.I.theme.spacing;
  }
  static readonly spacePage = 16;

  // 按钮高度
  static readonly heightPrimaryButton = 44;
  static readonly heightCardButton = 28;
  static readonly heightToolbar = 40;
  static readonly heightNavBar = 58;

  /** 当前生效的完整配色。背景、前景和次要颜色均由同一模型派生。 */
  static get currentPalette(): ThemePalette {
    const theme = AppState.I.theme;
    return AppTheme.paletteFor(theme, theme.dark);
  }

  static paletteFor(theme: ThemeState, dark: boolean): ThemePalette {
    const colors = dark ? theme.darkColors : theme.lightColors;
    return resolveThemePalette(theme.accent, dark, theme.scheme, colors);
  }

  /** 根据当前主题返回强调色 */
  static get currentAccent(): string {
    return AppState.I.theme.accent;
  }

  /** 当前主题的操作与卡片阴影 */
  static get currentShadow(): string {
    return AppState.I.theme.dark ? '#40000000' : '#0A000000';
  }

  /** 将控件点击区域扩展到至少 44 vp，不改变原有显示尺寸 */
  static touchRegion(height: number, width?: number): Rectangle {
    const targetHeight = Math.max(AppTheme.touchTarget, height);
    if (width !== undefined) {
      const targetWidth = Math.max(AppTheme.touchTarget, width);
      return {
        x: -(targetWidth - width) / 2,
        y: -(targetHeight - height) / 2,
        width: targetWidth,
        height: targetHeight
      };
    }
    return {
      x: 0,
      y: -(targetHeight - height) / 2,
      width: '100%',
      height: targetHeight
    };
  }

  /** 根据当前主题返回卡片背景色 */
  static get currentCardBackground(): string {
    return AppTheme.currentPalette.card;
  }

  /** 根据当前主题返回页面背景色 */
  static get currentBackground(): string {
    return AppTheme.currentPalette.background;
  }

  /** 根据当前主题返回主文本色 */
  static get currentTextPrimary(): string {
    return AppTheme.currentPalette.foreground;
  }

  /** 根据当前主题返回次文本色 */
  static get currentTextSecondary(): string {
    return AppTheme.currentPalette.secondary;
  }

  /** 根据当前主题返回边框色 */
  static get currentBorder(): string {
    return AppTheme.currentPalette.border;
  }

  /** 根据当前主题返回静音文本色 */
  static get currentTextMuted(): string {
    return AppTheme.currentPalette.muted;
  }

  /** 搜索 Chip 的未选中态。深色模式使用主文字和独立表面，保证站点名称清晰。 */
  static get chipText(): string {
    return AppState.I.theme.dark ? AppTheme.currentPalette.foreground : AppTheme.currentPalette.secondary;
  }
  static get chipBackground(): string {
    return AppState.I.theme.dark ? AppTheme.currentPalette.surface : AppTheme.currentPalette.background;
  }
  static get chipBorder(): string {
    return AppTheme.currentPalette.border;
  }

  /** 当前主题卡片渐变 */
  static get currentCardGradient(): string {
    const palette = AppTheme.currentPalette;
    return `linear-gradient(180deg, ${palette.card} 0%, ${palette.surface} 100%)`;
  }

  /** 当前主题页面渐变 */
  static get currentPageGradient(): string {
    const palette = AppTheme.currentPalette;
    return `linear-gradient(180deg, ${palette.background} 0%, ${palette.surface} 100%)`;
  }

  /** 当前主题玻璃态渐变 */
  static get currentGlassGradient(): string {
    const palette = AppTheme.currentPalette;
    return `linear-gradient(135deg, ${AppTheme.tint(palette.card, 'E6')} 0%, ${AppTheme.tint(palette.surface, 'B3')} 52%, ${AppTheme.tint(AppTheme.navigationAccent, '14')} 100%)`;
  }

  /** 当前主题导航栏阴影 */
  static get currentNavBarShadow(): string {
    return AppState.I.theme.dark ? AppTheme.shadowNavBarDark : AppTheme.shadowNavBar;
  }

  /** 当前主题发光阴影 */
  static get currentGlowShadow(): string {
    return `0 0 8px ${AppTheme.tint(AppTheme.currentAccent, '54')}`;
  }

  /** 当前主题玻璃高光色 */
  static get currentGlassHighlight(): string {
    return AppTheme.tint(AppTheme.currentPalette.foreground, AppState.I.theme.dark ? '3D' : '48');
  }

  /** 当前主题玻璃卡片底色（半透明，配合背景模糊实现毛玻璃） */
  static get currentGlassCardBackground(): string {
    return AppTheme.tint(AppTheme.currentPalette.card, AppState.I.theme.dark ? '96' : 'BD');
  }
}