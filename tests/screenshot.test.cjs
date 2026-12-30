const test = require('node:test')
const assert = require('node:assert/strict')
const { ScreenshotPlan, screenshotOffsets, copyScreenshotRows, bgraToRgba } = require('./ark-models.cjs')('Screenshot')

test('长截图按视口和真实滚动偏移规划，超高或超内存明确拒绝', () => {
  const plan = new ScreenshotPlan(1000, 4000, 1)
  assert.equal(plan.height, 5000)
  assert.equal(plan.step, 800)
  assert.equal(plan.tooLong, false)
  assert.equal(new ScreenshotPlan(5000, 0, 1, 1000).tooLong, false)
  assert.equal(new ScreenshotPlan(1000, 20000, 1).tooLong, true)
  assert.equal(new ScreenshotPlan(10000, 0, 1, 10000, 16000, 1024).tooLong, true)
})

test('截图步进包含顶部和精确底部，短内容只有一屏', () => {
  assert.deepEqual(screenshotOffsets(1601, 800), [0, 800, 1600, 1601])
  assert.deepEqual(screenshotOffsets(0, 800), [0])
  assert.deepEqual(screenshotOffsets(-1, 0), [0])
})

test('BGRA 行拼接保留像素并裁剪重叠与底部', () => {
  const target = new Uint8Array(8 * 4 * 4)
  const source = new Uint8Array(8 * 4 * 3).fill(7)
  assert.equal(copyScreenshotRows(target, 8, 4, source, 8, 3, 2), 2)
  assert.deepEqual(Array.from(target.slice(0, 64)), Array(64).fill(0))
  assert.deepEqual(Array.from(target.slice(64)), Array(64).fill(7))
  assert.throws(() => copyScreenshotRows(target, 8, 4, source, 7, 3, 0), /宽度不一致/)
})


test('BGRA 转 RGBA 不丢失透明度', () => {
  assert.deepEqual(Array.from(bgraToRgba(new Uint8Array([1, 2, 3, 4, 5, 6, 7, 8]))), [3, 2, 1, 4, 7, 6, 5, 8])
})
