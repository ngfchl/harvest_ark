import { AppState, ThemeState } from '../state/AppState';
import { LengthMetrics } from '@kit.ArkUI';
import { AppTheme } from '../common/AppTheme';
import { ThemeMode, resolveDark } from '../model/ThemeMode';
import {
  ThemeColorOverrides, ThemeColorRole, ThemePalette, ThemeScheme,
  THEME_SCHEME_LABELS, THEME_SCHEMES, readableThemeText
} from '../model/ThemePalette';
import { SafeArea } from '../common/SafeArea';
import { FormHeader } from './FormControls';

@Component
struct ThemeChoices {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  @Prop label: string = '';
  @Prop values: string[] = [];
  @Prop selectedIndex: number = -1;
  @Prop accent: string = AppTheme.currentAccent;
  @Prop foreground: ResourceColor = AppTheme.currentTextPrimary;
  @Prop secondary: ResourceColor = AppTheme.currentTextSecondary;
  @Prop surface: ResourceColor = AppTheme.currentSurface;
  @Prop themeBorder: ResourceColor = AppTheme.currentBorder;
  @Prop radius: number = AppTheme.radiusButton;
  change: (index: number) => void = () => {};

  build() {
    Column({ space: 8 }) {
      Text(this.label).fontSize(14).fontColor(this.secondary).width('100%')
      Row({ space: 5 }) {
        ForEach(this.values, (value: string, index: number) => {
          Button(value, { type: ButtonType.Normal }).layoutWeight(1).height(36).fontSize(13)
            .padding({ left: 2, right: 2 }).borderRadius(this.radius)
            .fontWeight(index === this.selectedIndex ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(index === this.selectedIndex ? readableThemeText(this.accent) : this.foreground)
            .backgroundColor(index === this.selectedIndex ? this.accent : Color.Transparent)
            .responseRegion(AppTheme.touchRegion(36)).onClick(() => this.change(index))
        }, (value: string) => value)
      }.width('100%').padding(4).borderRadius(this.radius)
      .backgroundColor(this.surface).border({ width: 0.5, color: this.themeBorder })
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}

@Component
struct ColorRoleChoices {
  @Prop label: string = '';
  @Prop value: string = '';
  @Prop choices: string[] = [];
  @Prop accent: string = AppTheme.currentAccent;
  @Prop foreground: ResourceColor = AppTheme.currentTextPrimary;
  @Prop secondary: ResourceColor = AppTheme.currentTextSecondary;
  @Prop surface: ResourceColor = AppTheme.currentSurface;
  @Prop themeBorder: ResourceColor = AppTheme.currentBorder;
  @Prop radius: number = AppTheme.radiusButton;
  change: (value: string) => void = () => {};

  build() {
    Column({ space: 7 }) {
      Row() {
        Text(this.label).fontSize(14).fontColor(this.secondary).layoutWeight(1)
        Text(this.value || '自动').fontSize(12).fontColor(this.secondary)
      }.width('100%')
      Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(7), cross: LengthMetrics.vp(7) } }) {
        Button('自动', { type: ButtonType.Normal }).width(62).height(32).fontSize(12)
          .borderRadius(this.radius).fontWeight(this.value === '' ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(this.value === '' ? readableThemeText(this.accent) : this.foreground)
          .backgroundColor(this.value === '' ? this.accent : this.surface)
          .border({ width: 1, color: this.value === '' ? this.accent : this.themeBorder })
          .responseRegion(AppTheme.touchRegion(32)).onClick(() => this.change(''))
        ForEach(this.choices, (color: string) => {
          Button(this.value === color ? '✓' : '').type(ButtonType.Circle).width(32).height(32)
            .backgroundColor(color).fontSize(14).fontColor(readableThemeText(color))
            .border({ width: this.value === color ? 2.5 : 1, color: this.value === color ? this.accent : this.themeBorder })
            .responseRegion(AppTheme.touchRegion(32, 32))
            .accessibilityText(this.label + ' ' + color).onClick(() => this.change(color))
        }, (color: string) => color)
      }.width('100%')
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}

@Component
export struct ThemeSheet {
  close: () => void = () => {};
  appearanceChanged: (radius: number, cardBackground: string) => void = () => {};
  @State mode: ThemeMode = AppState.I.theme.mode;
  @State previewDark: boolean = AppState.I.theme.dark;
  @State accent: string = AppState.I.theme.accent;
  @State radius: number = AppState.I.theme.radius;
  @State spacing: number = AppState.I.theme.spacing;
  @State scheme: ThemeScheme = AppState.I.theme.scheme;
  @State backgroundValue: string = AppState.I.theme.dark ?
    AppState.I.theme.darkColors.background : AppState.I.theme.lightColors.background;
  @State foregroundValue: string = AppState.I.theme.dark ?
    AppState.I.theme.darkColors.foreground : AppState.I.theme.lightColors.foreground;
  @State secondaryValue: string = AppState.I.theme.dark ?
    AppState.I.theme.darkColors.secondary : AppState.I.theme.lightColors.secondary;
  private lightColors: ThemeColorOverrides = AppState.I.theme.lightColors.copy();
  private darkColors: ThemeColorOverrides = AppState.I.theme.darkColors.copy();
  private modes: ThemeMode[] = ['system', 'light', 'dark'];
  private radii: number[] = [0, 8, 14, 20, 28];
  private spaces: number[] = [8, 12, 18];
  private colors: string[] = ['#475569', '#4B5563', '#52525B', '#525252', '#57534E', '#B91C1C',
    '#C2410C', '#B45309', '#A16207', '#4D7C0F', '#15803D', '#047857', '#0F766E', '#0E7490', '#0369A1',
    '#1D4ED8', '#4338CA', '#6D28D9', '#7E22CE', '#A21CAF', '#BE185D', '#BE123C'];
  private names: string[] = ['岩灰', '灰', '锌灰', '中性灰', '石灰', '红', '橙', '琥珀', '黄', '黄绿', '绿',
    '翡翠', '青绿', '青', '天蓝', '蓝', '靛蓝', '紫罗兰', '紫', '品红', '粉', '玫红'];
  private lightBackgrounds: string[] = ['#F8FAFC', '#FFFFFF', '#F7F7F8', '#FAF9F7', '#F4F7FB', '#EEF6FF'];
  private darkBackgrounds: string[] = ['#0D1B2E', '#101012', '#171513', '#111827', '#18181B', '#000000'];
  private lightForegrounds: string[] = ['#0F172A', '#18181B', '#1F2937', '#292524', '#172033'];
  private darkForegrounds: string[] = ['#E2E8F0', '#F8FAFC', '#F4F4F5', '#FFF7ED', '#E0F2FE'];
  private lightSecondaries: string[] = ['#475569', '#52525B', '#57534E', '#4B5563', '#2563EB'];
  private darkSecondaries: string[] = ['#C1D0E0', '#D4D4D8', '#CBD5E1', '#BFDBFE', '#DDD6FE'];

  aboutToAppear(): void {
    this.loadRoleColors();
  }

  private draftTheme(): ThemeState {
    const theme = new ThemeState();
    theme.mode = this.mode;
    theme.dark = this.previewDark;
    theme.accent = this.accent;
    theme.radius = this.radius;
    theme.spacing = this.spacing;
    theme.scheme = this.scheme;
    theme.lightColors = this.lightColors.copy();
    theme.darkColors = this.darkColors.copy();
    return theme;
  }

  private palette(): ThemePalette {
    return AppTheme.paletteFor(this.draftTheme(), this.previewDark);
  }

  private emitPreview(): void {
    this.appearanceChanged(this.radius, this.palette().card);
  }

  private loadRoleColors(): void {
    const colors = this.previewDark ? this.darkColors : this.lightColors;
    this.backgroundValue = colors.background;
    this.foregroundValue = colors.foreground;
    this.secondaryValue = colors.secondary;
  }

  private selectMode(mode: ThemeMode): void {
    this.mode = mode;
    this.previewDark = resolveDark(mode, AppState.I.getSystemDark());
    this.loadRoleColors();
    this.emitPreview();
  }

  private selectScheme(scheme: ThemeScheme): void {
    this.scheme = scheme;
    this.emitPreview();
  }

  private selectAccent(color: string): void {
    this.accent = color;
    this.emitPreview();
  }

  private selectRadius(radius: number): void {
    this.radius = radius;
    this.emitPreview();
  }

  private setRole(role: ThemeColorRole, color: string): void {
    const colors = this.previewDark ? this.darkColors : this.lightColors;
    if (role === 'background') {
      colors.background = color;
      this.backgroundValue = color;
    } else if (role === 'foreground') {
      colors.foreground = color;
      this.foregroundValue = color;
    } else {
      colors.secondary = color;
      this.secondaryValue = color;
    }
    this.emitPreview();
  }

  private resetDefaults(): void {
    this.mode = 'system';
    this.previewDark = resolveDark('system', AppState.I.getSystemDark());
    this.accent = '#0369A1';
    this.radius = 14;
    this.spacing = 12;
    this.scheme = 'neutral';
    this.lightColors = new ThemeColorOverrides();
    this.darkColors = new ThemeColorOverrides();
    this.loadRoleColors();
    this.emitPreview();
  }

  private async save(): Promise<void> {
    const theme = this.draftTheme();
    try {
      await AppState.I.setTheme(theme);
    } catch {
      this.getUIContext().getPromptAction().showToast({ message: '主题保存失败' });
    }
  }

  @Builder
  private preview() {
    Column({ space: 8 }) {
      Row() {
        Text('Harvest').fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.palette().foreground)
        Blank()
        Text('实时预览').fontSize(12).fontColor(readableThemeText(this.accent)).padding(8)
          .backgroundColor(this.accent).borderRadius(this.radius)
      }.width('100%')
      Text('背景、前景、次要文字和卡片表面同步更新').fontSize(12).fontColor(this.palette().secondary).width('100%')
      Row({ space: 8 }) {
        Text('卡片内容').fontSize(13).fontColor(this.palette().foreground).layoutWeight(1)
        Button('主题按钮', { type: ButtonType.Normal }).height(32).fontSize(12).padding({ left: 10, right: 10 })
          .fontColor(readableThemeText(this.accent)).backgroundColor(this.accent).borderRadius(this.radius)
      }.width('100%').padding(8).borderRadius(this.radius).backgroundColor(this.palette().card)
      .border({ width: 1, color: this.palette().border })
    }.width('100%').padding(this.spacing).borderRadius(this.radius).backgroundColor(this.palette().background)
    .border({ width: 1, color: this.palette().border })
  }

  @Builder
  private accentChoices() {
    Column({ space: 8 }) {
      Text('主题色').fontSize(14).fontColor(this.palette().secondary).width('100%')
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.colors, (color: string, index: number) => {
          Button(this.accent === color ? '✓' : '').type(ButtonType.Circle).width(38).height(38)
            .backgroundColor(color).fontSize(18).fontColor(readableThemeText(color)).margin(4)
            .border({ width: this.accent === color ? 2.5 : 1,
              color: this.accent === color ? this.palette().foreground : this.palette().border })
            .accessibilityText(this.names[index]).onClick(() => this.selectAccent(color))
        }, (color: string) => color)
      }
    }.width('100%').alignItems(HorizontalAlign.Start)
  }

