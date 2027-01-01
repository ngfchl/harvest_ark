import { window, UIContext, KeyboardAvoidMode } from '@kit.ArkUI';
import { CrossPlatform } from './CrossPlatform';

/**
 * 安全区域工具：获取状态栏、导航栏等系统避让区域高度。
 * 用于沉浸式布局下的页面适配。
 */
export class SafeArea {
  private static statusBarHeight: number = 0;
  private static navigationBarHeight: number = 0;
  private static windowHeight: number = 800;
  private static fullWindowHeight: number = 800;
  private static keyboardHeight: number = 0;
  private static keyboardListening: boolean = false;
  private static nativeContainerMode: boolean = false;

  // FIT_CONTENT 由根节点的自然高度决定，不能再用百分比高度反向依赖 Sheet。
  static get sheetMaxHeight(): number {
    const available = Math.min(SafeArea.windowHeight, SafeArea.fullWindowHeight - SafeArea.keyboardHeight);
    return Math.max(160, available - SafeArea.topPadding - 16);
  }

  // 给固定标题、页签和底部按钮预留空间。较短的内容保持自身高度。
  static sheetBodyHeight(reserved: number = 180): number {
    return Math.max(96, SafeArea.sheetMaxHeight - SafeArea.bottomPadding - reserved);
  }

  private static initialized: boolean = false;

  /** 初始化安全区域（需在 onWindowStageCreate 后调用） */
  static async init(): Promise<void> {
    if (SafeArea.initialized) {
      return;
    }
    try {
      const win = await window.getLastWindow(getContext());
      SafeArea.update(win);
    } catch (e) {
      // 获取失败时使用默认值
      SafeArea.statusBarHeight = 0;
      SafeArea.navigationBarHeight = 0;
      SafeArea.initialized = true;
    }
  }

  static get keyboardInset(): number {
    if (SafeArea.keyboardHeight <= 0) return 0;
    return SafeArea.windowHeight >= SafeArea.fullWindowHeight - 1 ? SafeArea.keyboardHeight : 0;
  }

  static configureKeyboard(context: UIContext, onSystemThemeChange: () => void): void {
    try {
      context.setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
    } catch {}
    if (SafeArea.keyboardListening) return;
    SafeArea.keyboardListening = true;
    CrossPlatform.listenNativeEvents((event: string) => {
      if (event === 'keyboardChange') SafeArea.refreshNativeInsets().catch(() => {});
      if (event === 'systemThemeChange') onSystemThemeChange();
    });
  }

  static updateKeyboardHeight(height: number): void {
    const value = Number.isFinite(height) ? Math.max(0, height) : 0;
    if (Math.abs(value - SafeArea.keyboardHeight) < 0.5) return;
    SafeArea.keyboardHeight = value;
    AppStorage.setOrCreate('safeAreaRevision', Date.now());
  }

  static onInputFocus(): void {
    SafeArea.refreshNativeInsets().catch(() => {});
    setTimeout(() => SafeArea.refreshNativeInsets().catch(() => {}), 120);
    setTimeout(() => SafeArea.refreshNativeInsets().catch(() => {}), 350);
  }

  static onInputBlur(): void {
    setTimeout(() => SafeArea.refreshNativeInsets().catch(() => {}), 120);
  }

  /** ArkUI-X 的 Android/iOS 原生窗口已经避让状态栏和系统手势区。 */
  static useNativeContainer(): void {
    SafeArea.nativeContainerMode = CrossPlatform.hasNativeBridge();
    SafeArea.statusBarHeight = 0;
    SafeArea.navigationBarHeight = 0;
    SafeArea.initialized = true;
    AppStorage.setOrCreate('safeAreaRevision', Date.now());
    SafeArea.refreshNativeInsets().catch(() => {});
  }

  static get nativeContainer(): boolean {
    return SafeArea.nativeContainerMode;
  }

  /** 原生窗口返回实际避让值。Android 普通窗口为 0，iOS 为安全区域高度。 */
  static async refreshNativeInsets(): Promise<void> {
    try {
      const metrics = await CrossPlatform.windowMetrics();
      const top = Math.max(0, Number(metrics['top'] ?? 0) || 0);
      const bottom = Math.max(0, Number(metrics['bottom'] ?? 0) || 0);
      const height = Number(metrics['height'] ?? 0) || 0;
      const keyboard = Math.max(0, Number(metrics['keyboard'] ?? 0) || 0);
      const platform = String(metrics['platform'] ?? '');
      if (platform) AppStorage.setOrCreate('platformName', platform);
      const changed = top !== SafeArea.statusBarHeight || bottom !== SafeArea.navigationBarHeight ||
        Math.abs(keyboard - SafeArea.keyboardHeight) >= 0.5;
      SafeArea.statusBarHeight = top;
      SafeArea.navigationBarHeight = bottom;
      SafeArea.keyboardHeight = keyboard;
      if (height > 0) {
        SafeArea.fullWindowHeight = height;
        if (Math.abs(height - SafeArea.windowHeight) > 0.5) SafeArea.windowHeight = height;
      }
      if (changed || height > 0 && Math.abs(height - SafeArea.windowHeight) > 0.5) {
        AppStorage.setOrCreate('safeAreaRevision', Date.now());
      }
      SafeArea.initialized = true;
    } catch {
      SafeArea.statusBarHeight = 0;
      SafeArea.navigationBarHeight = 0;
      SafeArea.initialized = true;
    }
  }

  /** 以实际布局高度计算弹层上限，避免平台 vp 默认值造成高度偏差。 */
  static setContentHeight(height: number): void {
    if (!Number.isFinite(height) || height <= 0) return;
    if (SafeArea.keyboardHeight <= 0) SafeArea.fullWindowHeight = height;
    if (Math.abs(height - SafeArea.windowHeight) < 0.5) return;
    SafeArea.windowHeight = height;
    AppStorage.setOrCreate('safeAreaRevision', Date.now());
  }

  static update(win: window.Window): void {
    try {
      const system = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const navigation = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      const top = Math.max(0, px2vp(system.topRect.height));
      const bottom = Math.max(0, px2vp(navigation.bottomRect.height));
      const height = px2vp(win.getWindowProperties().windowRect.height);
      if (height === SafeArea.windowHeight && SafeArea.initialized && top === SafeArea.statusBarHeight && bottom === SafeArea.navigationBarHeight) return;
      if (height > 0) SafeArea.windowHeight = height;
      SafeArea.statusBarHeight = top;
      SafeArea.navigationBarHeight = bottom;
      SafeArea.initialized = true;
      AppStorage.setOrCreate('safeAreaRevision', Date.now());
    } catch {
      // 窗口尚未准备好时沿用最近一次避让区域。
    }
  }

  /** 状态栏高度（vp） */
  static get statusBar(): number {
    return SafeArea.statusBarHeight;
  }

  /** 底部导航栏高度（vp） */
  static get navigationBar(): number {
    return SafeArea.navigationBarHeight;
  }

  /** 顶部安全 padding（状态栏 + 一点额外间距） */
  static get topPadding(): number {
    return SafeArea.statusBarHeight + 8;
  }

  /** 底部安全 padding */
  static get bottomPadding(): number {
    return Math.max(SafeArea.navigationBarHeight, 8);
  }

  /** 强制刷新安全区域（窗口变化时调用） */
  static async refresh(): Promise<void> {
    SafeArea.initialized = false;
    await SafeArea.init();
  }
}
