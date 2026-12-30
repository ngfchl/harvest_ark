import { common } from '@kit.AbilityKit';
import { fileIo as fs, picker } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { fileUri } from '@kit.CoreFileKit';
import { systemShare } from '@kit.ShareKit';
import { Logger } from './Logger';
import { MAX_SCREENSHOT_HEIGHT, MAX_SCREENSHOT_BYTES, ScreenshotPlan, screenshotOffsets, copyScreenshotRows, bgraToRgba } from '../model/Screenshot';

export class ScreenshotTarget {
  id: string;
  scroller: Scroller;

  constructor(id: string, scroller: Scroller) {
    this.id = id;
    this.scroller = scroller;
  }
}

export class ScreenshotCapture {
  bitmap: image.PixelMap;

  constructor(bitmap: image.PixelMap) {
    this.bitmap = bitmap;
  }
}

export class ScreenshotService {
  private static targets: Map<number, ScreenshotTarget> = new Map();
  private static capturing: boolean = false;

  static register(page: number, target: ScreenshotTarget): void {
    ScreenshotService.targets.set(page, target);
  }

  static unregister(page: number, target: ScreenshotTarget): void {
    if (ScreenshotService.targets.get(page) === target) ScreenshotService.targets.delete(page);
  }

  static target(page: number): ScreenshotTarget | undefined {
    return ScreenshotService.targets.get(page);
  }

  static busy(): boolean {
    return ScreenshotService.capturing;
  }

  private static async waitFrame(): Promise<void> {
    await new Promise<void>(resolve => setTimeout(resolve, 120));
  }

  private static async snapshot(context: UIContext, target: ScreenshotTarget, scale: number = 1): Promise<image.PixelMap> {
    return context.getComponentSnapshot().get(target.id, { scale: scale, waitUntilRenderFinished: true });
  }

  static async capture(context: UIContext, target: ScreenshotTarget, background: string): Promise<ScreenshotCapture> {
    if (ScreenshotService.capturing) throw new Error('已有截图正在进行');
    ScreenshotService.capturing = true;
    let result: image.PixelMap | null = null;
    let original = 0;
    try {
      await ScreenshotService.waitFrame();
      original = target.scroller.currentOffset().yOffset;
      target.scroller.scrollEdge(Edge.Bottom, { velocity: 0 });
      await ScreenshotService.waitFrame();
      const maxOffset = Math.max(0, target.scroller.currentOffset().yOffset);
      target.scroller.scrollTo({ yOffset: 0, xOffset: 0, animation: false });
      await ScreenshotService.waitFrame();
      let first = await ScreenshotService.snapshot(context, target);
      let info = await first.getImageInfo();
      const viewport = info.size.height;
      const component = context.getComponentUtils().getRectangleById(target.id);
      const viewportVp = Math.max(1, context.px2vp(component.size.height));
      let scale = viewport / viewportVp;
      const estimatedHeight = viewport + maxOffset * scale;
      const memoryScale = Math.sqrt(MAX_SCREENSHOT_BYTES * 0.85 / (info.size.width * estimatedHeight * 4));
      const heightScale = (MAX_SCREENSHOT_HEIGHT * 0.95 - viewport) / Math.max(1, maxOffset * scale);
      const outputScale = Math.max(0.5, Math.min(1, memoryScale, heightScale));
      if (outputScale < 0.99) {
        first.release();
        first = await ScreenshotService.snapshot(context, target, outputScale);
        info = await first.getImageInfo();
        scale = info.size.height / viewportVp;
      }
      const plan = new ScreenshotPlan(info.size.height, maxOffset, scale, info.size.width);
      Logger.info('截图尺寸：' + info.size.width + '×' + info.size.height + '，最大偏移 ' + maxOffset + '，计划高度 ' + plan.height + '，倍率 ' + outputScale);
      if (plan.tooLong) {
        first.release();
        throw new Error('页面过长，请减少筛选结果或隐藏部分卡片后重试');
      }
      const pixels = new Uint8Array(info.size.width * plan.height * 4);
      const rgb = Number.parseInt(background.replace('#', '').slice(-6), 16);
      const red = (rgb >> 16) & 255;
      const green = (rgb >> 8) & 255;
      const blue = rgb & 255;
      for (let index = 0; index < pixels.length; index += 4) {
        pixels[index] = blue;
        pixels[index + 1] = green;
        pixels[index + 2] = red;
        pixels[index + 3] = 255;
      }
      const options: image.InitializationOptions = {
        size: { width: info.size.width, height: plan.height },
        srcPixelFormat: image.PixelMapFormat.RGBA_8888,
        pixelFormat: image.PixelMapFormat.RGBA_8888,
        editable: true
      };
      const rgba = bgraToRgba(pixels);
      result = await image.createPixelMap(rgba.buffer as ArrayBuffer, options);
      let shot: image.PixelMap | null = first;
      try {
        for (const offset of screenshotOffsets(maxOffset, plan.step)) {
          if (offset > 0) {
            shot.release();
            shot = null;
            target.scroller.scrollTo({ yOffset: offset, xOffset: 0, animation: false });
            await ScreenshotService.waitFrame();
            shot = await ScreenshotService.snapshot(context, target, outputScale);
          }
          const shotInfo = await shot.getImageInfo();
          const buffer = new ArrayBuffer(shotInfo.size.width * shotInfo.size.height * 4);
          await shot.readPixelsToBuffer(buffer);
          const actualOffset = target.scroller.currentOffset().yOffset;
          const destinationY = Math.round(actualOffset * scale);
          const rows = copyScreenshotRows(pixels, info.size.width, plan.height, new Uint8Array(buffer),
            shotInfo.size.width, shotInfo.size.height, destinationY);
          if (!rows) throw new Error('截图内容为空');
        }
        const rgba = bgraToRgba(pixels);
        await result.writePixels({ pixels: rgba.buffer as ArrayBuffer, offset: 0,
          stride: info.size.width * 4, region: { size: { width: info.size.width, height: plan.height }, x: 0, y: 0 } });
      } finally {
        shot?.release();
      }
      const capture = new ScreenshotCapture(result);
      result = null;
      return capture;
    } finally {
      target.scroller.scrollTo({ yOffset: original ?? 0, xOffset: 0, animation: false });
      await ScreenshotService.waitFrame();
      result?.release();
      ScreenshotService.capturing = false;
    }
  }

