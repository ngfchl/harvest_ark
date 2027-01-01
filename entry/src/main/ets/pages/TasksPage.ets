import { MarkdownText } from '../components/MarkdownText';
import { formattedResult } from '../model/Markdown';
import { redactLog } from '../model/Redaction';
import { Clipboard } from '../common/Clipboard';
import { ListRefresh, ListSwipeAction, performSwipeAction } from '../components/ListInteractions';
import { AppState } from '../state/AppState';
import { Http, HttpError } from '../common/Http';
import { API } from '../common/Api';
import { ScheduleTask, CrontabItem, TaskResult } from '../model/Models';
import { AppTheme } from '../common/AppTheme';
import { EmptyView, ErrorView, LoadingView } from '../components/Widgets';
import { FormHeader } from '../components/FormControls';
import { MoreIconButton } from '../components/PageControls';
import { ScheduleEditor } from '../components/ScheduleEditor';
import { SafeArea } from '../common/SafeArea';
import { ScreenshotService, ScreenshotTarget } from '../common/Screenshot';

enum TaskPanel { Menu, Editor, Result }

@Component
export struct TasksPage {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  @StorageLink('shellTab') shellTab: number = 2;
  @StorageLink('appForeground') foreground: boolean = true;
  @StorageLink('shellVisible') visible: boolean = true;
  @Prop @Watch('autoRefresh') refreshRevision: number = 0;
  @StorageLink('openTaskResult') @Watch('openResult') resultRequest: string = '';
  @State currentTab: number = 0;
  @State tasks: ScheduleTask[] = [];
  @State results: TaskResult[] = [];
  @State loading: boolean = true;
  @State error: string = '';
  @State menuVisible: boolean = false;
  @State menuTask: ScheduleTask | null = null;
  @State panel: TaskPanel = TaskPanel.Menu;
  @State detail: TaskResult = new TaskResult();
  @State detailError: string = '';
  @State fetchingDetail: boolean = false;
  @State saving: boolean = false;
  @State revision: number = 0;
  @State query: string = '';
  private serial: number = 0;
  private detailSerial: number = 0;
  private detailTimer: number = -1;
  private sessionRevision: number = AppState.I.sessionRevision;
  private disposed: boolean = false;
  private scroller: ListScroller = new ListScroller();
  private screenshotTarget: ScreenshotTarget = new ScreenshotTarget('harvest-tasks-content', this.scroller);

  aboutToAppear(): void {
    ScreenshotService.register(4, this.screenshotTarget);
    if (this.resultRequest) this.openResult();
    else this.load();
  }

  private openResult(): void {
    if (!this.resultRequest) return;
    this.currentTab = 1;
    this.query = this.resultRequest;
    this.resultRequest = '';
    this.load();
  }

  private autoRefresh(): void {
    if (this.shellTab !== 4) return;
    if (!this.loading && !this.saving && !this.menuVisible) this.load();
  }

  aboutToDisappear(): void {
    ScreenshotService.unregister(4, this.screenshotTarget);
    this.disposed = true;
    this.serial++;
    this.detailSerial++;
    clearTimeout(this.detailTimer);
  }

  private toast(message: string): void {
    if (!this.disposed) {
      this.getUIContext().getPromptAction().showToast({ message: message });
    }
  }

  private selectTab(index: number): void {
    if (index !== this.currentTab) {
      this.currentTab = index;
      this.query = '';
      this.load();
    }
  }

