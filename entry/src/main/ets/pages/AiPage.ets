import { KeyboardAvoidMode as UiKeyboardAvoidMode } from '@kit.ArkUI';
import { API } from '../common/Api';
import { Http, HttpLineStream } from '../common/Http';
import { AccessControl } from '../common/AccessControl';
import { AppTheme } from '../common/AppTheme';
import { SafeArea } from '../common/SafeArea';
import { AiAnswer, AiConfig, AiTurn, AiUsage, AiRequestGate, AiHistoryPage, AiSearchMatch,
  aiHistoryTurns, aiHistoryTools, aiConversationSystem, diagnosisSummary } from '../model/Ai';
import { ModelsSafe, SiteInfo } from '../model/Models';
import { SearchTorrent, searchRows } from '../model/SearchModels';
import { FormField, FormSelect, FormSwitch } from '../components/FormControls';
import { ActionLink, PageBar, confirmAction } from '../components/PageControls';
import { PushTorrentSheet } from '../components/PushTorrentSheet';
import { AI_PRESETS, AI_QUICK_COMMANDS, matchAiCommands, AiQuickCommand, AiPreset } from '../model/AiPresets';
import { MarkdownText } from '../components/MarkdownText';
import { Clipboard } from '../common/Clipboard';
import { formatSize } from '../components/Widgets';
import { ListRefresh, ListSwipeAction, performSwipeAction } from '../components/ListInteractions';

type JsonMap = Record<string, Object>;

@Component
struct AiChatBubble {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  @Prop question: string = '';
  @Prop answer: string = '';
  @Prop status: string = '';
  @Prop matches: AiSearchMatch[] = [];
  @Prop feedback: string[] = [];
  @Prop tools: string = '';
  @State visibleCount: number = 10;
  copy: (answer: string) => void = () => {};
  pushItem: (item: SearchTorrent) => void = () => {};

