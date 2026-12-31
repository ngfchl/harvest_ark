import { API } from '../common/Api';
import { Http, HttpError } from '../common/Http';
import { AppTheme } from '../common/AppTheme';
import { SafeArea } from '../common/SafeArea';
import { ScheduleTask, CrontabItem, Downloader } from '../model/Models';
import { MigrationParameters, taskJsonArray, taskJsonObject } from '../model/TaskParameters';
import { FormField, FormHeader, FormSelect, FormSwitch } from './FormControls';

const MOVE_TASK = '种子迁移任务';

@Component
export struct ScheduleEditor {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  task: ScheduleTask | null = null;
  close: () => void = () => {};
  saved: () => void = () => {};
  @State draft: ScheduleTask = new ScheduleTask();
  @State expression: string = '1 * * * *';
  @State argsText: string = '[]';
  @State kwargsText: string = '{}';
  @State advanced: boolean = false;
  @State taskTypes: string[] = [];
  @State downloaders: Downloader[] = [];
  @State source: string = '';
  @State target: string = '';
  @State folders: string = '';
  @State skipChecking: boolean = false;
  @State removeSource: boolean = false;
  @State removeDistExcept: boolean = true;
  @State loading: boolean = true;
  @State saving: boolean = false;
  @State error: string = '';
  @State loadError: string = '';
  @State moveError: string = '';
  private disposed: boolean = false;
  private pathSerial: number = 0;

  aboutToAppear(): void {
    this.load();
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.pathSerial++;
  }

  private async load(): Promise<void> {
    this.loading = true;
    this.loadError = '';
    try {
      const types = await Http.get<string[]>(API.TASK_LIST);
      if (this.disposed) return;
      if (this.task) {
        this.draft = ScheduleTask.fromJson(this.task.toJson());
        this.argsText = this.draft.args || '[]';
        this.kwargsText = this.draft.kwargs || '{}';
        this.advanced = this.argsText.trim() !== '[]' || this.kwargsText.trim() !== '{}';
        if (!this.draft.crontab && this.draft.crontabId) {
          const list = await Http.get<Array<Record<string, Object>>>(API.CRONTAB_LIST);
          this.draft.crontab = list.map(CrontabItem.fromJson).find(cron => cron.id === this.draft.crontabId) ?? null;
          if (!this.draft.crontab) {
            this.loadError = '无法读取原执行时间，请刷新后重试';
            return;
          }
        }
        this.expression = this.draft.crontab?.expression ?? this.expression;
      }
      this.taskTypes = Array.from(new Set<string>(types.filter(value => !!value).concat([MOVE_TASK])));
      if (this.draft.task && !this.taskTypes.includes(this.draft.task)) this.taskTypes = [this.draft.task].concat(this.taskTypes);
      if (this.isMove()) {
        this.restoreMigration();
        this.loadDownloaders();
      }
    } catch {
      if (!this.disposed) this.loadError = '无法读取任务类型或原配置，请重试';
    } finally {
      if (!this.disposed) this.loading = false;
    }
  }

  private restoreMigration(): void {
    try {
      const parameters = MigrationParameters.from(this.argsText, this.kwargsText);
      this.source = parameters.source;
      this.target = parameters.target;
      this.folders = parameters.folders.join('\n');
      this.skipChecking = parameters.skipChecking;
      this.removeSource = parameters.removeSource;
      this.removeDistExcept = parameters.removeDistExcept;
    } catch {
      this.loadError = '原任务的参数格式无效，无法安全编辑';
    }
  }

  private isMove(): boolean {
    return this.draft.task.includes('种子迁移');
  }

  private async loadDownloaders(): Promise<void> {
    this.moveError = '';
    try {
      const list = await Http.get<Array<Record<string, Object>>>(API.DOWNLOADER_LIST, { 'with_status': 'true' });
      if (!this.disposed) {
        this.downloaders = list.map(Downloader.fromJson);
        if (!this.downloaders.length) this.moveError = '请先配置下载器';
      }
    } catch {
      if (!this.disposed) this.moveError = '下载器加载失败，点击重试';
    }
  }

  private targets(): Downloader[] {
    const source = this.downloaders.find(item => item.id === this.source);
    return this.downloaders.filter(item => !!source && item.host === source.host && item.id !== source.id);
  }

  private async path(item: Downloader): Promise<string> {
    if (item.savePath) return item.savePath;
    try {
      const raw = await Http.get<Record<string, Object>>(API.downloaderPreferences(item.id), { 'with_status': 'true' });
      return String(raw['save_path'] ?? raw['savePath'] ?? raw['download-dir'] ?? raw['download_dir'] ?? raw['downloadDir'] ?? '');
    } catch {
      return '';
    }
  }