  private async load(): Promise<void> {
    const request = ++this.serial;
    const schedule = this.currentTab === 0;
    this.loading = true;
    this.error = '';
    try {
      const raw = await Http.get<Object>(schedule ? API.TASK_OPERATE : API.taskResults());
      if (request !== this.serial) {
        return;
      }
      const rows = this.rows(raw);
      if (schedule) {
        const tasks = rows.map(ScheduleTask.fromJson);
        if (tasks.some(task => task.crontabId > 0 && !task.crontab)) {
          const list = await Http.get<Object>(API.CRONTAB_LIST).catch(() => new Array<Object>());
          if (request !== this.serial) {
            return;
          }
          const crons = this.rows(list).map(CrontabItem.fromJson);
          tasks.forEach(task => {
            if (!task.crontab && task.crontabId) {
              task.crontab = crons.find(cron => cron.id === task.crontabId) ?? null;
            }
          });
        }
        this.tasks = tasks;
      } else {
        this.results = rows.map(TaskResult.fromJson);
      }
      this.revision++;
    } catch (error) {
      if (request === this.serial) {
        this.error = error instanceof HttpError ? error.detail : '任务数据加载失败';
      }
    } finally {
      if (request === this.serial) {
        this.loading = false;
      }
    }
  }

  private rows(raw: Object): Array<Record<string, Object>> {
    if (Array.isArray(raw)) {
      return raw as Array<Record<string, Object>>;
    }
    if (raw) {
      const wrap = raw as Record<string, Object>;
      for (const key of ['results', 'list', 'items', 'records', 'data']) {
        if (Array.isArray(wrap[key])) {
          return wrap[key] as Array<Record<string, Object>>;
        }
      }
    }
    return [];
  }

  private async exec(task: ScheduleTask): Promise<void> {
    if (this.saving) {
      return;
    }
    this.saving = true;
    try {
      await Http.get<Object>(API.taskExec(task.id));
      this.toast(`${task.name} 已触发执行`);
    } catch {
      this.toast(`${task.name} 执行失败`);
    } finally {
      if (!this.disposed) {
        this.saving = false;
      }
    }
  }

  private async toggleEnabled(task: ScheduleTask, next: boolean): Promise<void> {
    if (this.saving || task.enabled === next) {
      return;
    }
    this.saving = true;
    try {
      await Http.put<Object>(API.TASK_OPERATE, { 'id': task.id, 'enabled': next } as Record<string, Object>);
      if (!this.disposed) {
        const current = this.tasks.find(item => item.id === task.id);
        if (current) {
          current.enabled = next;
        }
        this.toast(next ? '已启用' : '已停用');
      }
    } catch {
      this.toast('状态切换失败，已恢复原状态');
    } finally {
      if (!this.disposed) {
        this.revision++;
        this.saving = false;
      }
    }
  }

  @Builder
  private taskSwipeStart(task: ScheduleTask) {
    ListSwipeAction('执行', false, this.saving, () => performSwipeAction(this.scroller, () => this.exec(task)))
  }

  @Builder
  private taskSwipeEnd(task: ScheduleTask) {
    ListSwipeAction('编辑', false, this.saving, () => performSwipeAction(this.scroller, () => this.openEditor(task)))
  }

  @Builder
  private resultSwipeStart(result: TaskResult) {
    ListSwipeAction('详情', false, false, () => performSwipeAction(this.scroller, () => this.showResult(result)))
  }

  private async copyResultItem(result: TaskResult): Promise<void> {
    try {
      await Clipboard.copy(formattedResult(result.summary));
      this.toast('已复制执行结果');
    } catch {
      this.toast('复制失败');
    }
  }

  @Builder
  private resultSwipeEnd(result: TaskResult) {
    ListSwipeAction('复制', false, false, () => performSwipeAction(this.scroller, () => this.copyResultItem(result)))
  }

  private openEditor(task: ScheduleTask | null): void {
    this.menuTask = task;
    this.panel = TaskPanel.Editor;
    this.menuVisible = true;
  }

  private async showResult(result: TaskResult): Promise<void> {
    clearTimeout(this.detailTimer);
    const serial = ++this.detailSerial;
    this.detail = result;
    this.detailError = '';
    this.panel = TaskPanel.Result;
    this.menuVisible = true;
    await this.fetchResult(result, serial);
  }

