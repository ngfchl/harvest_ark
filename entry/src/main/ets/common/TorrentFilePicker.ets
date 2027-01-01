import { fileIo as fs, picker } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { SelectedTorrentFile } from '../model/TorrentFile';

export class TorrentFilePicker {
  private context: common.UIAbilityContext;
  private picker: picker.DocumentViewPicker;

  constructor(context: common.UIAbilityContext) {
    this.context = context;
    this.picker = new picker.DocumentViewPicker(context);
  }

  async select(): Promise<SelectedTorrentFile[]> {
    const options = new picker.DocumentSelectOptions();
    options.fileSuffixFilters = ['.torrent'];
    options.maxSelectNumber = 20;
    const uris = await this.picker.select(options);
    const selected: SelectedTorrentFile[] = [];
    try {
      for (const uri of uris) {
        const file = await fs.open(uri, fs.OpenMode.READ_ONLY);
        let path = '';
        try {
          const stat = await fs.stat(file.fd);
          if (!stat.size || stat.size > 64 * 1024 * 1024) throw new Error('种子文件应大于 0 且不超过 64 MiB');
          const header = new ArrayBuffer(Math.min(stat.size, 4096));
          const count = await fs.read(file.fd, header);
          const bytes = new Uint8Array(header, 0, count);
          if (bytes[0] !== 100 || bytes[1] !== 56 || bytes[2] !== 58 ||
            !new util.TextDecoder().decodeToString(bytes).includes('announce')) {
            throw new Error('所选文件不是有效的 .torrent 文件');
          }
          const decoded = decodeURIComponent(uri.split('/').pop()?.split('?')[0] ?? '');
          const name = decoded || 'selected.torrent';
          if (!name.toLowerCase().endsWith('.torrent') || /[\x00-\x1f"\\/]/.test(name)) {
            throw new Error('种子文件名无效');
          }
          path = this.context.cacheDir + '/harvest-torrent-' + util.generateRandomUUID() + '.torrent';
          await fs.copyFile(file.fd, path);
          if ((await fs.stat(path)).size !== stat.size) throw new Error('种子文件读取不完整');
          selected.push(new SelectedTorrentFile(name, path));
        } finally {
          await fs.close(file);
        }
      }
      return selected;
    } catch (e) {
      await TorrentFilePicker.cleanup(selected);
      throw e instanceof Error ? e : new Error('种子文件读取失败');
    }
  }

  static async cleanup(files: SelectedTorrentFile[]): Promise<void> {
    for (const file of files) {
      try { await fs.unlink(file.path); } catch {}
    }
  }

  static async readBase64(file: SelectedTorrentFile): Promise<string> {
    const opened = await fs.open(file.path, fs.OpenMode.READ_ONLY);
    try {
      const stat = await fs.stat(opened.fd);
      const bytes = new ArrayBuffer(stat.size);
      let offset = 0;
      while (offset < stat.size) {
        const count = await fs.read(opened.fd, bytes, { offset });
        if (!count) throw new Error('种子文件读取不完整');
        offset += count;
      }
      return new util.Base64Helper().encodeToStringSync(new Uint8Array(bytes));
    } finally {
      await fs.close(opened);
    }
  }

}
