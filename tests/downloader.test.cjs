const test = require('node:test')
const assert = require('node:assert/strict')
const load = require('./ark-models.cjs')
const { Downloader, DownloaderInfo } = load('Models')
const { downloaderFlag, downloaderSummary, downloaderTotalSpeed, DownloaderStatus } = load('DownloaderStatus')

const clients = [
  Downloader.fromJson({name:'Q-A',id:1,category:'Qb',brush:false,password:'placeholder'}),
  Downloader.fromJson({name:'B',id:2,category:'Tr',brush:1}),
  Downloader.fromJson({name:'C',id:3,is_active:false,brush:false})
]
test('辅种开关与 brush 反向，快捷修改只提交单字段，不带密码',()=>{
  assert.equal(clients[0].password,'')
  assert.equal(downloaderSummary(clients),'全部 3  ·  启用 2  ·  辅种 2')
  assert.deepEqual(downloaderFlag(clients[0],false),{brush:true})
  assert.deepEqual(downloaderFlag(clients[1],false),{brush:false})
  assert.deepEqual(downloaderFlag(clients[2],true),{is_active:true})
})

test('正常限速与备用模式独立，实时 0 优先于历史偏好',()=>{
  const info=DownloaderInfo.fromJson({up_rate_limit:4000,dl_rate_limit:0,use_alt_speed_limits:false},
    {dl_limit:1024,use_alt_speed_limits:true})
  assert.equal(info.alternativeSpeedEnabled,false)
  assert.equal(info.alternativeSpeedKnown,true)
  assert.equal(info.uploadLimit,4000)
  assert.equal(info.downloadLimit,0)
  const alt=DownloaderInfo.fromJson({use_alt_speed_limits:true},{up_limit:999,alt_up_limit:2048})
  assert.equal(alt.uploadLimit,2048)
  assert.equal(DownloaderInfo.fromJson({up_rate_limit:100}).alternativeSpeedKnown,false)
})

test('Transmission 的下划线字段、独立限速和单位换算',()=>{
  const info=DownloaderInfo.fromJson({torrent_count:7558,active_torrent_count:7,cumulative_stats:{uploaded_bytes:4321}},
    {alt_speed_enabled:false,speed_limit_up_enabled:true,speed_limit_down_enabled:'false',speed_limit_up:128,speed_limit_down:512})
  assert.deepEqual([info.totalTorrentCount,info.activeTorrentCount,info.uploadedSession],[7558,7,4321])
  assert.deepEqual([info.uploadLimit,info.downloadLimit],[128000,0])
  const alt=DownloaderInfo.fromJson({}, {'alt-speed-enabled':true,'alt-speed-up':200,'alt-speed-down':120,units:{'speed-bytes':1024}})
  assert.deepEqual([alt.uploadLimit,alt.downloadLimit],[204800,122880])
})

test('逐台 WS 状态兼容离线和失败消息，超时或断开后不显示旧速率',()=>{
  const status=new DownloaderStatus()
  const speed={online:true,data:{info:{dl_info_speed:200}}}
  status.update(clients,{'Q-A-1-Qb':speed,'3':speed},0)
  status.update(clients,{'2':speed},5000)
  assert.equal(status.snapshot(clients,5000).size,2)
  status.update(clients,{'Q-A-1-Qb':{online:false,succeed:false}},6000)
  assert.equal(status.snapshot(clients,6000).get('1').available,false)
  assert.equal(status.snapshot(clients,6000).get('1').info.downloadSpeed,0)
  status.update(clients,{'B-2-Tr':{online:true,status_error:'offline'}},9000)
  assert.equal(status.snapshot(clients,9000).get('2').available,false)
  status.update(clients,{'2':speed},13000)
  assert.deepEqual([...status.snapshot(clients,21500).keys()],['2'])
  status.clear()
  assert.equal(status.snapshot(clients,22000).size,0)
})

const { DownloaderPreferences, QB_FIELDS, TR_FIELDS } = load('DownloaderPreferences')
test('两个客户端字段无重名，未识别字段和服务器密码不进入草稿',()=>{
  for (const [schema, length] of [[QB_FIELDS,197],[TR_FIELDS,41]]) {
    assert.equal(new Set(schema.map(f => f.key)).size,length)
    for (const field of schema) assert.equal(field.choices.length,field.names.length,field.key)
  }
  const form = new DownloaderPreferences({proxy_password:'stored',unknown:2,listen_port:5555},false)
  assert.equal(form.get('proxy_password'),'')
  assert.doesNotMatch(JSON.stringify([...form.original]),/stored/)
  form.change('unknown','3')
  form.change('proxy_password',' ')
  assert.deepEqual(form.payload(),{})
  form.change('proxy_password','new')
  assert.deepEqual(form.payload(),{proxy_password:'new'})
  form.change('proxy_password','')
  assert.equal(form.count,0)
})

