import { ModelsSafe } from './Models';

/** 配置字段定义（对应 FormFieldDef） */
export class OptionFieldDef {
  key: string = '';
  label: string = '';
  multiline: boolean = false;

  constructor(key: string, label: string, multiline: boolean = false) {
    this.key = key;
    this.label = label;
    this.multiline = multiline;
  }
}

/** 配置开关定义（对应 SwitchFieldDef） */
export class OptionSwitchDef {
  key: string = '';
  label: string = '';

  constructor(key: string, label: string) {
    this.key = key;
    this.label = label;
  }
}

/** 配置组定义（对应 FormConfig） */
export class OptionDef {
  name: string = '';
  title: string = '';
  fields: OptionFieldDef[] = [];
  switches: OptionSwitchDef[] = [];
  saveable: boolean = true;

  constructor(name: string, title: string, fields: OptionFieldDef[], switches: OptionSwitchDef[] = [], saveable: boolean = true) {
    this.name = name;
    this.title = title;
    this.fields = fields;
    this.switches = switches;
    this.saveable = saveable;
  }
}

/** 全部配置组（1:1 对应 _formConfigs） */
export const OPTION_DEFS: OptionDef[] = [
  new OptionDef('monkey_token', '安全Token', [new OptionFieldDef('token', '令牌')]),
  new OptionDef('wechat_work_push', '企业微信', [
    new OptionFieldDef('corp_id', '企业 ID'),
    new OptionFieldDef('corpsecret', '企业密钥'),
    new OptionFieldDef('agent_id', '应用 ID'),
    new OptionFieldDef('to_uid', '接收 ID'),
    new OptionFieldDef('refresh_token', 'EncodingAESKey'),
    new OptionFieldDef('token', 'Token'),
    new OptionFieldDef('server', '背景图地址'),
    new OptionFieldDef('proxy', '固定代理')
  ]),
  new OptionDef('wechat_bot_push', '微信机器人', [
    new OptionFieldDef('token', 'IM BOT Token'),
    new OptionFieldDef('to_uid', 'IM BOT User ID')
  ], [], false),
  new OptionDef('qqbot_push', 'QQ机器人', [
    new OptionFieldDef('app_id', '机器人 App ID'),
    new OptionFieldDef('secret_key', '机器人 Secret'),
    new OptionFieldDef('uids', '接收 UIDs（逗号或换行分隔）', true)
  ]),
  new OptionDef('wxpusher_push', 'WxPusher', [
    new OptionFieldDef('app_id', '应用 ID'),
    new OptionFieldDef('token', '令牌'),
    new OptionFieldDef('uids', '接收人')
  ]),
  new OptionDef('pushdeer_push', 'PushDeer', [
    new OptionFieldDef('key', 'Key'),
    new OptionFieldDef('proxy', '服务器')
  ]),
  new OptionDef('bark_push', 'Bark', [
    new OptionFieldDef('device_key', '设备ID'),
    new OptionFieldDef('server', '服务器')
  ]),
  new OptionDef('iyuu_push', '爱语飞飞', [
    new OptionFieldDef('token', '令牌')
  ], [new OptionSwitchDef('repeat', '辅种开关')]),
  new OptionDef('meow_push', '喵呜通知', [
    new OptionFieldDef('token', '喵呜令牌'),
    new OptionFieldDef('max_count', 'HTML高度'),
    new OptionFieldDef('server', '服务器')
  ]),
  new OptionDef('server_chan_push', 'Server酱', [
    new OptionFieldDef('token', 'SendKey'),
    new OptionFieldDef('app_id', 'OpenId'),
    new OptionFieldDef('server', '消息通道'),
    new OptionFieldDef('count', '隐藏调用IP')
  ]),
  new OptionDef('pushplus_push', 'PushPlus', [
    new OptionFieldDef('token', '令牌')
  ]),
  new OptionDef('telegram_push', 'Telegram配置', [
    new OptionFieldDef('telegram_chat_id', 'ID'),
    new OptionFieldDef('telegram_token', '令牌'),
    new OptionFieldDef('proxy', '代理')
  ]),
  new OptionDef('aliyun_drive', '阿里云盘', [
    new OptionFieldDef('refresh_token', '保存令牌', true)
  ], [new OptionSwitchDef('welfare', '领取福利')]),
  new OptionDef('baidu_ocr', '百度 OCR', [
    new OptionFieldDef('app_id', '应用 ID'),
    new OptionFieldDef('api_key', 'APIKey'),
    new OptionFieldDef('secret_key', 'Secret')
  ]),
  new OptionDef('ssdforum', 'SSDForum', [
    new OptionFieldDef('cookie', 'Cookie', true),
    new OptionFieldDef('user_agent', 'UserAgent', true),
    new OptionFieldDef('todaysay', '今天想说', true)
  ]),
  new OptionDef('cookie_cloud', 'CookieCloud', [
    new OptionFieldDef('server', '服务器'),
    new OptionFieldDef('key', 'Key'),
    new OptionFieldDef('password', '密码')
  ]),
  new OptionDef('FileList', 'FileList', [
    new OptionFieldDef('username', '账号'),
    new OptionFieldDef('password', '密码')
  ]),
  new OptionDef('tmdb_api_auth', '影视Token配置', [
    new OptionFieldDef('api_key', 'TMDB密钥'),
    new OptionFieldDef('secret_key', '豆瓣Cookie'),
    new OptionFieldDef('proxy', '代理地址')
  ]),
  new OptionDef('aggregation_search', '聚合搜索配置', [
    new OptionFieldDef('max_count', '站点数量限制'),
    new OptionFieldDef('limit', '并发数量限制')
  ]),
  new OptionDef('notice_category_enable', '通知开关', [], [
    new OptionSwitchDef('aliyundrive_notice', '阿里云盘'),
    new OptionSwitchDef('site_data', '站点数据'),
    new OptionSwitchDef('site_data_success', '成功站点消息'),
    new OptionSwitchDef('today_data', '今日数据'),
    new OptionSwitchDef('package_torrent', '拆包'),
    new OptionSwitchDef('delete_torrent', '删种'),
    new OptionSwitchDef('rss_torrent', 'RSS'),
    new OptionSwitchDef('push_torrent', '种子推送'),
    new OptionSwitchDef('program_upgrade', 'Docker 升级'),
    new OptionSwitchDef('ptpp_import', 'PTPP 导入'),
    new OptionSwitchDef('announcement', '公告详情'),
    new OptionSwitchDef('message', '短消息详情'),
    new OptionSwitchDef('sign_in_success', '签到成功消息'),
    new OptionSwitchDef('cookie_sync', 'CookieCloud 同步')
  ]),
  new OptionDef('notice_content_item', '站点详情', [], [
    new OptionSwitchDef('level', '等级'),
    new OptionSwitchDef('bonus', '魔力'),
    new OptionSwitchDef('per_bonus', '时魔'),
    new OptionSwitchDef('score', '积分'),
    new OptionSwitchDef('ratio', '分享率'),
    new OptionSwitchDef('seeding_vol', '做种体积'),
    new OptionSwitchDef('uploaded', '上传量'),
    new OptionSwitchDef('downloaded', '下载量'),
    new OptionSwitchDef('seeding', '做种数量'),
    new OptionSwitchDef('leeching', '吸血数量'),
    new OptionSwitchDef('invite', '邀请'),
    new OptionSwitchDef('hr', 'HR')
  ]),
  new OptionDef('auto_import_tags', '自动添加标签', [], [
    new OptionSwitchDef('repeat', '自动添加标签')
  ])
];

