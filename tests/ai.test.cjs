const test = require('node:test');
const assert = require('node:assert/strict');
const load = require('./ark-models.cjs');
const { AiUsage, AiTurn, aiConversationSystem, AiAnswer, diagnosisSummary, AiConfig } = load('Ai');
const { AI_PRESETS, AI_QUICK_COMMANDS, matchAiCommands } = load('AiPresets');

test('快速指令与服务商预设对齐 Flutter，支持关键字匹配', () => {
  assert.equal(AI_QUICK_COMMANDS.length, 19);
  assert.equal(matchAiCommands('/rss')[0].command, '/RSS');
  assert.equal(matchAiCommands('hello').length, 0);
  assert.ok(AI_PRESETS.length >= 100);
  assert.equal(AI_PRESETS.find(p => p.name === 'Ollama 本地').provider, 'ollama');
});

test('额度达到上限停止发送，不限额度正常', () => {
  const usage = AiUsage.parse({day:'today', prompt_tokens:90, completion_tokens:10, daily_limit:100});
  assert.equal(usage.exhausted(), true);
  assert.match(usage.label(), /剩余 0/);
  assert.equal(AiUsage.parse({prompt_tokens:100, daily_limit:0}).exhausted(), false);
});

test('多轮上下文只包含最近已完成的问答，避免重复执行历史指令', () => {
  const done = Object.assign(new AiTurn(), {question:'上一问',answer:'上一答',status:'已完成'});
  const stopped = Object.assign(new AiTurn(), {question:'中断问题',answer:'部分',status:'已停止'});
  const system = aiConversationSystem('自定义', [done, stopped]);
  assert.match(system,/不要再次执行历史指令/);
  assert.match(system,/上一答/);
  assert.doesNotMatch(system,/中断问题/);
  assert.equal(aiConversationSystem('自定义', []),'自定义');
});

test('流式搜索进度、增量、结束状态及迟到事件', () => {
  const answer = new AiAnswer();
  for (const line of ['event: site_search', 'data: {"site":"A","succeed":true,"count":2}', 'event: site_search',
    'data: {"site":"B","succeed":false,"error":"超时"}', 'event: delta', 'data: {"content":"结果"}',
    'event: done','data: {"text":"最终结果"}','event: delta','data: {"content":"忽略"}']) answer.accept(line);
  assert.deepEqual(answer.feedback,['A · 找到 2 条','B · 超时']);
  assert.equal(answer.complete,true);
  assert.equal(answer.text,'最终结果');
});

test('诊断统计和默认配置不提交空密钥', () => {
  assert.match(diagnosisSummary([{level:'error',message:'失败'},{level:'warning',message:'提示'}]), /错误 1 · 警告 1/);
  const defaults = new AiConfig().payload();
  assert.equal(defaults.enabled,false);
  assert.equal(defaults.allow_write_actions,false);
  assert.equal('api_key' in defaults,false);
});

test('配置保存仅在原服务地址及类型不变时沿用密钥', () => {
  const config = new AiConfig();
  config.baseUrl = 'https://example.com/v1';
  assert.equal(config.payload('existing','https://example.com/v1','openai').api_key,'existing');
  assert.equal('api_key' in config.payload('existing','https://other.example/v1','openai'),false);
  config.key = 'new-key';
  assert.equal(config.payload('existing','https://other.example/v1','openai').api_key,'new-key');
});

test('停止的请求拒绝迟到结果，未结束前不能再次发送', () => {
  const { AiRequestGate } = load('Ai');
  const gate = new AiRequestGate();
  assert.equal(gate.begin(),true);
  assert.equal(gate.begin(),false);
  gate.stop();
  assert.equal(gate.accepts(),false);
  assert.equal(gate.begin(),false);
  gate.finish();
  assert.equal(gate.begin(),true);
  assert.equal(gate.accepts(),true);
});

test('历史翻页保留已有数据、去重并阻止重复游标', () => {
  const { AiHistoryPage } = load('Ai');
  const first = AiHistoryPage.merge({items:[{id:3},{id:2}],has_more:true,next_cursor:2},[],0,false);
  const next = AiHistoryPage.merge({items:[{id:2},{id:1}],has_more:true,next_cursor:2},first.rows,first.cursor,true);
  assert.deepEqual(next.rows.map(r=>r.id),[3,2,1]);
  assert.equal(next.cursor,0);
});