test('qB 只提交实际变化的偏好，正确换算字节及计划字段并校验端口',()=>{
  const original={dl_limit:1025,up_limit:0,alt_dl_limit:0,listen_port:65535,queueing_enabled:true,
    schedule_from_hour:0,schedule_to_min:59,outgoing_ports_min:0,outgoing_ports_max:0,max_ratio:2.5,
    disk_queue_size:2048,torrent_file_size_limit:1048576,scheduler_days:0}
  const form = new DownloaderPreferences(original,false)
  assert.equal(form.get('dl_limit'),String(1025/1024))
  assert.deepEqual(form.payload(),{})
  for(const [key,value] of [['listen_port','0'],['listen_port','65536'],['schedule_from_hour','24'],
    ['schedule_to_min','60'],['max_ratio','-0.5'],['scheduler_days','99'],['dl_limit','-1'],
    ['up_limit','0.0001'],['outgoing_ports_min','555']]){
    form.change(key,value)
    assert.throws(()=>form.payload())
    form.change(key,String(original[key]))
  }
  form.change('dl_limit','1.5')
  form.change('up_limit','0.0')
  form.change('queueing_enabled','false')
  form.change('disk_queue_size','4')
  form.change('torrent_file_size_limit','10')
  assert.deepEqual(form.payload(),{dl_limit:1536,queueing_enabled:false,disk_queue_size:4096,torrent_file_size_limit:10485760})
  assert.equal(original.dl_limit,1025)
})

test('Tr 下划线别名、跨夜调度、星期掩码、原生速度和小数分享率',()=>{
  const form = new DownloaderPreferences({download_dir:'/data',alt_speed_time_enabled:true,alt_speed_time_begin:1320,
    'alt-speed-time-end':360,'alt-speed-time-day':1,seed_ratio_limit:1.5,speed_limit_up:0,encryption:'preferred'},true)
  assert.equal(form.get('alt-speed-time-begin'),'22:00')
  assert.equal(form.get('alt-speed-time-end'),'06:00')
  assert.equal(form.day(0),true)
  form.toggleDay(0)
  assert.throws(()=>form.payload(),/一天/)
  form.toggleDay(6)
  form.change('alt-speed-time-begin','23:59')
  form.change('speed-limit-up','256')
  form.change('seedRatioLimit','1.25')
  assert.deepEqual(form.payload(),{'alt-speed-time-day':64,'alt-speed-time-begin':1439,'speed-limit-up':256,seedRatioLimit:1.25})
  for (const time of ['24:00','1:2','12:60','06:00']) {
    form.change('alt-speed-time-begin',time)
    assert.throws(()=>form.payload())
  }
})

const {trackerDomainRequest,trackerNotice,trackerSummary} = load('TrackerDomain')
test('Tracker 替换明确传入所选 ID，空范围、相同域名和 URL 拒绝提交',()=>{
  const a='old.example.org', b='new.example.org'
  assert.deepEqual(trackerDomainRequest(a,b,['2','1','2']),{old_domain:a,new_domain:b,downloader_ids:['2','1']})
  for (const ids of [[],[''],['1','0'],['-1']]) assert.throws(()=>trackerDomainRequest(a,b,ids))
  for (const domain of [a.toUpperCase(),'example','https://a.b','a.b/path','*.a.b','a..b','a.b:88','a.b?key=1'])
    assert.throws(()=>trackerDomainRequest(a,domain,['1']))
})
test('Tracker 任务用完整编号匹配通知，兼容同步明细，未知结果不报成功',()=>{
  const raw=[{content:'任务 ID：job-123\n上一个'},{content:'任务 ID：job-12\n已完成'}]
  assert.match(trackerNotice(raw,'job-12'),/已完成/)
  assert.equal(trackerNotice(raw,'job-1'),'')
  assert.throws(()=>trackerSummary({}))
  assert.match(trackerSummary({downloaders:[{name:'甲',replaced:2},{name:'乙',error:'无法连接'}]}),/甲 · 替换 2.*\n乙 · 无法连接/)
})


test('实时总速度只累加启用且在线的有效速率', () => {
  const { DownloaderSpeedData } = load('Models')
  const speeds = new Map()
  for (const [id, online, available, downloadSpeed, uploadSpeed] of [
    ['1', true, true, 100, 20], ['2', true, true, 250, 50], ['3', true, true, 500, 100], ['4', false, true, 700, 70]
  ]) {
    const speed = new DownloaderSpeedData()
    Object.assign(speed, { online, available })
    Object.assign(speed.info, { downloadSpeed, uploadSpeed })
    speeds.set(id, speed)
  }
  const total = downloaderTotalSpeed(clients, speeds)
  assert.equal(total.download, 350)
  assert.equal(total.upload, 70)
  assert.equal(downloaderTotalSpeed(clients, speeds).download, total.download)
  assert.equal(downloaderTotalSpeed(clients, new Map()).download, 0)
  assert.equal(downloaderTotalSpeed(clients, new Map()).upload, 0)
})
