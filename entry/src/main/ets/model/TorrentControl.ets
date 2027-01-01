import { Torrent } from './Models';
import { TorrentSnapshot } from './TorrentSnapshot';
import { uniqueTags } from './TorrentPush';

type JsonMap = Record<string, Object>;

export const TORRENT_ACTIONS: Record<string, string> = {
  'resume': '开始', 'pause': '暂停', 'recheck': '重新校验', 'reannounce': '重新汇报',
  'top_priority': '队列置顶', 'increase_priority': '队列上移', 'decrease_priority': '队列下移', 'bottom_priority': '队列置底',
  'location': '修改位置', 'category': '修改分类', 'add_tags': '添加标签', 'remove_tags': '移除标签',
  'force': '强制启动', 'auto': '自动管理', 'start_now': '立即开始', 'upload': '上传限速', 'download': '下载限速',
  'share': '做种限制', 'tracker': '替换单个种子 Tracker', 'batch_tracker': '批量替换 Tracker', 'delete': '移除种子'
};

export function torrentActions(tr: boolean): string[] {
  return Object.keys(TORRENT_ACTIONS).filter(key => tr ?
    !['category', 'force', 'auto'].includes(key) : key !== 'start_now');
}

function shareLimit(text: string, integer: boolean, tr: boolean): number {
  const value = Number(text);
  if (!(integer ? /^(?:-1|-2|\d+)$/ : /^(?:-1|-2|\d+(?:\.\d+)?)$/).test(text.trim()) ||
    value > 2147483647 || (tr && value <= 0)) {
    throw new Error(tr ? 'Transmission 仅支持正数分享率' : '请填写有效限制，-1 不限，-2 跟随全局设置');
  }
  return value;
}

export function targetIds(rows: Torrent[], tr: boolean): string[] {
  return TorrentSnapshot.targets(rows.map(t => t.hashString || (tr && t.id > 0 ? String(t.id) : '')), tr);
}

export function selectedRows(rows: Torrent[], selected: Set<string>): Torrent[] {
  return rows.filter(row => selected.has(row.identity));
}

export class TorrentEdit {
  action: string = '';
  value: string = '';
  minutes: string = '';
  inactive: string = '';
  oldTracker: string = '';
  singleTracker: boolean = false;
  enabled: boolean = false;

  payload(hashes: string[], tr: boolean): JsonMap {
    const act = this.action;
    if (!torrentActions(tr).includes(act)) throw new Error('该下载器不支持此操作');
    const ids = TorrentSnapshot.targets(hashes, tr);
    const body: JsonMap = {};
    body[tr ? 'ids' : 'torrent_hashes'] = ids;
    const value = this.value.trim();
    switch (act) {
      case 'location':
        if (!value || /[\r\n]/.test(value)) throw new Error('请填写下载器上的完整保存路径');
        body['command'] = tr ? 'move_torrent_data' : 'set_location';
        body['location'] = value;
        if (tr) body['move'] = this.enabled;
        break;
      case 'category':
        body['command'] = 'set_category';
        body['category'] = value;
        break;
      case 'add_tags':
      case 'remove_tags':
        body['command'] = act;
        const tags = uniqueTags(value);
        if (!tags.length) throw new Error('请填写要修改的标签');
        body[tr ? 'labels' : 'tags'] = tags;
        break;
      case 'force':
      case 'auto':
        body['command'] = act === 'force' ? 'set_force_start' : 'set_auto_management';
        body['enable'] = this.enabled;
        break;
      case 'start_now':
        body['command'] = 'start_now';
        break;
      case 'upload':
      case 'download':
        if (!/^\d+$/.test(value) || Number(value) > 2097151) throw new Error('速率须是 0 至 2097151 之间的整数');
        // Go 的 trSetTorrentReq 会将 kB/s 乘以 1000，再由 RPC SDK 换算。
        body['command'] = tr ? 'change_torrent' : 'set_' + act + '_limit';
        body[tr ? act + '_limit' : 'limit'] = Number(value) * (tr ? 1 : 1024);
        break;
      case 'share':
        body['command'] = tr ? 'change_torrent' : 'set_share_limits';
        body['ratio_limit'] = shareLimit(value, false, tr);
        if (!tr) {
          body['seeding_time_limit'] = shareLimit(this.minutes, true, false);
          body['inactive_seeding_time_limit'] = shareLimit(this.inactive, true, false);
        }
        break;
      case 'tracker':
        if (!/^(?:https?|udp):\/\/(?:[\w.-]+|\[[0-9a-f:]+\])(?::\d+)?(?:[/?][^\s|,]*)?$/i.test(value) ||
          false) throw new Error('请填写一个完整的 HTTP、HTTPS 或 UDP Tracker 地址');
        const trackerBody: JsonMap = { 'torrent_hashes': ids, 'new_tracker': value };
        if (act === 'tracker') trackerBody['old_tracker'] = this.oldTracker.trim();
        return trackerBody;
      default:
        return TorrentSnapshot.command(act, ids, tr, this.enabled);
    }
    return body;
  }

  summary(tr: boolean): string {
    if (this.action === 'delete') return this.enabled ? '同时删除本地数据文件，无法恢复' : '仅移除种子，保留本地文件';
    if (this.action === 'tracker') return '替换所有原 Tracker 为 ' + this.value.trim().split(/[/?#]/)[2] +
      '。按种子依次执行，失败时可能已部分修改，原地址不会自动恢复。';
    if (this.action === 'upload' || this.action === 'download') return Number(this.value) ?
      this.value + (tr ? ' kB/s' : ' KiB/s') : '不限速';
    if (this.action === 'share') return '分享率 ' + this.value + (tr ? '' :
      '，做种 ' + this.minutes + ' 分钟，非活跃 ' + this.inactive + ' 分钟（-1 不限，-2 跟随全局）');
    if (this.action === 'location') return this.value + (tr && !this.enabled ? '（仅设置位置）' : '（移动数据）');
    if (this.action === 'force' || this.action === 'auto') return this.enabled ? '开启' : '关闭';
    if (this.action === 'category' && !this.value.trim()) return '清空分类';
    return this.value.trim();
  }
}

export function checkTorrentResult(raw: JsonMap, action: string, count: number): string {
  if (!raw || (!['tracker', 'batch_tracker'].includes(action) && raw['ok'] !== true) || raw['ok'] === false ||
    (['tracker', 'batch_tracker'].includes(action) && raw['count'] === undefined)) throw new Error('服务端未确认结果，请刷新后核对');
  if (raw['count'] !== undefined && Number(raw['count']) !== count) {
    throw new Error('仅确认 ' + Number(raw['count']) + ' / ' + count + ' 项，请先核对下载器');
  }
  return (['tracker', 'batch_tracker'].includes(action) ? '服务端已处理 Tracker' : '已提交' + TORRENT_ACTIONS[action]) + ' · ' + count + ' 个种子';
}

function valueHost(value: string): string { return value.trim().replace(/^\w+:\/\//, "").split(/[\/?#]/)[0]; }