  static async save(context: common.UIAbilityContext, capture: ScreenshotCapture): Promise<string> {
    Logger.info('开始编码长截图 PNG');
    const buffer = await image.createImagePacker().packing(capture.bitmap, {
      format: 'image/png', quality: 100
    });
    await fs.mkdir(context.cacheDir + '/screenshots', true).catch(() => {});
    const cacheFile = await fs.open(context.cacheDir + '/screenshots/Harvest-last.png',
      fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
    try {
      let cached = 0;
      while (cached < buffer.byteLength) {
        cached += await fs.write(cacheFile.fd, cached ? buffer.slice(cached) : buffer);
      }
      await fs.fsync(cacheFile.fd);
    } finally {
      await fs.close(cacheFile);
    }
    const name = 'Harvest-' + new Date().toISOString().slice(0, 19).replace(/:/g, '-') + '.png';
    const documentPicker = new picker.DocumentViewPicker(context);
    const options = new picker.DocumentSaveOptions();
    options.newFileNames = [name];
    options.fileSuffixChoices = ['.png'];
    const uris = await documentPicker.save(options);
    if (!uris.length) return '';
    const file = await fs.open(uris[0], fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    try {
      let written = 0;
      while (written < buffer.byteLength) {
        const count = await fs.write(file.fd, written ? buffer.slice(written) : buffer);
        if (!count) throw new Error('截图未写入完成');
        written += count;
      }
      await fs.fsync(file.fd);
      await fs.mkdir(context.cacheDir + '/screenshots', true).catch(() => {});
      await fs.copyFile(file.fd, context.cacheDir + '/screenshots/Harvest-saved.png').catch(() => {});
      return uris[0];
    } finally {
      await fs.close(file);
    }
  }

  static async share(context: common.UIAbilityContext, path: string): Promise<void> {
    if (!path) throw new Error('请先保存截图');
    const directory = context.cacheDir + '/screenshots';
    await fs.mkdir(directory, true).catch(() => {});
    const localPath = directory + '/Harvest-share.png';
    const source = await fs.open(path, fs.OpenMode.READ_ONLY);
    try {
      await fs.copyFile(source.fd, localPath);
    } finally {
      await fs.close(source);
    }
    const data = new systemShare.SharedData({
      utd: 'general.png', uri: fileUri.getUriFromPath(localPath),
      title: 'Harvest 长截图', label: 'IMAGE'
    });
    const controller = new systemShare.ShareController(data);
    await controller.show(context, {});
  }
}
