import { common } from '@kit.AbilityKit';
import { AppTheme } from '../common/AppTheme';
import { DataTransfer } from '../common/DataTransfer';
import { HttpError } from '../common/Http';
import { IMPORT_NAMES, ImportKind, ImportResult } from '../model/Transfer';
import { FormSwitch } from './FormControls';
import { ActionLink, confirmAction } from './PageControls';

@Component
export struct ImportTools {
  siteConfigs: boolean = false;
  imported: () => void = () => {};
  @State busy: boolean = false;
  @State overwrite: boolean = false;
  @State message: string = '';
  @State error: string = '';
  @State taskId: string = '';
  private disposed: boolean = false;

  aboutToDisappear(): void {
    this.disposed = true;
  }

  private warning(kind: ImportKind): string {
    if (kind === ImportKind.Toml) return this.overwrite ? '将覆盖服务器上的同名站点配置。' : '将跳过已有同名配置。';
    if (kind === ImportKind.Ptpp || kind === ImportKind.Ptd) return '将上传所选备份，可能替换已有站点的 Cookie。';
    return '将导入到当前服务器，可能覆盖已有数据。请先导出备份。';
  }

  private async run(kind?: ImportKind): Promise<void> {
    if (this.busy) return;
    const ctx = this.getUIContext();
    const transfer = new DataTransfer(ctx.getHostContext() as common.UIAbilityContext);
    this.busy = true;
    this.error = '';
    this.message = '';
    this.taskId = '';
    try {
      if (kind === undefined) {
        if (!await confirmAction(ctx, '导出完整备份', '备份中可能包含站点凭据，请保存到安全的私人位置。')) return;
        if (await transfer.exportBackup()) this.message = '已保存 ZIP 备份';
      } else {
        const result: ImportResult | null = await transfer.upload(kind, this.overwrite, async (files: string) => {
          if (this.disposed) return false;
          return confirmAction(ctx, '导入' + IMPORT_NAMES[kind], files + '\n\n' + this.warning(kind), true);
        });
        if (!result || this.disposed) return;
        this.message = result.message;
        this.error = result.failed.join('\n');
        this.taskId = result.taskId;
        if (result.successes) this.imported();
      }
    } catch (e) {
      if (this.disposed) return;
      if (e instanceof HttpError) this.error = e.detail;
      else if (e instanceof Error && e.name === 'Error') this.error = e.message;
      else this.error = '文件操作未完成，请检查文件和可用空间';
    } finally {
      if (!this.disposed) this.busy = false;
    }
  }

  build() {
    Column({ space: 12 }) {
      Text(this.siteConfigs ? '导入站点配置' : '数据导入导出').fontSize(16).fontWeight(FontWeight.Bold)
        .fontColor(AppTheme.currentTextPrimary).width('100%')
      if (this.siteConfigs) {
        Text('选择一个或多个 .toml 文件，每次最多 20 个。').fontSize(13).fontColor(AppTheme.currentTextMuted).width('100%')
        FormSwitch({ label: '覆盖同名配置', checked: this.overwrite, change: value => this.overwrite = value })
        ActionLink({ label: '选择 TOML 配置', action: () => this.run(ImportKind.Toml) })
      } else {
        Text('完整备份使用 ZIP 格式。旧版数据库仅支持 .sqlite3。').fontSize(13)
          .fontColor(AppTheme.currentTextMuted).width('100%')
        Row({ space: 8 }) {
          ActionLink({ label: '导出完整备份', grow: true, action: () => this.run() }).layoutWeight(1).width('100%')
          ActionLink({ label: '恢复备份', danger: true, grow: true, action: () => this.run(ImportKind.Backup) }).layoutWeight(1).width('100%')
        }.width('100%')
        ActionLink({ label: '导入旧 SQLite 数据库', action: () => this.run(ImportKind.Sqlite) })
        Divider().color(AppTheme.currentBorder)
        Text('PTPP 请选择 ZIP 备份。PT-depiler 支持 .ptd、.json 和 .zip。').fontSize(13)
          .fontColor(AppTheme.currentTextMuted).width('100%')
        Row({ space: 8 }) {
          ActionLink({ label: '导入 PTPP', grow: true, action: () => this.run(ImportKind.Ptpp) }).layoutWeight(1).width('100%')
          ActionLink({ label: '导入 PT-depiler', grow: true, action: () => this.run(ImportKind.Ptd) }).layoutWeight(1).width('100%')
        }.width('100%')
      }
      if (this.busy) {
        LoadingProgress().height(30).width(30)
      }
      if (this.message) {
        Text(this.message).fontSize(14).fontColor(AppTheme.currentTextPrimary).copyOption(CopyOptions.LocalDevice)
      }
      if (this.taskId) {
        ActionLink({ label: '查看执行记录', action: () => {
          AppStorage.setOrCreate('openTaskResult', this.taskId);
          AppStorage.setOrCreate('shellTab', 4);
          this.getUIContext().getRouter().back();
        } })
      }
      if (this.error) {
        Text(this.error).fontSize(13).fontColor(AppTheme.danger)
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding(16).enabled(!this.busy)
    .borderRadius(AppTheme.radiusCard).backgroundColor(AppTheme.currentCardBackground)
  }
}