  private async fetchResult(result: TaskResult, serial: number): Promise<void> {
    if (!result.displayId || serial !== this.detailSerial || this.sessionRevision !== AppState.I.sessionRevision) return;
    if (!this.foreground || !this.visible || this.shellTab !== 4) {
      this.detailTimer = setTimeout(() => this.fetchResult(result, serial), 5000);
      return;
    }
    const oldStatus = this.detail.status;
    this.fetchingDetail = true;
    try {
      const raw = await Http.get<Record<string, Object>>(API.taskResultDetail(result.displayId));
      if (serial === this.detailSerial && this.sessionRevision === AppState.I.sessionRevision && raw) {
        const detail = TaskResult.fromJson(raw);
        detail.name = detail.name || result.name;
        detail.taskId = result.displayId;
        detail.summary = detail.summary || result.summary;
        detail.status = detail.status || result.status;
        detail.createdAt = detail.createdAt || result.createdAt;
        detail.finishedAt = detail.finishedAt || result.finishedAt;
        this.detail = detail;
        this.detailError = '';
        if (detail.status !== oldStatus) {
          const index = this.results.findIndex(item => item.displayId === result.displayId);
          if (index >= 0) {
            const rows = this.results.slice();
            rows[index] = detail;
            this.results = rows;
            this.revision++;
          }
        }
      }
    } catch {
      if (serial === this.detailSerial) {
        this.detailError = '详情加载失败，当前显示列表摘要';
      }
    } finally {
      if (serial === this.detailSerial && this.sessionRevision === AppState.I.sessionRevision) {
        this.fetchingDetail = false;
        if (this.menuVisible && this.detail.active) {
          this.detailTimer = setTimeout(() => this.fetchResult(this.detail, serial), 5000);
        }
      }
    }
  }

  private async copyResult(): Promise<void> {
    try {
      await Clipboard.copy(formattedResult(this.detail.summary));
      this.toast('结果已复制');
    } catch {
      this.toast('复制失败');
    }
  }

  private async confirmResult(result: TaskResult | null): Promise<void> {
    if (this.saving || (result && (!result.displayId || !(result.active || result.isFailure || result.isSuccess)))) {
      return;
    }
    const label = !result ? '清空全部执行记录' : result.active ? '取消任务' : '删除记录';
    const path = result ? API.taskResultDetail(result.displayId) : API.taskResults();
    this.saving = true;
    try {
      const answer = await this.getUIContext().getPromptAction().showDialog({
        title: label, message: result ? `确定对「${result.name || result.displayId}」执行此操作吗？` : '全部执行记录将被删除，无法恢复。计划任务不会删除。',
        buttons: [{ text: '返回', color: AppTheme.currentTextSecondary }, { text: label, color: AppTheme.danger }]
      });
      if (answer.index !== 1 || this.disposed) {
        return;
      }
      if (result?.active) {
        await Http.put<Object>(path, {} as Record<string, Object>);
      } else {
        await Http.delete<Object>(path);
      }
      if (!this.disposed) {
        this.menuVisible = false;
        this.toast(`${label}请求成功`);
        this.load();
      }
    } catch (error) {
      if (error instanceof HttpError) {
        this.toast(error.detail);
      }
    } finally {
      if (!this.disposed) {
        this.saving = false;
      }
    }
  }

  private matches(text: string): boolean {
    return text.toLowerCase().includes(this.query.trim().toLowerCase());
  }

  private visibleTasks(): ScheduleTask[] {
    return this.tasks.filter(task => this.matches(`${task.name} ${task.task} ${task.description}`));
  }

  private visibleResults(): TaskResult[] {
    return this.results.filter(item => this.matches(`${item.name} ${item.status} ${item.label} ${item.displayId}`));
  }

  @Builder
  private sheet() {
    if (this.panel === TaskPanel.Editor) {
      ScheduleEditor({ task: this.menuTask, close: () => this.menuVisible = false, saved: () => {
        this.menuVisible = false;
        this.toast('任务已保存');
        this.load();
      } })
    } else if (this.panel === TaskPanel.Result) {
      this.resultDetail()
    } else {
      this.taskMenuSheet()
    }
  }

