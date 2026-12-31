const test = require('node:test')
const assert = require('node:assert/strict')
const Module = require('node:module')
const load = require('./ark-models.cjs')
const { AiAnswer } = load('Ai')
const { API } = require('../entry/src/main/ets/common/Api.ets')

// Only replace the native SDK boundary. Run Http, including its session and retry logic, unchanged.
const original = Module._load
let createHttp
Module._load = function (id, ...args) {
  if (id === '@kit.NetworkKit') return {http: {
    createHttp: () => createHttp(), RequestMethod: {GET:'GET', POST:'POST'}, HttpDataType:{STRING:1}
  }}
  if (id === '@kit.ArkTS') return {util:{TextDecoder:{create:() => {
    const decoder = new TextDecoder()
    return {decodeToString:(value, options) => decoder.decode(value, options)}
  }}}}
  if (id === '@kit.ArkData' || id === '@kit.BasicServicesKit') return {}
  if (id === '@kit.PerformanceAnalysisKit') return {hilog:{debug(){},error(){},warn(){}}}
  return original.call(this, id, ...args)
}
const { Http, HttpLineStream } = require('../entry/src/main/ets/common/Http.ets')
Module._load = original
const chat = API.AI_CHAT + '/stream'
function client(requestInStream) {
  const events = {}
  return {
    on(name, callback) { events[name] = callback },
    emit(text) {
      const bytes = new TextEncoder().encode(text)
      for (const byte of bytes) events.dataReceive(Uint8Array.of(byte).buffer)
    },
    end() { events.dataEnd() },
    destroyed: 0,
    destroy() { this.destroyed++ },
    requestInStream
  }
}
test.beforeEach(() => {
  Http.beginSession('first')
  Http.setUnauthorizedHandler(async () => { throw Error('unexpected refresh') })
  Http.setExpiredHandler(async () => { throw Error('unexpected expiry') })
})

test('首次响应前停止，即使 SDK 未回调也能结束等待，迟到事件与 401 不重发', async () => {
  const response = Promise.withResolvers()
  let sent = 0
  const req = client(() => { sent++; return response.promise })
  createHttp = () => req
  const stream = new HttpLineStream()
  const lines = []
  const task = Http.postStream(chat, {}, stream, line => lines.push(line))
  stream.cancel()
  await task
  req.emit('event: delta\ndata: {}\n')
  response.resolve(401)
  await new Promise(resolve => setImmediate(resolve))
  assert.deepEqual(lines, [])
  assert.equal(sent, 1)
  assert.equal(req.destroyed, 1)
})

test('分片 UTF-8 还原逐站反馈，接收中切换账号丢弃剩余事件', async () => {
  const req = client(async () => 200)
  createHttp = () => req
  const answer = new AiAnswer()
  const stream = new HttpLineStream()
  const task = Http.postStream(chat,{},stream,line => answer.accept(line))
  req.emit('event: site_search\r\ndata: {"site":"甲","succeed":true,"count":3}\r\n\r\n')
  assert.deepEqual(answer.feedback, ['甲 · 找到 3 条'])
  Http.beginSession('second')
  req.emit('event: done\ndata: {"text":"旧账号"}\n')
  req.end()
  await task
  assert.equal(answer.text, '')
  assert.ok(stream.cancelled)
  assert.equal(req.destroyed, 1)
})

test('已接收 SSE 的提交遇到异常状态不会自动重放', async () => {
  let sent = 0
  createHttp = () => client(async function () {
    sent++
    this.emit('event: delta\ndata: {"content":"片段"}\n')
    return 401
  })
  await assert.rejects(Http.postStream(chat,{},new HttpLineStream(),()=>{}),/可能已经执行/)
  assert.equal(sent,1)
})

test('网络失败保留登录，流中断不自动重试', async () => {
  let sent = 0
  createHttp = () => client(async () => { sent++; throw Error('offline') })
  await assert.rejects(Http.postStream(chat,{},new HttpLineStream(),()=>{}), /offline/)
  assert.equal(sent,1)
})

test('并发 401 合并刷新，二次被拒才退出会话', async () => {
  let refresh = 0, expired = 0
  Http.setUnauthorizedHandler(async () => {
    refresh++
    await new Promise(resolve => setImmediate(resolve))
    Http.setToken('renewed')
    return true
  })
  Http.setExpiredHandler(async () => { expired++ })
  const requests = []
  createHttp = () => ({destroy(){}, async request(_url, options){
    requests.push(options.header.Authorization)
    return options.header.Authorization === 'Bearer first' ? {responseCode:401} : {responseCode:200,result:'{"code":0,"data":[]}'}
  }})
  assert.deepEqual(await Promise.all([Http.get('/one'), Http.get('/two')]), [[],[]])
  assert.equal(refresh,1)
  assert.equal(expired,0)
  assert.deepEqual(requests,['Bearer first','Bearer first','Bearer renewed','Bearer renewed'])
  createHttp = () => ({destroy(){},async request(){return {responseCode:401,result:''}}})
  await assert.rejects(Http.get('/expired'), e => e.statusCode === 401)
  assert.equal(expired,1)
  assert.equal(refresh,2)
})

test('账号切换期间的旧请求不交付数据或触发新账号刷新', async () => {
  for (const responseCode of [200,401]) {
    const response = Promise.withResolvers()
    createHttp = () => ({destroy(){},request:()=>response.promise})
    const task = Http.get('/old')
    Http.beginSession('next')
    response.resolve({responseCode,result:'{}'})
    await assert.rejects(task,/账号已切换/)
  }
})
