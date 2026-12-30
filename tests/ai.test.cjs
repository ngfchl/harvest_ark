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