  private async fillPaths(): Promise<void> {
    const source = this.downloaders.find(item => item.id === this.source);
    const target = this.targets().find(item => item.id === this.target);
    const serial = ++this.pathSerial;
    if (source && target) {
      const paths = await Promise.all([this.path(source), this.path(target)]);
      if (serial === this.pathSerial && paths[0] && paths[1]) this.folders = `${paths[0]}->${paths[1]}`;
    }
  }

  private prepareMove(): boolean {
    if (!this.source || !this.targets().some(item => item.id === this.target)) {
      this.error = '请选择同一主机上的两个不同下载器';
      return false;
    }
    const folders = this.folders.split('\n').map(value => value.trim()).filter(value => !!value);
    if (folders.some(value => value.split('->').length !== 2 || value.split('->').some(part => !part.trim()))) {
      this.error = '每行映射需要填写“源目录->目标目录”';
      return false;
    }
    try {
      const parameters = MigrationParameters.from(this.argsText, this.kwargsText);
      parameters.source = this.source;
      parameters.target = this.target;
      parameters.folders = folders;
      parameters.skipChecking = this.skipChecking;
      parameters.removeSource = this.removeSource;
      parameters.removeDistExcept = this.removeDistExcept;
      this.draft.args = this.argsText.trim() || '[]';
      this.kwargsText = parameters.apply(this.kwargsText);
      this.draft.kwargs = this.kwargsText;
      return true;
    } catch {
      this.error = 'args 必须是 JSON 数组，kwargs 必须是 JSON 对象';
      return false;
    }
  }

  private async save(): Promise<void> {
    if (this.saving) return;
    this.error = '';
    this.draft.name = this.draft.name.trim();
    if (!this.draft.name || !this.draft.task) {
      this.error = '请输入任务名称并选择任务类型';
      return;
    }
    const cron = CrontabItem.parse(this.expression, this.draft.crontabId);
    if (!cron) {
      this.error = 'Cron 需要五段有效值：分、时、日、月、星期';
      return;
    }
    if (this.isMove()) {
      if (!this.prepareMove()) return;
    } else {
      try {
        taskJsonArray(this.argsText);
        taskJsonObject(this.kwargsText);
        this.draft.args = this.argsText.trim() || '[]';
        this.draft.kwargs = this.kwargsText.trim() || '{}';
      } catch (error) {
        this.error = error instanceof Error ? error.message : '任务参数格式无效';
        return;
      }
    }
    this.draft.crontab = cron;
    this.saving = true;
    try {
      if (this.isMove() && this.removeSource) {
        const response = await this.getUIContext().getPromptAction().showDialog({
          title: '确认迁移后删除源种子？',
          message: '任务运行后将从源下载器删除迁移成功的种子。请先确认目录映射。',
          buttons: [{ text: '取消', color: AppTheme.currentTextSecondary }, { text: '确认保存', color: AppTheme.danger }]
        });
        if (this.disposed || response.index !== 1) return;
      }
      if (this.draft.id > 0) await Http.put<Object>(API.TASK_OPERATE, this.draft.toJson());
      else await Http.post<Object>(API.TASK_OPERATE, this.draft.toJson());
      if (!this.disposed) this.saved();
    } catch (error) {
      if (!this.disposed) this.error = error instanceof HttpError ? error.detail : '任务未保存';
    } finally {
      if (!this.disposed) this.saving = false;
    }
  }

  @Builder
  private advancedFields() {
    FormSwitch({ label: '高级参数', checked: this.advanced, change: (value: boolean) => this.advanced = value })
    if (this.advanced) {
      FormField({ label: '位置参数 args · JSON 数组', hint: '[]', value: this.argsText, multiline: true,
        change: (text: string) => this.argsText = text })
      FormField({ label: '关键字参数 kwargs · JSON 对象', hint: '{}', value: this.kwargsText, multiline: true,
        change: (text: string) => this.kwargsText = text })
      Text('未编辑的参数和迁移扩展字段会原样保留。').fontSize(12).fontColor(AppTheme.currentTextMuted)
    }
  }