type JsonMap = Record<string, Object>;

export class OptionItem {
  id: number = 0;
  active: boolean = true;
  expanded: boolean = false;
  parseError: boolean = false;
  private arrayKeys: string[] = [];
  value: JsonMap = {};
  definition: OptionDef;

  constructor(definition: OptionDef, row?: JsonMap) {
    this.definition = definition;
    if (!row) return;
    this.id = Number(row['id'] ?? 0);
    this.active = row['is_active'] === undefined || ModelsSafe.bool(row, ['is_active']);
    let value = row['value'];
    if (typeof value === 'string' && value.trim()) {
      try {
        value = JSON.parse(value) as Object;
      } catch {
        this.parseError = true;
        return;
      }
    }
    if (value !== null && value !== undefined && value !== '') {
      if (typeof value !== 'object' || Array.isArray(value)) {
        this.parseError = true;
        return;
      }
      this.value = value as JsonMap;
      this.arrayKeys = Object.keys(this.value).filter(key => Array.isArray(this.value[key]));
    }
  }

  text(key: string): string {
    const value = this.value[this.fieldKey(key)];
    if (Array.isArray(value)) return (value as Object[]).join(key === 'uids' ? ', ' : '\n');
    return String(value ?? '');
  }

  checked(key: string): boolean {
    const value = this.value[key];
    if (value === undefined || value === null) return key !== 'repeat';
    return ModelsSafe.bool(this.value, [key]);
  }

  fieldKey(key: string): string {
    if (key === 'corpsecret' && this.value[key] === undefined && this.value['corp_secret'] !== undefined) return 'corp_secret';
    if (key === 'todaysay' && this.value[key] === undefined && this.value['today_say'] !== undefined) return 'today_say';
    return key;
  }

  payload(): JsonMap {
    if (this.parseError) throw new Error('配置格式异常，暂不能覆盖');
    const value: JsonMap = {};
    for (const sw of this.definition.switches) value[sw.key] = this.checked(sw.key);
    for (const key of Object.keys(this.value)) {
      if (this.definition.switches.some(sw => sw.key === key)) continue;
      if (this.arrayKeys.includes(key) && typeof this.value[key] === 'string') {
        const lines = String(this.value[key]).split(key === 'uids' ? /[,，\n]/ : /\n/);
        value[key] = lines.map(line => line.trim()).filter(line => !!line);
      } else if (['limit', 'max_count', 'count'].includes(key)) {
        const text = String(this.value[key] ?? '').trim();
        if (!text) continue;
        if (!/^\d+$/.test(text) || !Number.isSafeInteger(Number(text))) throw new Error('数量必须为非负整数');
        value[key] = Number(text);
      } else {
        value[key] = this.value[key];
      }
    }
    const body: JsonMap = { 'name': this.definition.name, 'is_active': this.active, 'value': value };
    if (this.id) body['id'] = this.id;
    return body;
  }
}
