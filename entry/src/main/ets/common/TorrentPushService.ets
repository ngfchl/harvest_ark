import { SelectedTorrentFile } from '../model/TorrentFile';
import { TorrentFilePicker } from './TorrentFilePicker';
import { API } from './Api';
import { Http, HttpError } from './Http';
import { Downloader } from '../model/Models';
import { PushSource, PushReport, TorrentPush, pushGroups, pushMessage } from '../model/TorrentPush';

export class TorrentPushService {
  private active: boolean = true;
  private pending: boolean = false;

  cancel(): void { this.active = false; }

  async submit(target: Downloader, draft: TorrentPush, rows: PushSource[],
    progress: (report: PushReport) => void): Promise<PushReport> {
    if (!this.active || this.pending) throw new Error('请勿重复提交');
    if (!target.isActive || !target.id) throw new Error('请选择启用的下载器');
    const groups = pushGroups(rows);
    const report = new PushReport();
    const path = API.PUSH_TORRENT_URL + '/' + encodeURIComponent(target.id);
    const bodies = groups.map(group => draft.payload(target.clientType === 'qbittorrent', group, rows.length === 1));
    this.pending = true;
    try {
      for (let i = 0; i < groups.length && this.active; i++) {
        const group = groups[i];
        try {
          const body = bodies[i];
          if (group.some(row => !!row.filePath)) {
            body['torrent_files'] = await Promise.all(group.map(row => TorrentFilePicker.readBase64(new SelectedTorrentFile(row.title, row.filePath))));
          }
          const result = await Http.post<Record<string, Object>>(path, body);
          if (!this.active) break;
          report.accept(group, result);
        } catch (e) {
          if (!this.active) break;
          const message = e instanceof HttpError ? pushMessage(e.detail || e.message) : '';
          report.issues.push((group[0].site || group[0].title) + ' · ' +
            (message || '推送未确认，请核对下载器'));
        }
        progress(report);
      }
      return report;
    } finally {
      this.pending = false;
    }
  }
}
