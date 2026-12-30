export const MAX_SCREENSHOT_HEIGHT = 16000;
export const MAX_SCREENSHOT_BYTES = 24 * 1024 * 1024;

export class ScreenshotPlan {
  height: number;
  step: number;
  tooLong: boolean;

  constructor(viewport: number, maxOffset: number, scale: number, width: number = 1,
    maxHeight: number = MAX_SCREENSHOT_HEIGHT, maxBytes: number = MAX_SCREENSHOT_BYTES) {
    const safeViewport = Math.max(1, Math.floor(viewport));
    const safeScale = Math.max(0.1, scale);
    const offset = Math.max(0, maxOffset);
    this.height = safeViewport + Math.ceil(offset * safeScale);
    this.step = Math.max(1, Math.floor(safeViewport / safeScale * 0.8));
    this.tooLong = this.height > maxHeight || Math.max(1, width) * this.height * 4 > maxBytes;
  }
}

export function screenshotOffsets(maxOffset: number, step: number): number[] {
  const safeStep = Math.max(1, Math.floor(step));
  const max = Math.max(0, Math.floor(maxOffset));
  const offsets: number[] = [];
  for (let offset = 0; offset < max; offset += safeStep) offsets.push(offset);
  offsets.push(max);
  return offsets;
}

export function copyScreenshotRows(target: Uint8Array, targetWidth: number, targetHeight: number,
  source: Uint8Array, sourceWidth: number, sourceHeight: number, destinationY: number,
  sourceY: number = 0, rows: number = sourceHeight): number {
  if (targetWidth <= 0 || sourceWidth <= 0 || destinationY < 0 || sourceY < 0 || rows <= 0) return 0;
  if (targetWidth !== sourceWidth) throw new Error('截图宽度不一致');
  const sourceStart = Math.max(0, Math.floor(sourceY));
  const targetStart = Math.max(0, Math.floor(destinationY));
  const count = Math.min(Math.floor(rows), sourceHeight - sourceStart, targetHeight - targetStart);
  if (count <= 0) return 0;
  const stride = targetWidth * 4;
  for (let row = 0; row < count; row++) {
    const from = (sourceStart + row) * stride;
    target.set(source.subarray(from, from + stride), (targetStart + row) * stride);
  }
  return count;
}

export function bgraToRgba(source: Uint8Array): Uint8Array {
  const result = new Uint8Array(source.length);
  for (let index = 0; index + 3 < source.length; index += 4) {
    result[index] = source[index + 2];
    result[index + 1] = source[index + 1];
    result[index + 2] = source[index];
    result[index + 3] = source[index + 3];
  }
  return result;
}
