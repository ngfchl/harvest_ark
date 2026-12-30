// Presets and quick commands mirrored from the Flutter client.
export class AiQuickCommand {
  command: string;
  label: string;
  description: string;
  prompt: string;
  constructor(command: string, label: string, description: string, prompt: string) {
    this.command = command;
    this.label = label;
    this.description = description;
    this.prompt = prompt;
  }
}
export class AiPreset {
  name: string;
  provider: string;
  baseUrl: string;
  category: string;
  models: string[];
  constructor(name: string, provider: string, baseUrl: string, category: string, models: string[]) {
    this.name = name;
    this.provider = provider;
    this.baseUrl = baseUrl;
    this.category = category;
    this.models = models;
  }
}
export const AI_QUICK_COMMANDS: AiQuickCommand[] = [
  new AiQuickCommand("/站点状态", "站点状态", "分析站点整体状态与异常", "请分析当前站点的整体状态，列出异常站点及可能原因。"),
  new AiQuickCommand("/签到检查", "签到检查", "今日签到失败站点与原因", "今天有哪些站点签到失败？失败原因分别是什么？"),
  new AiQuickCommand("/下载器", "下载器", "下载器运行状态与异常", "下载器当前运行状态如何？有哪些异常或离线的下载器？"),
  new AiQuickCommand("/任务", "任务", "计划任务执行与失败记录", "最近的计划任务执行情况如何？有哪些失败记录？"),
  new AiQuickCommand("/RSS", "RSS", "RSS 源与订阅状态", "RSS 订阅当前状态如何？有哪些 RSS 源或订阅存在异常？"),
  new AiQuickCommand("/总结", "总结", "生成运行总结", "请根据当前项目状态生成一份简要的运行总结。"),
  new AiQuickCommand("/优化", "优化", "给出运维优化建议", "根据当前项目状态给出运维优化建议。"),
  new AiQuickCommand("/安全", "安全", "检查配置安全风险", "检查当前配置是否存在安全风险或薄弱项。"),
  new AiQuickCommand("/下载分析", "下载分析", "逐下载器种子状态报告", "请输出各下载器的种子状态报告：在线状态、等待/下载/上传/做种/暂停/错误数量，并指出存在错误的下载器。"),
  new AiQuickCommand("/错误种子", "错误种子", "找出错误种子与处理建议", "哪些种子当前处于错误状态？请列出所在下载器、可能原因和处理建议。"),
  new AiQuickCommand("/搜索种子", "搜索种子", "按关键词搜索种子", "帮我搜索种子："),
  new AiQuickCommand("/执行签到", "执行签到", "为未签到站点执行签到", "请为今天尚未签到的站点执行签到，并汇报每个站点的结果。"),
  new AiQuickCommand("/诊断", "诊断", "运行综合诊断", "请运行一次综合诊断：检查配置、网络与上游连通性，汇总问题并给出修复建议。"),
  new AiQuickCommand("/用量", "用量", "当日 Token 用量与额度", "今天的 Token 用量是多少？距离每日额度还有多少余量？"),
  new AiQuickCommand("/影视推荐", "影视推荐", "豆瓣/TMDB 影视推荐", "用豆瓣或 TMDB 数据推荐几部近期热门影视，简要说明看点，方便我决定要追的内容。"),
  new AiQuickCommand("/Tracker", "Tracker", "Tracker 检查与替换建议", "检查种子的 Tracker 连通情况，哪些需要替换？给出替换建议。"),
  new AiQuickCommand("/暂停种子", "暂停种子", "暂停指定种子（需写权限）", "请暂停这些种子："),
  new AiQuickCommand("/限速", "限速", "设置下载器限速（需写权限）", "请把下载器限速设置为："),
  new AiQuickCommand("/清理种子", "清理种子", "删除错误种子（需写权限）", "请删除所有处于错误状态且无恢复可能的种子，删除前先列出清单让我确认。"),
];
export const AI_PRESETS: AiPreset[] = [
  new AiPreset("OpenAI", "openai", "https://api.openai.com/v1", "模型厂商", ["gpt-4o-mini", "gpt-4o", "gpt-4.1-mini", "gpt-4.1"]),
  new AiPreset("DeepSeek", "openai", "https://api.deepseek.com/v1", "模型厂商", ["deepseek-chat", "deepseek-reasoner"]),
  new AiPreset("Kimi（月之暗面）", "openai", "https://api.moonshot.cn/v1", "模型厂商", ["kimi-latest", "moonshot-v1-8k", "moonshot-v1-32k"]),
  new AiPreset("通义千问（阿里云百炼）", "openai", "https://dashscope.aliyuncs.com/compatible-mode/v1", "模型厂商", ["qwen-plus", "qwen-turbo", "qwen-max", "qwen3-max"]),
  new AiPreset("智谱 GLM", "openai", "https://open.bigmodel.cn/api/paas/v4", "模型厂商", ["glm-4-flash", "glm-4-air", "glm-4-plus"]),
  new AiPreset("MiniMax", "openai", "https://api.minimax.chat/v1", "模型厂商", ["MiniMax-Text-01", "abab6.5s-chat"]),
  new AiPreset("火山引擎（豆包）", "openai", "https://ark.cn-beijing.volces.com/api/v3", "模型厂商", ["doubao-pro-32k", "doubao-lite-32k"]),
  new AiPreset("百度千帆", "openai", "https://qianfan.baidubce.com/v2", "模型厂商", ["ernie-4.0-turbo", "ernie-3.5-8k"]),
  new AiPreset("腾讯云（混元）", "openai", "https://api.lkeap.cloud.tencent.com/v1", "模型厂商", ["hunyuan-turbos", "hunyuan-large"]),
  new AiPreset("字节 BytePlus", "openai", "https://ark.ap-southeast.bytepluses.com/api/v3", "模型厂商", ["skylark-pro-32k"]),
  new AiPreset("StepFun（阶跃星辰）", "openai", "https://api.stepfun.com/v1", "模型厂商", ["step-1-8k", "step-1-32k"]),
  new AiPreset("Xiaomi MiMo", "openai", "https://api.xiaomimimo.com/v1", "模型厂商", ["mimo-v2.6-flash", "mimo-v2.6-pro"]),
  new AiPreset("Xiaomi MiMo Token Plan", "openai", "https://token-plan-cn.xiaomimimo.com/v1", "模型厂商", ["mimo-v2.6-flash", "mimo-v2.6-pro"]),
  new AiPreset("Meta Model API", "openai", "https://api.meta.ai/v1", "模型厂商", []),
  new AiPreset("BaiLing（百炼）", "openai", "https://api.ant-ling.com/v1", "模型厂商", []),
  new AiPreset("Longcat（美团）", "openai", "https://api.longcat.chat/v1", "模型厂商", []),
  new AiPreset("OwendCloud", "openai", "https://api.owendcloud.com/v1", "模型厂商", []),
  new AiPreset("StreamLake（快手）", "openai", "https://api.streamlake.com/v1", "模型厂商", []),
  new AiPreset("iShot", "openai", "https://api.xyfun.cn/v1", "模型厂商", []),
  new AiPreset("88API", "openai", "https://api.88api.ai/v1", "第三方平台", []),
  new AiPreset("9527CODE", "openai", "https://api.9527.codes/v1", "第三方平台", []),
  new AiPreset("A6API", "openai", "https://api.a6api.com/v1", "第三方平台", []),
  new AiPreset("AICodeMirror", "openai", "https://api.aicodemirror.ai/v1", "第三方平台", []),
  new AiPreset("AiCodeWith", "openai", "https://api.aicodewith.ai/v1", "第三方平台", []),
  new AiPreset("AiCoding", "openai", "https://api.aicoding.icu/v1", "第三方平台", []),
  new AiPreset("AIComing", "openai", "https://api.aicoming.top/v1", "第三方平台", []),
  new AiPreset("AiGoCode", "openai", "https://api.aigocode.net/v1", "第三方平台", []),
  new AiPreset("AiHubMix", "openai", "https://api.aihubmix.com/v1", "第三方平台", []),
  new AiPreset("AllTokens", "openai", "https://api.alltokens.cc/v1", "第三方平台", []),
  new AiPreset("Amux", "openai", "https://api.amux.ai/v1", "第三方平台", []),
  new AiPreset("APIKEY.FUN", "openai", "https://api.apikey.fun/v1", "第三方平台", []),
  new AiPreset("APINebula", "openai", "https://api.apinebula.ai/v1", "第三方平台", []),
  new AiPreset("AtlasCloud", "openai", "https://api.atlascloud.ai/v1", "第三方平台", []),
  new AiPreset("Azure OpenAI", "openai", "https://YOUR-RESOURCE.openai.azure.com/openai/v1", "第三方平台", []),
  new AiPreset("Baseten", "openai", "https://api.baseten.co/v1", "第三方平台", []),
  new AiPreset("BotCF", "openai", "https://api.botcf.com/v1", "第三方平台", []),
  new AiPreset("调元工厂", "openai", "https://api.tokenfactory.cn/v1", "第三方平台", []),
  new AiPreset("CCSub", "openai", "https://api.ccsub.net/v1", "第三方平台", []),
  new AiPreset("CherryIN", "openai", "https://open.cherryin.ai/v1", "第三方平台", []),
  new AiPreset("ClaudeCN", "openai", "https://api.claudecn.top/v1", "第三方平台", []),
  new AiPreset("Code0", "openai", "https://api.code0.ai/v1", "第三方平台", []),
  new AiPreset("Command Code", "openai", "https://api.commandcode.ai/v1", "第三方平台", []),
  new AiPreset("CrazyRouter", "openai", "https://api.crazyrouter.com/v1", "第三方平台", []),
  new AiPreset("Cubence", "openai", "https://api.cubence.com/v1", "第三方平台", []),
  new AiPreset("DeepInfra", "openai", "https://api.deepinfra.com/v1/openai", "第三方平台", []),
  new AiPreset("DMXAPI", "openai", "https://www.dmxapi.cn/v1", "第三方平台", []),
  new AiPreset("E-FlowCode", "openai", "https://api.e-flowcode.cc/v1", "第三方平台", []),
  new AiPreset("EveryAPI", "openai", "https://api.everyapi.ai/v1", "第三方平台", []),
  new AiPreset("FennoAI", "openai", "https://api.fenno.ai/v1", "第三方平台", []),
  new AiPreset("FluxA Token Plan", "openai", "https://api.fluxapay.xyz/v1", "第三方平台", []),
  new AiPreset("GrooRoute Pro", "openai", "https://api.grooroute.pro/v1", "第三方平台", []),
  new AiPreset("Groq", "openai", "https://api.groq.com/openai/v1", "第三方平台", ["llama-3.3-70b-versatile", "llama-3.1-8b-instant"]),
  new AiPreset("Hugging Face", "openai", "https://router.huggingface.co/v1", "第三方平台", []),
  new AiPreset("IKunCode", "openai", "https://api.ikuncode.ai/v1", "第三方平台", []),
  new AiPreset("JieKou AI", "openai", "https://api.jiekou.ai/v1", "第三方平台", []),
  new AiPreset("模力方舟", "openai", "https://api.msark.com/v1", "第三方平台", []),
  new AiPreset("Micu", "openai", "https://api.micuapi.ai/v1", "第三方平台", []),
  new AiPreset("Modelflare", "openai", "https://api.modelflare.dev/v1", "第三方平台", []),
  new AiPreset("ModelScope（魔搭）", "openai", "https://api-inference.modelscope.cn/v1", "第三方平台", []),
  new AiPreset("Neblus Token Factory", "openai", "https://api.nebius.com/v1", "第三方平台", []),
  new AiPreset("NekoCode", "openai", "https://api.nekoapi.ai/v1", "第三方平台", []),
  new AiPreset("Novita AI", "openai", "https://api.novita.ai/v3/openai", "第三方平台", []),
  new AiPreset("Nvidia", "openai", "https://integrate.api.nvidia.com/v1", "第三方平台", []),
  new AiPreset("OpenCode", "openai", "https://api.opencode.ai/v1", "第三方平台", []),
  new AiPreset("OpenModel", "openai", "https://api.openmodel.ai/v1", "第三方平台", []),
  new AiPreset("OpenRouter", "openai", "https://openrouter.ai/api/v1", "第三方平台", ["openai/gpt-4o-mini", "google/gemini-2.0-flash-001"]),
  new AiPreset("PackyCode", "openai", "https://api.packyapi.ai/v1", "第三方平台", []),
  new AiPreset("PatewayAI", "openai", "https://api.pateway.ai/v1", "第三方平台", []),
  new AiPreset("PIPELLM", "openai", "https://code.pipellm.ai/v1", "第三方平台", []),
  new AiPreset("PPIO（派欧云）", "openai", "https://api.ppinfra.com/v3/openai", "第三方平台", []),
  new AiPreset("七牛云", "openai", "https://api.qiniu.com/v1", "第三方平台", []),
  new AiPreset("RelaxyCode", "openai", "https://api.relaxycode.com/v1", "第三方平台", []),
  new AiPreset("RightCode", "openai", "https://api.rightapi.ai/v1", "第三方平台", []),
  new AiPreset("RunAPI", "openai", "https://api.runapi.host/v1", "第三方平台", []),
  new AiPreset("RunToken", "openai", "https://api.runtoken.ai/v1", "第三方平台", []),
  new AiPreset("胜算云", "openai", "https://api.shengsuanyun.com/v1", "第三方平台", []),
  new AiPreset("SiliconFlow（硅基流动）", "openai", "https://api.siliconflow.cn/v1", "第三方平台", ["Qwen/Qwen2.5-7B-Instruct", "deepseek-ai/DeepSeek-V3"]),
  new AiPreset("SoleAPI", "openai", "https://api.soleapi.com/v1", "第三方平台", []),
  new AiPreset("SoruxGPT", "openai", "https://ai.soruxgpt.com/v1", "第三方平台", []),
  new AiPreset("Soshow", "openai", "https://aimarket.so-show.com/v1", "第三方平台", []),
  new AiPreset("SSSAICode", "openai", "https://api.sssaicodeapi.com/v1", "第三方平台", []),
  new AiPreset("SubRouter", "openai", "https://api.subrouter.ai/v1", "第三方平台", []),
  new AiPreset("SudoCode", "openai", "https://api.sudocode.chat/v1", "第三方平台", []),
  new AiPreset("兔子 API", "openai", "https://api.tu-zi.com/v1", "第三方平台", []),
  new AiPreset("TeamoRouter", "openai", "https://api.teamorouter.cn/v1", "第三方平台", []),
  new AiPreset("TheRouter", "openai", "https://api.therouter.ai/v1", "第三方平台", []),
  new AiPreset("TokenFlux", "openai", "https://api.tokenflux.dev/v1", "第三方平台", []),
  new AiPreset("Vercel AI Gateway", "openai", "https://ai-gateway.vercel.sh/v1", "第三方平台", []),
  new AiPreset("xAI（Grok）", "openai", "https://api.x.ai/v1", "第三方平台", []),
  new AiPreset("XycAi", "openai", "https://api.xycal.us/v1", "第三方平台", []),
  new AiPreset("优云智算", "openai", "https://api.compshare.cn/v1", "第三方平台", []),
  new AiPreset("鱼目混珠", "openai", "https://api.yyks.io/v1", "第三方平台", []),
  new AiPreset("ZetaAPI", "openai", "https://api.zetaapi.ai/v1", "第三方平台", []),
  new AiPreset("Cloudflare AI Gateway", "openai", "https://api.cloudflare.com/client/v4/accounts/YOUR_ACCOUNT/ai/v1", "云服务商", []),
  new AiPreset("DigitalOcean", "openai", "https://api.digitalocean.com/v1", "云服务商", []),
  new AiPreset("Fireworks AI", "openai", "https://api.fireworks.ai/inference/v1", "云服务商", []),
  new AiPreset("Ollama Cloud", "openai", "https://ollama.com/v1", "云服务商", []),
  new AiPreset("SambaNova", "openai", "https://api.sambanova.ai/v1", "云服务商", []),
  new AiPreset("Ollama 本地", "ollama", "http://localhost:11434", "本地", ["llama3.2", "qwen2.5", "mistral"]),
  new AiPreset("LM Studio", "openai", "http://localhost:1234/v1", "本地", []),
  new AiPreset("llama.cpp", "openai", "http://localhost:8080/v1", "本地", []),
  new AiPreset("自定义地址", "openai", "", "本地", []),
];
export function matchAiCommands(input: string): AiQuickCommand[] {
  const text = input.trimStart();
  if (!text.startsWith('/')) return [];
  const query = text.slice(1).split(/\s/)[0].toLowerCase();
  return AI_QUICK_COMMANDS.filter(command => command.command.slice(1).toLowerCase().includes(query));
}