  build() {
    Column({ space: 12 }) {
      Row() {
        Blank().layoutWeight(1)
        Text(this.question).fontSize(14).lineHeight(21).fontColor(AppTheme.currentTextPrimary)
          .copyOption(CopyOptions.LocalDevice).wordBreak(WordBreak.BREAK_ALL)
          .padding({ left: 12, right: 12, top: 10, bottom: 10 })
          .constraintSize({ maxWidth: '84%' })
          .backgroundColor(AppTheme.tint(AppTheme.navigationAccent, '1A'))
          .borderRadius({ topLeft: 14, topRight: 14, bottomLeft: 14, bottomRight: 4 })
      }.width('100%').alignItems(VerticalAlign.Top)
      Column({ space: 10 }) {
        Row({ space: 8 }) {
          Text('AI').fontSize(12).fontWeight(FontWeight.Bold).fontColor(AppTheme.navigationAccent)
            .width(28).height(28).textAlign(TextAlign.Center).borderRadius(9)
            .backgroundColor(AppTheme.tint(AppTheme.navigationAccent, '1A'))
          Text('助手').fontSize(14).fontWeight(FontWeight.Medium).fontColor(AppTheme.currentTextPrimary)
          if (this.status !== '已完成') {
            Text(this.status).fontSize(11).fontColor(this.status === '未完成' ? AppTheme.danger : AppTheme.currentTextMuted)
              .maxLines(2).layoutWeight(1)
          } else {
            Blank().layoutWeight(1)
          }
          if (this.answer) {
            Button('复制', { type: ButtonType.Normal }).fontSize(12).height(26)
              .padding({ left: 8, right: 8 }).backgroundColor(AppTheme.currentSurface)
              .fontColor(AppTheme.currentTextSecondary).responseRegion(AppTheme.touchRegion(26))
              .onClick(() => this.copy(this.answer))
              .borderRadius(AppTheme.radiusButton)
          }
        }.width('100%')
        if (this.answer) {
          MarkdownText({ content: this.answer, textSize: 14 })
        } else if (this.status === '正在生成…') {
          Row({ space: 8 }) {
            LoadingProgress().width(18).height(18).color(AppTheme.currentAccent)
            Text('正在思考…').fontSize(13).fontColor(AppTheme.currentTextMuted)
          }.width('100%')
        } else if (this.status !== '已完成') {
          Text('本次没有收到完整回答').fontSize(13).fontColor(AppTheme.currentTextMuted)
        }
        if (this.tools) {
          Text(this.tools).fontSize(12).fontColor(AppTheme.currentTextSecondary).width('100%')
        }
        if (this.feedback.length) {
          Column({ space: 5 }) {
            Text('搜索进度 · ' + this.feedback.length + ' 个站点').fontSize(12)
              .fontWeight(FontWeight.Medium).fontColor(AppTheme.currentTextSecondary)
            ForEach(this.feedback, (detail: string, i: number) => {
              Text(detail).fontSize(12).fontColor(AppTheme.currentTextMuted).width('100%')
            }, (detail: string, i: number) => i + '-' + detail)
          }.width('100%').alignItems(HorizontalAlign.Start).padding(9)
            .backgroundColor(AppTheme.currentSurface).borderRadius(8)
        }
        if (this.matches.length) {
          Text('搜索结果 · ' + this.matches.length + ' 条').fontSize(13)
            .fontWeight(FontWeight.Medium).fontColor(AppTheme.currentTextSecondary)
          ForEach(this.matches.slice(0, this.visibleCount), (match: AiSearchMatch) => {
            Column({ space: 5 }) {
              Text(match.item.title).fontSize(14).fontWeight(FontWeight.Medium)
                .fontColor(AppTheme.currentTextPrimary).width('100%').wordBreak(WordBreak.BREAK_ALL)
              Row({ space: 6 }) {
                Text([match.group, match.item.siteName, formatSize(match.item.size)].filter(value => !!value).join(' · '))
                  .fontSize(12).fontColor(AppTheme.currentTextMuted).layoutWeight(1)
                Button('推送', { type: ButtonType.Normal }).fontSize(12).height(28)
                  .padding({ left: 10, right: 10 })
                  .backgroundColor(AppTheme.tint(AppTheme.navigationAccent, '1A')).fontColor(AppTheme.navigationAccent)
                  .responseRegion(AppTheme.touchRegion(28)).onClick(() => {
                    this.pushItem(match.item);
                  })
                  .borderRadius(AppTheme.radiusButton)
              }.width('100%')
            }.width('100%').alignItems(HorizontalAlign.Start).padding(10)
              .borderRadius(8).backgroundColor(AppTheme.currentSurface)
          }, (match: AiSearchMatch) => JSON.stringify([match.key, match.group, match.item.siteName,
            match.item.title, match.item.size]))
          if (this.matches.length > this.visibleCount) {
            ActionLink({ label: '加载更多结果（剩余 ' + (this.matches.length - this.visibleCount) + ' 条）',
              action: () => this.visibleCount += 10 })
          }
        }
      }.width('100%').alignItems(HorizontalAlign.Start).padding(12)
        .borderRadius({ topLeft: 4, topRight: 14, bottomLeft: 14, bottomRight: 14 })
        .backgroundColor(AppTheme.currentCardBackground)
        .border({ width: 1, color: AppTheme.currentBorder })
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
}

@Entry
@Component
struct AiPage {
  @State tab: number = 0;
  @State config: AiConfig = new AiConfig();
  @State loaded: boolean = false;
  @State busy: boolean = false;
  @State error: string = '';
  @State prompt: string = '';
  @State system: string = '';
  @State question: string = '';
  @State answer: string = '';
  @State writing: boolean = false;
  @State streaming: boolean = true;
  @State matches: AiSearchMatch[] = [];
  @State models: string[] = [];
  @State dates: string[] = [];
  @State date: string = '';
  @State history: JsonMap[] = [];
  @State cursor: number = 0;
  @State findings: JsonMap[] = [];
  @State usage: AiUsage = new AiUsage();
  @State usageKnown: boolean = false;
  @State turns: AiTurn[] = [];
  @State feedback: string[] = [];
  @State quickOpen: boolean = false;
  @State quickDismissed: boolean = false;
  @State systemOpen: boolean = false;
  @State presetCategory: string = '模型厂商';
  @State presetQuery: string = '';
  @State presetName: string = '';
  @State diagnosisContext: string = '';
  @State chatStatus: string = '';
  @State submitting: boolean = false;
  @State diagnosed: boolean = false;
  @State activeEnabled: boolean = false;
  @State activeModel: string = '';
  @State following: boolean = true;
  @State compactHeight: boolean = false;
  @State sites: SiteInfo[] = [];
  @State selected: string[] = [];
  @State testResult: string = '';
  @State push: boolean = false;
  private target: SearchTorrent | null = null;
  private stream: HttpLineStream | null = null;
  private requests: AiRequestGate = new AiRequestGate();
  private scroller: Scroller = new Scroller();
  private historyScroller: ListScroller = new ListScroller();
  private alive: boolean = true;
  private writeAllowed: boolean = false;
  private transcriptLoaded: boolean = false;
  private savedKey: string = '';
  private savedAddress: string = '';
  private savedProvider: string = '';

  aboutToAppear(): void {
    if (!AccessControl.enterPage(this.getUIContext())) return;
    this.load();
  }

  onPageShow(): void {
    this.getUIContext().setKeyboardAvoidMode(UiKeyboardAvoidMode.RESIZE);
  }

  onPageHide(): void {
    this.getUIContext().setKeyboardAvoidMode(UiKeyboardAvoidMode.OFFSET);
  }

  aboutToDisappear(): void {
    this.getUIContext().setKeyboardAvoidMode(UiKeyboardAvoidMode.OFFSET);
    this.alive = false;
    this.cancel();
  }

  private async perform(action: () => Promise<void>): Promise<void> {
    if (this.busy || this.writing) return;
    this.busy = true;
    this.error = '';
    try {
      await action();
    } catch (e) {
      this.error = e instanceof Error ? e.message : '操作失败，请稍后重试';
    } finally {
      this.busy = false;
    }
  }

  private requireData(raw: JsonMap): JsonMap {
    if (!raw || Array.isArray(raw) || typeof raw !== 'object') throw new Error('服务端未返回有效数据，请检查 AI 配置');
    return raw;
  }

  private updateConfig(raw: JsonMap): void {
    this.config = AiConfig.parse(this.requireData(raw));
    this.savedKey = String(raw['api_key'] ?? '');
    this.savedAddress = this.config.baseUrl;
    this.savedProvider = this.config.provider;
    this.writeAllowed = this.config.write;
    this.activeEnabled = this.config.enabled;
    this.activeModel = this.config.model;
    this.loaded = true;
    const preset = AI_PRESETS.find(item => !!item.baseUrl && item.baseUrl === this.config.baseUrl);
    this.presetName = preset?.name ?? '';
    if (preset) this.presetCategory = preset.category;
  }

  private load(): void {
    this.perform(async () => {
      if (this.tab === 0 || this.tab === 2) {
        if (!this.loaded) this.updateConfig(await Http.get<JsonMap>(API.AI_PROVIDERS));
        if (this.tab === 0) {
          await this.refreshUsage();
          if (!this.transcriptLoaded) {
            try {
              const raw = this.requireData(await Http.get<JsonMap>(API.AI_HISTORY, { 'limit': '20' }));
              if (this.alive) this.turns = aiHistoryTurns(searchRows(raw['items']));
            } catch {
              // History is optional; the assistant can still start a new conversation.
            }
            this.transcriptLoaded = true;
          }
        }
      } else if (this.tab === 1) {
        const data = await Http.get<JsonMap>(API.AI_HISTORY + '/dates', { 'limit': '100' });
        this.dates = ModelsSafe.strList(this.requireData(data), ['dates']);
        if (!this.dates.includes(this.date)) this.date = this.dates[0] ?? '';
        await this.historyPage(false);
      } else if (this.tab === 3) {
        await this.refreshUsage();
      } else {
        const raw = await Http.get<Object>(API.MYSITE_LIST, { 'cached': 'true' });
        const data = this.requireData(await Http.get<JsonMap>(API.AI_SITES));
        this.sites = searchRows(raw).map(SiteInfo.fromJson).filter(site => site.available && site.searchTorrents);
        this.selected = ModelsSafe.strList(data, ['sites']);
      }
    });
  }

  private async historyPage(append: boolean): Promise<void> {
    const params: Record<string, string> = { 'cursor': String(append ? this.cursor : 0), 'limit': '20' };
    if (this.date) params['date'] = this.date;
    const data = this.requireData(await Http.get<JsonMap>(API.AI_HISTORY, params));
    const page = AiHistoryPage.merge(data, this.history, this.cursor, append);
    this.history = page.rows;
    this.cursor = page.cursor;
  }

  private cancel(): void {
    this.stream?.cancel();
    this.stream = null;
    this.writing = false;
  }

  private async refreshUsage(): Promise<void> {
    try {
      const data = this.requireData(await Http.get<JsonMap>(API.AI_USAGE));
      if (this.alive) {
        this.usage = AiUsage.parse(data);
        this.usageKnown = true;
      }
    } catch {
      this.usageKnown = false;
    }
  }

  private archive(status: string): void {
    if (!this.question) return;
    const turn = new AiTurn();
    turn.question = this.question;
    turn.answer = this.answer;
    turn.status = status;
    turn.matches = this.matches;
    turn.feedback = this.feedback;
    this.turns = this.turns.concat([turn]);
    this.question = '';
    this.answer = '';
    this.matches = [];
    this.feedback = [];
    this.chatStatus = '';
  }

  private stop(): void {
    this.requests.stop();
    this.cancel();
    this.archive('已停止接收 · 服务端可能仍在执行');
  }

  private async clearChat(): Promise<void> {
    if (this.writing || this.submitting) return;
    if (!await confirmAction(this.getUIContext(), '清空对话', '清空当前对话显示与上下文，服务器历史仍会保留。', true)) return;
    if (!this.alive || this.writing || this.submitting) return;
    this.turns = [];
    this.question = '';
    this.answer = '';
    this.matches = [];
    this.feedback = [];
    this.prompt = '';
    this.error = '';
  }

  private async send(): Promise<void> {
    if (this.submitting || this.writing || this.busy || !this.activeEnabled ||
      (this.usageKnown && this.usage.exhausted()) || !this.prompt.trim()) return;
    if (!this.requests.begin()) return;
    this.submitting = true;
    const question = this.prompt.trim();
    try {
      if (this.writeAllowed && !await confirmAction(this.getUIContext(), 'AI 写操作已开启',
        '服务端可能根据此指令改变数据或执行任务，确认发送？')) return;
      if (!this.alive) return;
      const stream = new HttpLineStream();
      this.stream = stream;
      this.writing = true;
      this.following = true;
      this.quickOpen = false;
      this.systemOpen = false;
      this.question = question;
      this.prompt = '';
      this.answer = '';
      this.matches = [];
      this.feedback = [];
      this.error = '';
      this.chatStatus = '正在生成…';
      const body: JsonMap = { 'message': question };
      const system = aiConversationSystem(this.system, this.turns);
      if (system) body['system'] = system;
      try {
        if (this.streaming) {
          const result = new AiAnswer();
          await Http.postStream(API.AI_CHAT + '/stream', body, stream, line => {
            if (this.stream !== stream || !this.requests.accepts()) return;
            const feedback = result.feedback;
            const matches = result.results;
            result.accept(line);
            this.answer = result.text;
            if (feedback !== result.feedback) this.feedback = result.feedback;
            if (matches !== result.results) this.matches = result.results;
          });
          if (this.stream !== stream || !this.requests.accepts()) return;
          if (result.error) throw new Error(result.error);
          if (!result.complete) throw new Error('连接中断，服务端可能已经执行。请检查历史及任务状态后再决定是否重新发送。');
        } else {
          const raw = this.requireData(await Http.post<JsonMap>(API.AI_CHAT, body));
          if (this.stream !== stream || !this.requests.accepts()) return;
          this.answer = String(raw['text'] ?? '');
        }
        if (!this.answer && !this.matches.length) throw new Error('没有收到回答，请检查模型配置');
        this.archive('已完成');
      } catch (e) {
        if (this.alive && this.stream === stream) {
          this.error = e instanceof Error ? e.message : 'AI 回答失败，请检查历史及任务状态';
          this.archive('未完成');
        }
      } finally {
        if (this.stream === stream) {
          this.cancel();
        }
        if (this.alive) await this.refreshUsage();
      }
    } finally {
      this.requests.finish();
      this.submitting = false;
    }
  }

  private presets(): AiPreset[] {
    const query = this.presetQuery.trim().toLowerCase();
    return AI_PRESETS.filter(item => item.category === this.presetCategory &&
      (!query || (item.name + ' ' + item.baseUrl).toLowerCase().includes(query)));
  }

  private selectPreset(index: number): void {
    const preset = this.presets()[index];
    if (!preset) return;
    this.presetName = preset.name;
    this.config.provider = preset.provider;
    this.config.baseUrl = preset.baseUrl;
    this.config.model = preset.models[0] ?? '';
    this.config.key = '';
    this.models = preset.models.slice();
    this.testResult = '';
  }

  private save(): void {
    this.perform(async () => {
      const body = this.config.payload(this.savedKey, this.savedAddress, this.savedProvider);
      if (this.savedKey && !body['api_key'] && !await confirmAction(this.getUIContext(), '更换 AI 服务地址',
        '当前未填写新密钥，保存后原服务密钥将清除。确认继续？', true)) return;
      if (this.config.write && !this.writeAllowed && !await confirmAction(this.getUIContext(),
        '允许 AI 写操作', '开启后 AI 可根据指令修改数据或执行任务，确认开启？', true)) return;
      this.updateConfig(await Http.put<JsonMap>(API.AI_PROVIDERS, body));
      this.getUIContext().getPromptAction().showToast({ message: 'AI 配置已保存' });
    });
  }

  private async copyAnswer(answer: string): Promise<void> {
    try {
      await Clipboard.copy(answer);
      this.getUIContext().getPromptAction().showToast({ message: '已复制回答' });
    } catch {
      this.getUIContext().getPromptAction().showToast({ message: '复制失败' });
    }
  }

  @Builder
  private chatTabs() {
    Row({ space: 3 }) {
      ForEach(['助手', '历史', '配置', '诊断', '搜索站点'], (label: string, index: number) => {
        Button(label, { type: ButtonType.Normal }).layoutWeight(1).height(34).fontSize(13)
          .padding({ left: 2, right: 2 })
          .fontWeight(this.tab === index ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.tab === index ? AppTheme.onAccent : AppTheme.currentTextSecondary)
          .backgroundColor(this.tab === index ? AppTheme.currentAccent : Color.Transparent)
          .onClick(() => {
            if (this.busy || this.writing || this.tab === index) return;
            this.scroller.scrollTo({ xOffset: 0, yOffset: 0, animation: false });
            this.tab = index;
            this.following = true;
            this.load();
          })
          .borderRadius(AppTheme.radiusButton)
      }, (label: string) => label)
    }.width('100%').padding(4).borderRadius(10).backgroundColor(AppTheme.currentSurface)
  }

  @Builder
  private chatHeader() {
    Column({ space: 6 }) {
      Row({ space: 8 }) {
        Row({ space: 5 }) {
          Text('').width(7).height(7).borderRadius(4)
            .backgroundColor(!this.loaded || !this.activeEnabled ? AppTheme.currentTextMuted :
              this.writeAllowed ? AppTheme.danger : AppTheme.success)
          Text(!this.loaded ? '加载中' : !this.activeEnabled ? 'AI 未启用' :
            this.writeAllowed ? '可写入' : '只读模式')
            .fontColor(this.writeAllowed ? AppTheme.danger : AppTheme.currentTextSecondary).fontSize(12)
        }.padding({ left: 8, right: 8, top: 5, bottom: 5 }).borderRadius(6)
          .backgroundColor(this.writeAllowed ? AppTheme.dangerLight : AppTheme.currentSurface)
        Text(this.activeModel || 'AI 助手').fontSize(12).fontColor(AppTheme.currentTextMuted)
          .layoutWeight(1).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Button('清空对话', { type: ButtonType.Normal }).fontSize(12).height(28)
          .padding({ left: 8, right: 8 })
          .fontColor(AppTheme.currentTextMuted).backgroundColor(Color.Transparent)
          .responseRegion(AppTheme.touchRegion(28))
          .enabled(!this.writing && !this.submitting && (this.turns.length > 0 || !!this.prompt))
          .onClick(() => this.clearChat())
          .borderRadius(AppTheme.radiusButton)
      }.width('100%')
      Row({ space: 6 }) {
        Text(this.usageKnown ? '今日 ' + this.usage.used + ' / ' +
          (this.usage.limit > 0 ? this.usage.limit : '不限') + ' Token' : '今日额度暂不可用')
          .fontSize(11).fontColor(this.usage.exhausted() ? AppTheme.danger : AppTheme.currentTextMuted)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).layoutWeight(1)
        if (this.usageKnown && this.usage.limit > 0) {
          Progress({ value: Math.min(this.usage.used, this.usage.limit), total: this.usage.limit })
            .width(44).height(4).color(this.usage.exhausted() ? AppTheme.danger : AppTheme.navigationAccent)
          Text('剩余 ' + Math.max(0, this.usage.limit - this.usage.used)).fontSize(11)
            .fontColor(this.usage.exhausted() ? AppTheme.danger : AppTheme.currentTextMuted).maxLines(1)
        }
      }.width('100%')
    }.width('100%').padding({ left: 10, right: 10, top: 7, bottom: 9 }).borderRadius(10)
      .backgroundColor(AppTheme.currentCardBackground).border({ width: 1, color: AppTheme.currentBorder })
  }

  @Builder
  private conversation() {
    if (!this.question && !this.turns.length) {
      Column({ space: 12 }) {
        Text('AI').width(48).height(48).fontSize(20).fontWeight(FontWeight.Bold)
          .textAlign(TextAlign.Center).fontColor(AppTheme.navigationAccent).backgroundColor(AppTheme.tint(AppTheme.navigationAccent, '1A'))
          .borderRadius(16)
        Text('有什么可以帮你？').fontSize(18).fontWeight(FontWeight.Medium).fontColor(AppTheme.currentTextPrimary)
        Text('查看站点状态、分析任务或了解下载器运行情况。').fontSize(13)
          .fontColor(AppTheme.currentTextMuted).textAlign(TextAlign.Center)
        Row({ space: 8 }) {
          ForEach(AI_QUICK_COMMANDS.slice(0, 3), (command: AiQuickCommand) => {
            Button(command.label, { type: ButtonType.Normal }).layoutWeight(1).height(32).fontSize(12)
              .padding({ left: 4, right: 4 }).backgroundColor(AppTheme.currentSurface)
              .fontColor(AppTheme.currentTextSecondary).onClick(() => {
                this.prompt = command.prompt;
                this.quickOpen = false;
              })
              .borderRadius(AppTheme.radiusButton)
          }, (command: AiQuickCommand) => command.command)
        }.width('100%')
      }.width('100%').padding({ left: 12, right: 12, top: 36, bottom: 20 }).alignItems(HorizontalAlign.Center)
    }
    ForEach(this.turns, (turn: AiTurn, index: number) => {
      AiChatBubble({ question: turn.question, answer: turn.answer, status: turn.status, matches: turn.matches,
        feedback: turn.feedback, tools: turn.tools, copy: answer => this.copyAnswer(answer), pushItem: item => {
          this.target = item;
          this.push = true;
        } })
    }, (turn: AiTurn, index: number) => String(index))
    if (this.question) {
      AiChatBubble({ question: this.question, answer: this.answer, status: this.chatStatus, matches: this.matches,
        feedback: this.feedback, copy: answer => this.copyAnswer(answer), pushItem: item => {
          this.target = item;
          this.push = true;
        } })
    }
  }

  @Builder
  private composer() {
    if (!this.writing && (this.quickOpen || (!this.quickDismissed && this.prompt.trimStart().startsWith('/')))) {
      Column({ space: 6 }) {
        Row() {
          Text('快速指令').fontSize(13).fontWeight(FontWeight.Medium).fontColor(AppTheme.currentTextPrimary)
            .layoutWeight(1)
          Button('收起', { type: ButtonType.Normal }).height(26).fontSize(12)
            .backgroundColor(Color.Transparent).fontColor(AppTheme.currentTextMuted)
            .onClick(() => {
              this.quickOpen = false;
              this.quickDismissed = true;
            })
            .borderRadius(AppTheme.radiusButton)
        }.width('100%')
        Scroll() {
          Column({ space: 2 }) {
            ForEach(this.prompt.trimStart().startsWith('/') ? matchAiCommands(this.prompt) : AI_QUICK_COMMANDS,
              (command: AiQuickCommand) => {
                Row({ space: 8 }) {
                  Text(command.command).fontSize(13).fontColor(AppTheme.navigationAccent)
                  Text(command.description).fontSize(12).fontColor(AppTheme.currentTextMuted).layoutWeight(1)
                }.width('100%').padding({ left: 8, right: 8, top: 8, bottom: 8 })
                  .backgroundColor(AppTheme.currentSurface).borderRadius(7)
                  .onClick(() => {
                    this.prompt = command.prompt;
                    this.quickOpen = false;
                  })
              }, (command: AiQuickCommand) => command.command)
          }.width('100%')
        }.width('100%').constraintSize({ maxHeight: this.compactHeight ? 56 : 136 })
        if (this.prompt.trimStart().startsWith('/') && !matchAiCommands(this.prompt).length) {
          Text('没有匹配的指令').fontSize(12).fontColor(AppTheme.currentTextMuted).width('100%')
        }
      }.width('100%').padding(9).borderRadius(10)
        .backgroundColor(AppTheme.currentCardBackground).border({ width: 1, color: AppTheme.currentBorder })
    }
    if (this.systemOpen) {
      Column({ space: 6 }) {
        Text('系统提示词（可选）').fontSize(12).fontColor(AppTheme.currentTextSecondary).width('100%')
        TextInput({ text: this.system, placeholder: '设置回答方式或要求' }).height(40).fontSize(13)
          .fontColor(AppTheme.currentTextPrimary).backgroundColor(AppTheme.currentSurface)
          .borderRadius(8).enabled(!this.writing).onChange(v => this.system = v)
      }.width('100%').padding(9).borderRadius(10)
        .backgroundColor(AppTheme.currentCardBackground).border({ width: 1, color: AppTheme.currentBorder })
    }
    Column({ space: 8 }) {
      TextArea({ text: this.prompt, placeholder: '询问助手，或输入 / 使用快速指令' })
        .accessibilityText('向助手提问')
        .height(this.compactHeight ? 55 : 66).fontSize(14).fontColor(AppTheme.currentTextPrimary)
        .placeholderColor(AppTheme.currentTextMuted).backgroundColor(Color.Transparent)
        .padding({ left: 6, right: 6, top: 6, bottom: 4 }).borderRadius(8)
        .enabled(!this.writing).onChange(v => { this.prompt = v; this.quickDismissed = false; })
      Divider().color(AppTheme.currentBorder)
      Row({ space: 6 }) {
        Button('指令', { type: ButtonType.Normal }).fontSize(12).height(30).padding({ left: 8, right: 8 })
          .backgroundColor(this.quickOpen ? AppTheme.tint(AppTheme.navigationAccent, '1A') : AppTheme.currentSurface)
          .fontColor(this.quickOpen ? AppTheme.navigationAccent : AppTheme.currentTextSecondary)
          .constraintSize({ minWidth: 44 }).responseRegion(AppTheme.touchRegion(30))
          .enabled(!this.writing).onClick(() => {
            this.quickOpen = !(this.quickOpen || (!this.quickDismissed && this.prompt.trimStart().startsWith('/')));
            this.quickDismissed = !this.quickOpen;
            this.systemOpen = false;
          })
          .borderRadius(AppTheme.radiusButton)
          Button('提示词', { type: ButtonType.Normal }).fontSize(12).height(30).padding({ left: 8, right: 8 })
          .backgroundColor(this.systemOpen ? AppTheme.tint(AppTheme.navigationAccent, '1A') : AppTheme.currentSurface)
          .fontColor(this.systemOpen ? AppTheme.navigationAccent : AppTheme.currentTextSecondary)
          .constraintSize({ minWidth: 44 }).responseRegion(AppTheme.touchRegion(30))
          .enabled(!this.writing).onClick(() => {
            this.systemOpen = !this.systemOpen;
            this.quickOpen = false;
            this.quickDismissed = true;
          })
            .borderRadius(AppTheme.radiusButton)
          Button(this.streaming ? '流式' : '普通', { type: ButtonType.Normal }).fontSize(12).height(30)
          .padding({ left: 8, right: 8 })
          .backgroundColor(this.streaming ? AppTheme.tint(AppTheme.navigationAccent, '1A') : AppTheme.currentSurface)
          .fontColor(this.streaming ? AppTheme.navigationAccent : AppTheme.currentTextSecondary)
          .constraintSize({ minWidth: 44 }).responseRegion(AppTheme.touchRegion(30))
          .enabled(!this.writing).onClick(() => this.streaming = !this.streaming)
            .borderRadius(AppTheme.radiusButton)
          Blank().layoutWeight(1)
        if (this.writing) {
          Button('停止', { type: ButtonType.Normal }).height(34).fontSize(13)
            .padding({ left: 12, right: 12 }).backgroundColor(AppTheme.danger).fontColor(AppTheme.onAccent)
            .responseRegion(AppTheme.touchRegion(34)).onClick(() => this.stop())
            .borderRadius(AppTheme.radiusButton)
        } else {
          Button('发送', { type: ButtonType.Normal }).height(34).fontSize(13)
            .padding({ left: 14, right: 14 }).backgroundColor(AppTheme.currentAccent).fontColor(AppTheme.onAccent)
            .responseRegion(AppTheme.touchRegion(34))
            .enabled(this.loaded && this.activeEnabled && !this.submitting && !!this.prompt.trim() && !this.usage.exhausted())
            .onClick(() => this.send())
            .borderRadius(AppTheme.radiusButton)
        }
      }.width('100%')
    }.width('100%').padding(10).borderRadius(14)
      .backgroundColor(AppTheme.currentCardBackground).border({ width: 1, color: AppTheme.currentBorder })
  }

  @Builder
  private settings() {
    FormSwitch({ label: '启用 AI', checked: this.config.enabled, change: v => this.config.enabled = v })
    FormSwitch({ label: '允许 AI 写操作', checked: this.config.write, change: v => this.config.write = v })
    FormSelect({ label: '服务商分类', values: ['模型厂商', '第三方平台', '云服务商', '本地'],
      selectedIndex: ['模型厂商', '第三方平台', '云服务商', '本地'].indexOf(this.presetCategory),
      change: i => { this.presetCategory = ['模型厂商', '第三方平台', '云服务商', '本地'][i]; this.presetQuery = ''; } })
    FormField({ label: '搜索服务商', value: this.presetQuery, change: v => this.presetQuery = v })
    FormSelect({ label: '服务商预设', values: this.presets().map(item => item.name),
      selectedIndex: this.presets().findIndex(item => item.name === this.presetName), change: i => this.selectPreset(i) })
    FormSelect({ label: '接口类型', values: ['OpenAI 兼容', 'Ollama'],
      selectedIndex: this.config.provider === 'ollama' ? 1 : 0,
      change: i => this.config.provider = i ? 'ollama' : 'openai' })
    FormField({ label: 'Base URL', value: this.config.baseUrl, change: v => this.config.baseUrl = v })
    FormField({ label: 'API Key', type: InputType.Password, value: this.config.key,
      hint: '服务地址不变时留空沿用已保存的密钥', change: v => this.config.key = v })
    ActionLink({ label: '获取已配置服务的模型', action: () => this.perform(async () => {
      const raw = this.requireData(await Http.get<JsonMap>(API.AI_PROVIDERS + '/models'));
      this.models = ModelsSafe.strList(raw, ['models']);
      if (!this.models.length) throw new Error('没有可选模型，可以手动填写');
    }) })
    if (this.models.length) {
      FormSelect({ label: '可用模型', values: this.models, selectedIndex: this.models.indexOf(this.config.model),
        change: i => this.config.model = this.models[i] })
    }
    FormField({ label: '模型名称', value: this.config.model, change: v => this.config.model = v })
    FormField({ label: '温度（0–2）', value: this.config.temperature, change: v => this.config.temperature = v })
    FormField({ label: '最大输出 Token', type: InputType.Number, value: this.config.maxTokens, change: v => this.config.maxTokens = v })
    FormField({ label: '超时秒数', type: InputType.Number, value: this.config.timeout, change: v => this.config.timeout = v })
    FormField({ label: '每日 Token 额度', type: InputType.Number, value: this.config.dailyLimit, change: v => this.config.dailyLimit = v })
    FormField({ label: '并发数', type: InputType.Number, value: this.config.concurrency, change: v => this.config.concurrency = v })
    Row({ space: 8 }) {
      Button('恢复默认').layoutWeight(1).backgroundColor(AppTheme.currentSurface).fontColor(AppTheme.currentTextPrimary)
        .onClick(() => this.perform(async () => {
          if (!await confirmAction(this.getUIContext(), '恢复默认', '恢复内置默认配置并禁用 AI，已保存的密钥将清除。', true)) return;
          this.updateConfig(await Http.put<JsonMap>(API.AI_PROVIDERS, new AiConfig().payload()));
          this.models = [];
          this.testResult = '';
        }))
        .type(ButtonType.Normal)
        .borderRadius(AppTheme.radiusButton)
        Button('保存配置').layoutWeight(1).backgroundColor(AppTheme.currentAccent).onClick(() => this.save())
          .type(ButtonType.Normal)
          .borderRadius(AppTheme.radiusButton)
    }.width('100%')
    ActionLink({ label: '测试已保存的配置', action: () => this.perform(async () => {
      const raw = this.requireData(await Http.post<JsonMap>(API.AI_PROVIDERS + '/test'));
      this.testResult = String(raw['text'] || '连接成功');
    }) })
    if (this.testResult) {
      Text(this.testResult).fontColor(AppTheme.currentTextPrimary)
    }
  }

  @Builder
  private aiHistorySwipeStart(row: JsonMap) {
    ListSwipeAction('复制', false, false, () => performSwipeAction(this.historyScroller, async () => {
      await Clipboard.copy(String(row['content'] ?? ''));
    }))
  }

  @Builder
  private aiHistorySwipeEnd(row: JsonMap) {
    ListSwipeAction('刷新', false, this.busy,
      () => performSwipeAction(this.historyScroller, () => this.historyPage(false)))
  }

  @Builder
  private historyPanel() {
    FormSelect({ label: '对话日期', values: this.dates, selectedIndex: this.dates.indexOf(this.date),
      hint: '暂无日期', change: i => {
        this.date = this.dates[i];
        this.history = [];
        this.cursor = 0;
        this.perform(() => this.historyPage(false));
      } })
    ListRefresh({ refresh: () => this.historyPage(false) }) {
      List({ space: 6, scroller: this.historyScroller }) {
        ForEach(this.history, (row: JsonMap) => {
          ListItem() {
            Column({ space: 6 }) {
              Text(`${row['role'] === 'user' ? '我' : '助手'}  ${row['created_at'] ?? ''}`)
                .fontColor(AppTheme.currentTextMuted).fontSize(13)
              if (aiHistoryTools(row)) {
                Text(aiHistoryTools(row)).fontColor(AppTheme.currentTextSecondary).fontSize(12)
              }
              MarkdownText({ content: String(row['content'] ?? ''), textSize: 14 })
              Divider().color(AppTheme.currentBorder)
            }.width('100%').alignItems(HorizontalAlign.Start)
          }.swipeAction({ start: this.aiHistorySwipeStart(row), end: this.aiHistorySwipeEnd(row), edgeEffect: SwipeEdgeEffect.Spring })
        }, (row: JsonMap, index: number) => this.date + '-' + String(row['id'] ?? 'row-' + index))
      }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(154) }).width('100%')
    }
    if (this.cursor > 0) {
      ActionLink({ label: '加载更多', action: () => this.perform(() => this.historyPage(true)) })
    } else if (!this.history.length && !this.busy) {
      Text('当天暂无对话').fontColor(AppTheme.currentTextMuted)
    }
  }

  @Builder
  private diagnosis() {
    Text(this.usageKnown ? this.usage.label() : '今日额度暂不可用').fontColor(AppTheme.currentTextPrimary)
    Button('运行诊断').width('100%').backgroundColor(AppTheme.currentAccent).onClick(() => this.perform(async () => {
      const raw = this.requireData(await Http.post<JsonMap>(API.AI_DIAGNOSTICS));
      this.findings = searchRows(raw['findings']);
      const context = raw['context'] as JsonMap;
      this.diagnosisContext = context ? '站点 ' + Number(context['sites_enabled'] ?? 0) + '/' +
        Number(context['sites_total'] ?? 0) + ' · 下载器 ' + Number(context['downloaders_active'] ?? 0) +
        '/' + Number(context['downloaders_total'] ?? 0) + ' · 任务 ' + Number(context['schedule_tasks'] ?? 0) : '';
      this.diagnosed = true;
    }))
      .type(ButtonType.Normal)
      .borderRadius(AppTheme.radiusButton)
      if (this.diagnosed && !this.findings.length) {
      Text('未发现异常').fontColor(AppTheme.currentTextSecondary)
    }
    if (this.diagnosed) {
      Text(this.diagnosisContext).fontSize(13).fontColor(AppTheme.currentTextSecondary)
      ActionLink({ label: '复制诊断摘要', action: () => this.perform(async () => {
        await Clipboard.copy(this.diagnosisContext + '\n' + diagnosisSummary(this.findings));
        this.getUIContext().getPromptAction().showToast({ message: '已复制诊断摘要' });
      }) })
      ForEach(['error', 'warning', 'other'], (level: string) => {
        this.findingGroup(level)
      }, (level: string) => level)
    }
  }

  private group(level: string): JsonMap[] {
    return this.findings.filter(row => level === 'other' ? row['level'] !== 'error' && row['level'] !== 'warning' :
      row['level'] === level);
  }

  @Builder
  private findingGroup(level: string) {
    if (this.group(level).length) {
      Column({ space: 8 }) {
        Text((level === 'error' ? '错误' : level === 'warning' ? '警告' : '其他') + ' · ' + this.group(level).length)
          .fontSize(14).fontWeight(FontWeight.Medium).fontColor(level === 'error' ? AppTheme.danger : AppTheme.currentAccent)
        ForEach(this.group(level), (row: JsonMap, index: number) => {
          Text(String(row['message'] ?? '')).fontSize(14).fontColor(AppTheme.currentTextPrimary)
        }, (row: JsonMap, index: number) => index + '-' + String(row['message']))
      }.width('100%').padding(10).alignItems(HorizontalAlign.Start)
        .backgroundColor(AppTheme.currentSurface).borderRadius(8)
    }
  }

  @Builder
  private searchSites() {
    Text('不选站点时，默认搜索所有已开启搜索的站点。').fontSize(14).fontColor(AppTheme.currentTextSecondary)
    ForEach(this.sites, (site: SiteInfo) => {
      FormSwitch({ label: site.nickname || site.name, checked: this.selected.includes(String(site.id)), change: v => {
        const rest = this.selected.filter(id => id !== String(site.id));
        this.selected = v ? rest.concat(String(site.id)) : rest;
      } })
    }, (site: SiteInfo) => String(site.id))
    Button('保存搜索站点').width('100%').backgroundColor(AppTheme.currentAccent).enabled(!this.error && this.sites.length > 0)
      .onClick(() => this.perform(async () => {
        await Http.put<Object>(API.AI_SITES, { 'sites': this.selected.map(id => Number(id)) } as JsonMap);
        this.getUIContext().getPromptAction().showToast({ message: '已保存' });
      }))
      .type(ButtonType.Normal)
      .borderRadius(AppTheme.radiusButton)
  }

  @Builder
  private pushSheet() {
    PushTorrentSheet({ resources: this.target ? [this.target] : [], close: () => this.push = false })
  }

  build() {
    Column() {
      PageBar({ title: 'AI 管理', busy: this.busy || this.writing })
      Column() {
        this.chatTabs()
      }.width('100%').padding({ left: 14, right: 14, bottom: 8 })
      if (this.error) {
        Row({ space: 8 }) {
          Text(this.error).fontSize(13).fontColor(AppTheme.danger).layoutWeight(1)
          if (this.tab !== 0 || !this.loaded) {
            ActionLink({ label: '重试', action: () => this.load() })
          }
        }.width('100%').padding(14)
      }
      if (this.tab === 0) {
        Column() {
          this.chatHeader()
        }.width('100%').padding({ left: 14, right: 14, bottom: 8 })
        Scroll(this.scroller) {
          Column({ space: 18 }) {
            this.conversation()
          }.width('100%').padding({ left: 14, right: 14, top: 6, bottom: 12 }).alignItems(HorizontalAlign.Start)
            .onAreaChange(() => {
              if (this.following) this.scroller.scrollEdge(Edge.Bottom);
            })
        }.width('100%').layoutWeight(1).align(Alignment.Top).scrollBar(BarState.Off)
          .onScrollStop(() => { this.following = this.scroller.isAtEnd(); })
        if (!this.following && (this.turns.length > 0 || this.question)) {
          Button('回到最新', { type: ButtonType.Normal }).height(28).fontSize(12)
            .fontColor(AppTheme.navigationAccent).backgroundColor(AppTheme.tint(AppTheme.navigationAccent, '1A'))
            .margin({ bottom: 5 }).onClick(() => {
              this.following = true;
              this.scroller.scrollEdge(Edge.Bottom);
            })
            .borderRadius(AppTheme.radiusButton)
        }
        Column({ space: 8 }) {
          this.composer()
        }.width('100%').padding({ left: 14, right: 14, top: 6, bottom: this.compactHeight ? 6 : SafeArea.bottomPadding + 8 })
          .backgroundColor(AppTheme.currentBackground).enabled(!this.busy)
      } else {
        Scroll(this.scroller) {
          Column({ space: 14 }) {
            if (this.tab === 1) {
              this.historyPanel()
            } else if (this.tab === 2 && this.loaded) {
              this.settings()
            } else if (this.tab === 3) {
              this.diagnosis()
            } else if (this.tab === 4) {
              this.searchSites()
            }
          }.alignItems(HorizontalAlign.Start).width('100%').padding(16).borderRadius(AppTheme.radiusCard)
            .backgroundColor(AppTheme.currentCardBackground).enabled(!this.busy)
        }.layoutWeight(1).padding({ left: 14, right: 14, bottom: SafeArea.bottomPadding + 12 }).align(Alignment.Top)
      }
    }.width('100%').height('100%').backgroundColor(AppTheme.currentBackground)
    .onAreaChange((_oldArea: Area, area: Area) => {
      const height = Number.parseFloat(String(area.height));
      if (Number.isFinite(height) && height > 0) this.compactHeight = height < 570;
    })
    .bindSheet(this.push, this.pushSheet(), { radius: AppTheme.sheetRadius, height: SheetSize.FIT_CONTENT, showClose: false, onDisappear: () => this.push = false })
  }
}
