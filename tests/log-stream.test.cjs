const test = require('node:test')
const assert = require('node:assert/strict')
const { mergeLogs, logKey, logRetryDelay, LOG_RETRY_LIMIT } = require('./ark-models.cjs')('LogStream')

test('log merging keeps persisted IDs and distinct transient sequence IDs', () => {
  const a = { id: 1, sequence: 0, text: 'same' }
  const b = { id: 0, sequence: 3, text: 'same' }
  const c = { id: 0, sequence: 4, text: 'same' }
  assert.deepEqual(mergeLogs([a, b], [a, b, c]), [a, b, c])
  assert.deepEqual(mergeLogs([c], [a, b], true), [a, b, c])
  assert.notEqual(logKey(b), logKey(c))
})

test('reconnection uses limited exponential backoff', () => {
  assert.deepEqual(Array.from({ length: LOG_RETRY_LIMIT }, (_, i) => logRetryDelay(i + 1)),
    [1000, 2000, 4000, 8000, 16000])
  assert.equal(logRetryDelay(LOG_RETRY_LIMIT + 1), -1)
})