  @Builder
  private resultDetail() {
    Column({ space: 12 }) {
      FormHeader({ title: this.detail.name || '执行详情', actionLabel: '关闭', close: () => this.menuVisible = false })
      Row({ space: 10 }) {
        Text(this.detail.label).fontColor(this.statusColor(this.detail.status)).fontSize(14)
        Text(this.detail.displayId).fontSize(12).fontColor(AppTheme.currentTextMuted).copyOption(CopyOptions.InApp).layoutWeight(1)
        if (this.fetchingDetail) {
          LoadingProgress().width(20).height(20)
        } else if (this.detail.displayId) {
          Text('刷新').fontSize(14).fontColor(AppTheme.currentAccent).onClick(() => this.showResult(this.detail))
        }
      }.width('100%')
      if (this.detailError) {
        Text(this.detailError).fontSize(13).fontColor(AppTheme.danger)
      }
      if (this.detail.createdAt) {
        Text(`开始   ${this.detail.createdAt}`).fontSize(13).fontColor(AppTheme.currentTextSecondary).width('100%')
      }
      if (this.detail.finishedAt) {
        Text(`结束   ${this.detail.finishedAt}`).fontSize(13).fontColor(AppTheme.currentTextSecondary).width('100%')
      }
      Scroll() {
        MarkdownText({ content: redactLog(formattedResult(this.detail.summary)) || '暂无结果内容' })
      }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(295) }).width('100%').align(Alignment.TopStart)
      Button('复制完整结果').height(44).width('100%').enabled(!!this.detail.summary)
        .fontColor(AppTheme.currentAccent).backgroundColor(AppTheme.accentLight).onClick(() => this.copyResult())
        .type(ButtonType.Normal)
        .borderRadius(AppTheme.radiusButton)
        if (this.detail.displayId && (this.detail.active || this.detail.isSuccess || this.detail.isFailure)) {
        Button(this.detail.active ? '取消任务' : '删除记录').fontColor(AppTheme.danger)
          .backgroundColor(AppTheme.currentBackground).width('100%').enabled(!this.saving && !this.fetchingDetail)
          .onClick(() => this.confirmResult(this.detail))
          .type(ButtonType.Normal)
          .borderRadius(AppTheme.radiusButton)
      }
    }.width('100%').constraintSize({ maxHeight: SafeArea.sheetMaxHeight }).backgroundColor(AppTheme.currentCardBackground)
    .padding({ left: 20, right: 20, top: 10, bottom: SafeArea.bottomPadding + 12 })
  }

  build() {
    Column({ space: 8 }) {
      Row() {
        this.tabItem('计划任务', 0)
        this.tabItem('执行记录', 1)
      }.width('100%').height(42).padding({ left: 16, right: 16 })
      Row({ space: 8 }) {
        TextInput({ text: this.query, placeholder: this.currentTab === 0 ? '筛选计划任务' : '按任务、状态或编号查找' })
          .layoutWeight(1).height(38).fontSize(13).fontColor(AppTheme.currentTextPrimary)
          .backgroundColor(AppTheme.currentCardBackground).cancelButton({ style: CancelButtonStyle.INPUT })
          .onChange(value => this.query = value)
        Button('刷新').fontSize(13).height(44).width('auto').enabled(!this.loading && !this.saving)
          .backgroundColor(AppTheme.currentCardBackground).fontColor(AppTheme.currentTextSecondary).onClick(() => this.load())
          .type(ButtonType.Normal)
          .borderRadius(AppTheme.radiusButton)
          if (this.currentTab === 0) {
          Button('新建').fontSize(13).height(44).width('auto').backgroundColor(AppTheme.currentAccent).onClick(() => this.openEditor(null))
            .type(ButtonType.Normal)
            .borderRadius(AppTheme.radiusButton)
        } else if (this.results.length && !this.error) {
          Button('清空').fontSize(13).height(44).width('auto').backgroundColor(AppTheme.currentCardBackground)
            .fontColor(AppTheme.danger).enabled(!this.saving && !this.loading).onClick(() => this.confirmResult(null))
            .type(ButtonType.Normal)
            .borderRadius(AppTheme.radiusButton)
        }
      }.width('100%').padding({ left: 16, right: 16 })
      if (this.loading) {
        LoadingView()
      } else if (this.error) {
        ErrorView(this.error)
        Button('重试').onClick(() => this.load())
          .type(ButtonType.Normal)
          .borderRadius(AppTheme.radiusButton)
      } else if (this.currentTab === 0) {
        if (this.visibleTasks().length) {
          this.scheduleContent()
        } else {
          ListRefresh({ refresh: () => this.load() }) {
            EmptyView(this.query ? '没有匹配的计划任务' : '暂无计划任务')
          }
        }
      } else if (this.visibleResults().length) {
        this.resultContent()
      } else {
        ListRefresh({ refresh: () => this.load() }) {
          EmptyView(this.query ? '没有匹配的执行记录' : '暂无执行记录')
        }
      }
    }.width('100%').height('100%')
    .bindSheet(this.menuVisible, this.sheet(), { radius: AppTheme.sheetRadius,
      height: SheetSize.FIT_CONTENT,
      showClose: false,
      backgroundColor: AppTheme.currentCardBackground,
      onDisappear: () => {
        this.menuVisible = false;
        this.fetchingDetail = false;
        this.detailSerial++;
        clearTimeout(this.detailTimer);
      }
    })
  }

  @Builder
  private tabItem(label: string, index: number) {
    Column() {
      Text(label)
        .fontSize(15)
        .fontWeight(this.currentTab === index ? FontWeight.Bold : FontWeight.Normal)
        .fontColor(this.currentTab === index ? AppTheme.currentAccent : AppTheme.currentTextMuted)
      Divider()
        .strokeWidth(2)
        .color(this.currentTab === index ? AppTheme.currentAccent : Color.Transparent)
        .margin({ top: 4 })
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .onClick(() => this.selectTab(index))
  }

  @Builder
  private scheduleContent() {
    ListRefresh({ refresh: () => this.load() }) {
    List({ space: 10, scroller: this.scroller }) {
      ForEach(this.visibleTasks(), (t: ScheduleTask) => {
        ListItem() {
          this.taskCard(t)
        }.swipeAction({ start: this.taskSwipeStart(t), end: this.taskSwipeEnd(t), edgeEffect: SwipeEdgeEffect.Spring })
      }, (t: ScheduleTask) => `${this.revision}:${t.id}`)
    }
    .id('harvest-tasks-content')
    .listDirection(Axis.Vertical)
    .scrollBar(BarState.Auto)
    .padding({ left: 16, right: 16 })
    .contentEndOffset(80 + SafeArea.bottomPadding)
    .height('100%')
    }
  }

  @Builder
  private taskCard(t: ScheduleTask) {
    Row({ space: 0 }) {
      // 左侧状态色条（自适应内容高度）
      Column()
        .width(3)
        .constraintSize({ minHeight: 70 })
        .borderRadius({ topLeft: 14, bottomLeft: 14 })
        .backgroundColor(t.enabled ? AppTheme.currentAccent : AppTheme.textDisabled)

      Column({ space: 8 }) {
        Row({ space: 12 }) {
          Column({ space: 4 }) {
            Text(t.name.length > 0 ? t.name : t.task)
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(AppTheme.currentTextPrimary)
            if (t.description.length > 0) {
              Text(t.description)
                .fontSize(12)
                .fontColor(AppTheme.currentTextMuted)
                .maxLines(2)
            }
            Row({ space: 8 }) {
              if (t.crontab !== null) {
                Text(`⏰ ${t.crontab.expression}`)
                  .fontSize(11)
                  .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
                  .fontColor(AppTheme.currentAccent)
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                  .borderRadius(6)
                  .backgroundColor(AppTheme.accentLight)
              }
              Text(t.enabled ? '已启用' : '已停用')
                .fontSize(11)
                .fontColor(t.enabled ? AppTheme.success : AppTheme.textDisabled)
                .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                .borderRadius(6)
                .backgroundColor(t.enabled ? AppTheme.successLight : AppTheme.currentBackground)
            }
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Toggle({ type: ToggleType.Switch, isOn: t.enabled })
            .selectedColor(AppTheme.currentAccent)
            .enabled(!this.saving)
            .onChange((isOn: boolean) => this.toggleEnabled(t, isOn))
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Row({ space: 6 }) {
          Button('执行')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .width(72)
            .height(32)
            .responseRegion(AppTheme.touchRegion(32))
            .fontColor(AppTheme.onAccent)
            .backgroundColor(AppTheme.currentAccent)
            .onClick(() => this.exec(t))
            .type(ButtonType.Normal)
            .borderRadius(AppTheme.radiusButton)
            Button('编辑')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .width(72)
            .height(32)
            .responseRegion(AppTheme.touchRegion(32))
            .fontColor(AppTheme.currentTextSecondary)
            .backgroundColor(AppTheme.currentBackground)
            .border({ width: 0.5, color: AppTheme.currentBorder })
            .onClick(() => this.openEditor(t))
              .type(ButtonType.Normal)
              .borderRadius(AppTheme.radiusButton)
            MoreIconButton({
            label: '更多任务操作',
            buttonSize: 32,
            buttonBackground: AppTheme.currentSurface,
            buttonForeground: AppTheme.currentTextMuted,
            action: () => this.showTaskMenu(t)
          })
        }
        .width('100%')
        .justifyContent(FlexAlign.End)
      }
      .padding(AppTheme.spaceInner)
      .layoutWeight(1)
    }
    .borderRadius(AppTheme.radiusCard)
    .backgroundColor(AppTheme.currentCardBackground)
    .border({ width: 0.5, color: AppTheme.currentBorder })
    .shadow({ radius: 8, color: AppTheme.currentShadow, offsetY: 2 })
    .width('100%')
    .gesture(LongPressGesture().onAction(() => this.showTaskMenu(t)))
  }

  /** 任务操作菜单：bindSheet 底部菜单（对应原项目任务上下文菜单） */
  private showTaskMenu(task: ScheduleTask): void {
    this.panel = TaskPanel.Menu;
    this.menuTask = task;
    this.menuVisible = true;
  }

  /** 删除任务：DELETE /api/option/schedule/{id} */
  private async removeTask(task: ScheduleTask): Promise<void> {
    try {
      await Http.delete<Object>(`${API.TASK_OPERATE}/${task.id}`);
      this.toast(`${task.name} 已删除`);
      if (!this.disposed) {
        this.load();
      }
    } catch (e) {
      this.toast('删除失败');
    }
  }

  /** 通用菜单行 */
  @Builder
  private menuRow(label: string, color: string, action: () => void) {
    Row() {
      Text(label)
        .fontSize(14)
        .fontColor(color)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .onClick(() => {
      this.menuVisible = false;
      action();
    })
  }

  /** 任务菜单 sheet 内容 */
  @Builder
  private taskMenuSheet() {
    Column({ space: 2 }) {
      Text(this.menuTask !== null ? this.menuTask.name : '')
        .fontSize(13)
        .fontWeight(FontWeight.Bold)
        .fontColor(AppTheme.currentTextMuted)
        .padding({ left: 16, top: 14, bottom: 6 })
        .width('100%')
      this.menuRow('立即执行', AppTheme.currentAccent, () => this.exec(this.menuTask!))
      this.menuRow(this.menuTask !== null && this.menuTask.enabled ? '停用' : '启用', AppTheme.currentTextPrimary,
        () => this.toggleEnabled(this.menuTask!, !this.menuTask!.enabled))
      this.menuRow('删除', AppTheme.danger, () => {
        AlertDialog.show({
          title: '删除任务',
          message: `确定删除任务「${this.menuTask!.name}」？`,
          primaryButton: {
            value: '取消',
            action: () => {}
          },
          secondaryButton: {
            value: '删除',
            fontColor: AppTheme.danger,
            action: () => this.removeTask(this.menuTask!)
          }
        });
      })
    }
    .width('100%')
    .padding({ bottom: SafeArea.bottomPadding })
  }

  @Builder
  private resultContent() {
    ListRefresh({ refresh: () => this.load() }) {
    List({ space: 10, scroller: this.scroller }) {
      ForEach(this.visibleResults(), (r: TaskResult) => {
        ListItem() {
          this.resultCard(r)
        }.swipeAction({ start: this.resultSwipeStart(r), end: this.resultSwipeEnd(r), edgeEffect: SwipeEdgeEffect.Spring })
      }, (r: TaskResult, index: number) => `${this.revision}:${r.displayId}:${index}`)
    }
    .listDirection(Axis.Vertical)
    .scrollBar(BarState.Auto)
    .padding({ left: 16, right: 16 })
    .contentEndOffset(80 + SafeArea.bottomPadding)
    .height('100%')
    }
  }

  @Builder
  private resultCard(r: TaskResult) {
    Column({ space: 8 }) {
      Row({ space: 10 }) {
        // 状态图标容器
        Column() {
          Text(this.statusIcon(r.status))
            .fontSize(16)
        }
        .width(32)
        .height(32)
        .justifyContent(FlexAlign.Center)
        .borderRadius(10)
        .backgroundColor(AppTheme.tint(this.statusColor(r.status), '14'))
        .border({ width: 0.5, color: AppTheme.tint(this.statusColor(r.status), '26') })

        Text(r.name.length > 0 ? r.name : '未命名任务')
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.currentTextPrimary)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        // 状态徽章
        Text(r.label)
          .fontSize(10)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.statusColor(r.status))
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .borderRadius(8)
          .backgroundColor(`#14${this.statusColor(r.status).substring(1)}`)
          .border({ width: 0.5, color: `#26${this.statusColor(r.status).substring(1)}` })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (r.summary.length > 0) {
        Text(r.summary)
          .fontSize(12)
          .fontColor(AppTheme.currentTextMuted)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .padding(10)
          .borderRadius(8)
          .backgroundColor(AppTheme.currentBackground)
          .width('100%')
      }

      Row({ space: 12 }) {
        Text(r.finishedAt || r.createdAt || r.displayId)
          .fontSize(12).fontColor(AppTheme.currentTextMuted).layoutWeight(1)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Text('查看详情 ›').fontSize(12).fontColor(AppTheme.currentAccent)
      }
      .width('100%')
    }
    .padding(14)
    .borderRadius(AppTheme.radiusCard)
    .backgroundColor(AppTheme.currentCardBackground)
    .border({ width: 0.5, color: AppTheme.currentBorder })
    .shadow({ radius: 8, color: AppTheme.currentShadow, offsetY: 2 })
    .width('100%')
    .onClick(() => this.showResult(r))
  }

  private statusIcon(status: string): string {
    const r = new TaskResult();
    r.status = status;
    if (r.isSuccess) {
      return '✅';
    }
    if (r.isFailure) {
      return '❌';
    }
    return '⏳';
  }

  private statusColor(status: string): string {
    const r = new TaskResult();
    r.status = status;
    if (r.isSuccess) {
      return AppTheme.success;
    }
    if (r.isFailure) {
      return AppTheme.danger;
    }
    return AppTheme.warning;
  }
}
