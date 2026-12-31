const test = require('node:test')
const assert = require('node:assert/strict')
const Module = require('node:module')
require('./ark-models.cjs')

const sockets = []
const cleanup = new Set()
class Socket {
  handlers = {}
  sent = []
  closed = 0
  url = ''
  on(name, handler) { this.handlers[name] = handler }
  emit(name, ...values) { this.handlers[name]?.(...values) }
  connect(url, callback) { this.url = url; this.connectCallback = callback }
  send(value, callback) { this.sent.push(JSON.parse(value)); callback() }
  close(options, callback) { this.closed++; callback() }
}
const originalLoad = Module._load
Module._load = function(id, ...args) {
  if (id === '@kit.NetworkKit') return { webSocket: { createWebSocket: () => {
    const socket = new Socket(); sockets.push(socket); return socket
  } } }
  if (id === './AppConfig') return { AppConfig: { baseUrl: 'http://127.0.0.1:5173' } }
  if (id === '../state/AppState') return { AppState: { I: { auth: { accessToken: 'a+b' } } } }
  if (id === './Http') return { Http: {
    addSessionCleanup: fn => cleanup.add(fn), removeSessionCleanup: fn => cleanup.delete(fn)
  } }
  if (id === './Logger') return { Logger: { warn() {}, info() {} } }
  return originalLoad.call(this, id, ...args)
}
const { WsClient } = require('../entry/src/main/ets/common/WsClient.ets')
Module._load = originalLoad

function clock(t, start = 1000) {
  const realNow = Date.now, realSetTimeout = global.setTimeout, realClearTimeout = global.clearTimeout
  let now = start, id = 0
  const timers = new Map()
  Date.now = () => now
  global.setTimeout = fn => { const key = ++id; timers.set(key, fn); return key }
  global.clearTimeout = key => timers.delete(key)
  t.after(() => {
    Date.now = realNow
    global.setTimeout = realSetTimeout
    global.clearTimeout = realClearTimeout
  })
  return { set(value) { now = value }, run() {
    const pending = Array.from(timers.values()); timers.clear(); pending.forEach(fn => fn())
  }, count: () => timers.size }
}
function opened(index = sockets.length - 1) {
  const socket = sockets[index]
  socket.connectCallback()
  socket.emit('open')
  return socket
}

test('连接携带当前令牌和订阅参数，拒绝畸形及错误码帧', t => {
  const time = clock(t)
  sockets.length = 0
  const client = new WsClient(), received = [], status = []
  client.connect('/ws', value => received.push(value), 4, 2, value => status.push(value))
  const socket = opened()
  assert.equal(socket.url, 'ws://127.0.0.1:5173/ws?token=a%2Bb')
  assert.deepEqual(socket.sent, [{ interval: 4, downloader_id: 2 }])
  assert.equal(client.isConnected, true)
  socket.emit('message', null, '{broken')
  socket.emit('message', null, JSON.stringify({ code: 1, data: { name: '错误' } }))
  assert.equal(received.length, 0)
  socket.emit('message', null, JSON.stringify({ code: 0, data: { name: '正常' } }))
  assert.deepEqual(received, [{ name: '正常' }])
  assert.deepEqual(status, [true])
  client.disconnect()
  assert.equal(cleanup.size, 0)
  assert.equal(time.count(), 0)
})

test('静默 18 秒重新订阅，旧连接及旧消息不会覆盖新状态', t => {
  const time = clock(t)
  sockets.length = 0
  const client = new WsClient(), received = [], status = []
  client.connect('/ws', value => received.push(value), 2, 1, value => status.push(value))
  const first = opened()
  time.set(18999)
  assert.equal(client.reconnectIfSilent(18000), false)
  first.emit('message', null, JSON.stringify({ code: 0, data: { id: 1 } }))
  assert.equal(client.reconnectIfSilent(18000), false)
  time.set(37000)
  assert.equal(client.reconnectIfSilent(18000), true)
  assert.equal(first.closed, 1)
  assert.equal(client.isConnected, false)
  assert.deepEqual(status, [true, false])
  time.run()
  const second = opened()
  first.emit('message', null, JSON.stringify({ code: 0, data: { id: 2 } }))
  first.emit('close')
  assert.equal(client.isConnected, true)
  assert.deepEqual(received, [{ id: 1 }])
  assert.equal(sockets.length, 2)
  assert.deepEqual(second.sent, [{ interval: 2, downloader_id: 1 }])
  client.disconnect()
  second.emit('message', null, JSON.stringify({ code: 0, data: { id: 3 } }))
  assert.equal(received.length, 1)
})

test('断线后只保留一个重试，断开页面和切换会话都会取消重连', t => {
  const time = clock(t)
  sockets.length = 0
  const client = new WsClient(), status = []
  client.connect('/ws', () => {}, 2, 0, value => status.push(value))
  const first = opened()
  first.emit('error')
  first.emit('close')
  assert.equal(time.count(), 1)
  time.run()
  assert.equal(sockets.length, 2)
  opened()
  const second = sockets[1]
  second.emit('close')
  assert.equal(time.count(), 1)
  const endSession = Array.from(cleanup)[0]
  endSession()
  assert.equal(time.count(), 0)
  assert.equal(cleanup.size, 0)
  assert.equal(client.isConnected, false)
  assert.deepEqual(status, [true, false, true, false])
})