  build() {
    Column({ space: 12 }) {
      FormHeader({ title: '主题设置', radius: this.radius, foreground: this.palette().foreground,
        secondary: this.palette().secondary, close: this.close })
      Scroll() {
        Column({ space: 14 }) {
          this.preview()
          ThemeChoices({ label: '深浅色模式', values: ['跟随系统', '浅色', '深色'],
            selectedIndex: this.modes.indexOf(this.mode), accent: this.accent, radius: this.radius,
            foreground: this.palette().foreground, secondary: this.palette().secondary,
            surface: this.palette().surface, themeBorder: this.palette().border,
            change: i => this.selectMode(this.modes[i]) })
          ThemeChoices({ label: '基础色调', values: THEME_SCHEME_LABELS,
            selectedIndex: THEME_SCHEMES.indexOf(this.scheme), accent: this.accent, radius: this.radius,
            foreground: this.palette().foreground, secondary: this.palette().secondary,
            surface: this.palette().surface, themeBorder: this.palette().border,
            change: i => this.selectScheme(THEME_SCHEMES[i]) })
          this.accentChoices()
          ColorRoleChoices({ label: '背景色', value: this.backgroundValue,
            choices: this.previewDark ? this.darkBackgrounds : this.lightBackgrounds, accent: this.accent,
            radius: this.radius, foreground: this.palette().foreground, secondary: this.palette().secondary,
            surface: this.palette().surface, themeBorder: this.palette().border,
            change: value => this.setRole('background', value) })
          ColorRoleChoices({ label: '前景色', value: this.foregroundValue,
            choices: this.previewDark ? this.darkForegrounds : this.lightForegrounds, accent: this.accent,
            radius: this.radius, foreground: this.palette().foreground, secondary: this.palette().secondary,
            surface: this.palette().surface, themeBorder: this.palette().border,
            change: value => this.setRole('foreground', value) })
          ColorRoleChoices({ label: '次要颜色', value: this.secondaryValue,
            choices: this.previewDark ? this.darkSecondaries : this.lightSecondaries, accent: this.accent,
            radius: this.radius, foreground: this.palette().foreground, secondary: this.palette().secondary,
            surface: this.palette().surface, themeBorder: this.palette().border,
            change: value => this.setRole('secondary', value) })
          ThemeChoices({ label: '卡片圆角', values: ['直角', '小圆角', '标准', '圆润', '大圆角'],
            selectedIndex: this.radii.indexOf(this.radius), accent: this.accent, radius: this.radius,
            foreground: this.palette().foreground, secondary: this.palette().secondary,
            surface: this.palette().surface, themeBorder: this.palette().border,
            change: i => this.selectRadius(this.radii[i]) })
          ThemeChoices({ label: '内容间距', values: ['紧凑', '标准', '宽松'],
            selectedIndex: this.spaces.indexOf(this.spacing), accent: this.accent, radius: this.radius,
            foreground: this.palette().foreground, secondary: this.palette().secondary,
            surface: this.palette().surface, themeBorder: this.palette().border,
            change: i => this.spacing = this.spaces[i] })
        }.width('100%').alignItems(HorizontalAlign.Start)
      }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(185) }).align(Alignment.Top)
      Row({ space: 12 }) {
        Button('恢复默认').height(44).layoutWeight(1).fontColor(this.palette().foreground)
          .backgroundColor(this.palette().surface).borderRadius(this.radius).onClick(() => this.resetDefaults())
        Button('应用主题').layoutWeight(1).fontColor(readableThemeText(this.accent))
          .backgroundColor(this.accent).borderRadius(this.radius).onClick(() => this.save())
      }.width('100%')
    }.width('100%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).backgroundColor(this.palette().card)
    .padding({ left: 20, right: 20, top: 8, bottom: SafeArea.bottomPadding + 12 })
  }
}