  @Builder
  private migration() {
    if (this.moveError) Text(this.moveError).fontColor(AppTheme.danger).fontSize(13).onClick(() => this.loadDownloaders())
    FormSelect({ label: '源下载器', values: this.downloaders.map(item => item.name),
      selectedIndex: this.downloaders.findIndex(item => item.id === this.source), change: (index: number) => {
        this.source = this.downloaders[index].id;
        this.target = this.targets()[0]?.id ?? '';
        if (!this.folders) this.fillPaths();
      } })
    FormSelect({ label: '目标下载器（同一主机）', values: this.targets().map(item => item.name),
      hint: this.source ? '无可选目标' : '请先选择源下载器',
      selectedIndex: this.targets().findIndex(item => item.id === this.target), change: (index: number) => {
        this.target = this.targets()[index].id;
        if (!this.folders) this.fillPaths();
      } })
    FormField({ label: '目录映射 · 每行一条', hint: '/source->/target', value: this.folders, multiline: true,
      change: (text: string) => {
        this.pathSerial++;
        this.folders = text;
      } })
    if (this.source && this.target) {
      Text('填入下载器默认路径').fontSize(13).fontColor(AppTheme.currentAccent).onClick(() => this.fillPaths())
    }
    FormSwitch({ label: '跳过校验', checked: this.skipChecking, change: (value: boolean) => this.skipChecking = value })
    FormSwitch({ label: '迁移后删除源种子', checked: this.removeSource, change: (value: boolean) => this.removeSource = value })
    FormSwitch({ label: '删除目标中未迁移的其他种子', checked: this.removeDistExcept,
      change: (value: boolean) => this.removeDistExcept = value })
  }

  build() {
    Column({ space: 14 }) {
      FormHeader({ title: this.task ? '编辑计划任务' : '新建计划任务', close: this.close })
      if (this.loading) {
        LoadingProgress().width(32).height(32)
      } else if (this.loadError) {
        Text(this.loadError).fontColor(AppTheme.danger).fontSize(14)
        Button('重新加载').height(44).onClick(() => this.load())
          .type(ButtonType.Normal)
          .borderRadius(AppTheme.radiusButton)
      } else {
        Scroll() {
          Column({ space: 14 }) {
            FormField({ label: '任务名称', value: this.draft.name, hint: '例如：每日签到',
              change: (text: string) => this.draft.name = text })
            FormSelect({ label: '任务类型', values: this.taskTypes, selectedIndex: this.taskTypes.indexOf(this.draft.task),
              change: (index: number) => {
                this.draft.task = this.taskTypes[index];
                if (this.isMove()) {
                  this.restoreMigration();
                  if (!this.downloaders.length) this.loadDownloaders();
                }
              } })
            FormField({ label: '执行时间 · Cron', value: this.expression, hint: '分 时 日 月 星期',
              change: (text: string) => this.expression = text })
            Row({ space: 8 }) {
              Button('每小时').fontSize(12).height(44).layoutWeight(1).onClick(() => this.expression = '0 * * * *')
                .type(ButtonType.Normal)
                .borderRadius(AppTheme.radiusButton)
                Button('每日零点').fontSize(12).height(44).layoutWeight(1).onClick(() => this.expression = '0 0 * * *')
                  .type(ButtonType.Normal)
                  .borderRadius(AppTheme.radiusButton)
                Button('工作日 8 点').fontSize(12).height(44).layoutWeight(1).onClick(() => this.expression = '0 8 * * 1-5')
                  .type(ButtonType.Normal)
                  .borderRadius(AppTheme.radiusButton)
            }
            Text('分 时 日 月 星期，支持 *、范围、逗号列表和步长，如 */15 * * * *。')
              .fontSize(12).fontColor(AppTheme.currentTextMuted)
            FormField({ label: '任务描述', value: this.draft.description, hint: '选填',
              change: (text: string) => this.draft.description = text })
            if (this.isMove()) this.migration()
            this.advancedFields()
            FormSwitch({ label: '启用任务', checked: this.draft.enabled,
              change: (value: boolean) => this.draft.enabled = value })
          }.width('100%').alignItems(HorizontalAlign.Start).enabled(!this.saving)
        }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(212) }).width('100%').align(Alignment.TopStart)
        if (this.error) Text(this.error).fontSize(13).fontColor(AppTheme.danger)
        Button(this.saving ? '保存中…' : '保存任务').width('100%').height(44).backgroundColor(AppTheme.currentAccent)
          .enabled(!this.saving).onClick(() => this.save())
          .type(ButtonType.Normal)
          .borderRadius(AppTheme.radiusButton)
      }
    }.width('100%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).backgroundColor(AppTheme.currentCardBackground)
    .padding({ left: 20, right: 20, top: 10, bottom: SafeArea.bottomPadding + 12 })
  }
}