test('服务器当天倒序历史恢复成正序会话，多轮上下文不混入不完整记录', () => {
  const { aiHistoryTurns } = load('Ai');
  const turns = aiHistoryTurns([
    {role:'user',content:'pending'},
    {role:'assistant',content:'answer',status:'done'},
    {role:'user',content:'question'},
    {role:'assistant',content:'unmatched'}
  ]);
  assert.equal(turns.length,2);
  assert.equal(turns[0].answer,'answer');
  assert.equal(turns[1].status,'未完成');
  assert.doesNotMatch(aiConversationSystem('',turns),/pending|unmatched/);
});

function event(answer, name, payload) {
  answer.accept('event: ' + name);
  answer.accept('data: ' + JSON.stringify(payload));
  answer.accept('');
}

test('Go 逐站昵称与实际站点 ID 分离，同名种子按 tid 区分，推荐保留非推荐项', () => {
  const answer = new AiAnswer();
  const one = {site:'alpha', title:'同名', tid:'11', size:1024};
  const best = {...one, tid:'12'};
  const other = {...one, site:'beta'};
  event(answer,'site_search',{site:'站点甲',succeed:true,torrents:[one, best, one]});
  event(answer,'site_search',{site:'站点乙',succeed:true,torrents:[other]});
  event(answer,'search_recommend',{groups:{'4K':[best,one], '最佳':[best]}});
  assert.deepEqual(answer.results.map(m=>[m.group,m.item.siteName,m.item.siteId,m.item.tid]),[
    ['最佳','站点甲','alpha','12'],['4K','站点甲','alpha','11'],['','站点乙','beta','11']
  ]);
  event(answer,'search_recommend',{groups:{}});
  assert.equal(answer.results.length,3);
  event(answer,'site_search',{site:'站点甲',succeed:true,count:0,torrents:[]});
  assert.equal(answer.results.length,1);
  assert.deepEqual(answer.feedback,['站点甲 · 找到 0 条','站点乙 · 找到 1 条']);
});

test('站点失败、中断与迟到事件保留部分结果，错误提示不包含查询凭据', () => {
  const answer = new AiAnswer();
  event(answer,'site_search',{site:'A',succeed:true,torrents:[{title:'结果',tid:'1'}]});
  event(answer,'site_search',{site:'B',succeed:false,error:'https://example.org/s?passkey=private'});
  event(answer,'error',{message:'token=private'});
  event(answer,'done',{text:'迟到'});
  assert.doesNotMatch(answer.feedback.join() + answer.error,/private/);
  assert.equal(answer.results[0].item.title,'结果');
  assert.equal(answer.complete,false);
  assert.equal(answer.text,'');
});

test('工具历史 status 数组恢复为完成状态，只展示工具名，拒绝不完整轨迹', () => {
  const { aiHistoryTurns, aiHistoryTools } = load('Ai');
  const row = {role:'assistant',content:'已找到',status:JSON.stringify([
    'list_sites({}) => sensitive','search_torrents({"key":"private"}) => detail'
  ])};
  assert.equal(aiHistoryTools(row),'调用工具 · list_sites、search_torrents');
  const turns = aiHistoryTurns([row,{role:'user',content:'找资源'}]);
  assert.equal(turns[0].status,'已完成');
  assert.match(aiConversationSystem('',turns),/已找到/);
  assert.doesNotMatch(JSON.stringify(turns),/sensitive|private|detail/);
  for(const status of ['[','[]','["error"]','[1]','cancelled','failed']){
    assert.equal(aiHistoryTurns([{...row,status},{role:'user',content:'问题'}])[0].status,'未完成');
  }
});

test('历史按降序 ID 翻页，兼容数字和字符串重复项，拒绝空页与倒退游标', () => {
  const { AiHistoryPage } = load('Ai');
  const page = AiHistoryPage.merge({items:[{id:9},{id:'9'},{id:8},{id:8}],has_more:true,next_cursor:8},[],0,false);
  assert.deepEqual(page.rows.map(r=>r.id),[9,8]);
  for(const next_cursor of [0,8,9,1.5,'NaN']){
    const next = AiHistoryPage.merge({items:[{id:'8'},{id:7},{id:7}],has_more:true,next_cursor},page.rows,8,true);
    assert.deepEqual(next.rows.map(r=>r.id),[9,8,7]);
    assert.equal(next.cursor,0);
  }
  assert.equal(AiHistoryPage.merge({items:[],has_more:true,next_cursor:7},page.rows,8,true).cursor,0);
});
