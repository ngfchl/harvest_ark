import { window } from '@kit.ArkUI';

/**
 * 安全区域工具：获取状态栏、导航栏等系统避让区域高度。
 * 用于沉浸式布局下的页面适配。
 */
export class SafeArea {
  private static statusBarHeight: number = 40;
  private static navigationBarHeight: number = 20;
  private static windowHeight: number = 800;

  // FIT_CONTENT 由根节点的自然高度决定，不能再用百分比高度反向依赖 Sheet。
  static get sheetMaxHeight(): number {
    return Math.max(160, SafeArea.windowHeight - SafeArea.topPadding - 16);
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
      SafeArea.statusBarHeight = 40;
      SafeArea.navigationBarHeight = 20;
      SafeArea.initialized = true;
    }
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