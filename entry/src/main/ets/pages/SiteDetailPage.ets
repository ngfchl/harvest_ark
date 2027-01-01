import { SafeArea } from '../common/SafeArea';
import { promptAction } from '@kit.ArkUI';
import { RetryPanel } from '../components/PageControls';
import { Http } from '../common/Http';
import { API } from '../common/Api';
import { Logger } from '../common/Logger';
import { AppTheme } from '../common/AppTheme';
import { SiteLevel, SiteProgress, LevelGoal } from '../model/SiteProgress';
import { SiteTrendChart } from '../components/SiteTrendChart';
import { SiteInfo, SiteDailyStatus } from '../model/Models';
import { EmptyView, LoadingView, formatSize, formatCompact, formatCompactBytes, formatRatio } from '../components/Widgets';

/**
 * 功能开关 chip（1:1 对应 _FlagItem）：独立 V2 子组件，
 * @Param 状态变化可靠触发刷新（V2 中 @Builder 内状态引用不建立响应式依赖）。
 */
@ComponentV2
export struct FlagChip {
  @Param label: string = '';
  @Param on: boolean = false;
  @Param loading: boolean = false;
  @Event toggle: (next: boolean) => void = (next: boolean) => {};

  build() {
    Row({ space: 4 }) {
      if (this.loading) {
        LoadingProgress()
          .width(10)
          .height(10)
          .color(AppTheme.success)
      } else {
        Circle({ width: 6, height: 6 })
          .fill(this.on ? AppTheme.success : AppTheme.textDisabled)
      }
      Text(this.label)
        .fontSize(11)
        .fontColor(this.on ? AppTheme.currentTextPrimary : AppTheme.currentTextMuted)
    }
    .padding({ left: 10, right: 10, top: 6, bottom: 6 })
    .borderRadius(8)
    .backgroundColor(this.on ? AppTheme.successLight : AppTheme.currentSurface)
    .border({ width: 0.5, color: this.on ? AppTheme.tint(AppTheme.success, '33') : AppTheme.currentBorder })
    .margin({ right: 8, bottom: 8 })
    .opacity(this.loading ? 0.6 : 1)
    .onClick(() => {
      if (this.loading) {
        return;
      }
      this.toggle(!this.on);
    })
  }
}

/** 站点详情。开关逐项提交，成功后通知列表刷新。 */
@ComponentV2
export struct SiteDetailSheet {
  @Param levels: SiteLevel[] = [];
  @Param siteId: number = -1;
  @Param siteName: string = '';
  @Param signConfigured: boolean = false;
  @Local site: SiteInfo = new SiteInfo();
  @Local progress: SiteProgress = new SiteProgress([], new SiteInfo());
  @Local historyLimit: number = 30;
  @Local loaded: boolean = false;
  @Local failed: boolean = false;
  @Local flagSign: boolean = false;
  @Local configSignIn: boolean = false;
  @Event changed: () => void = () => {};
  @Local activeTab: number = 0;
  // 功能开关：内部状态（V2 @Local 变更可靠触发 sheet 内容刷新）
  @Local flagAvailable: boolean = true;
  @Local flagGetInfo: boolean = false;
  @Local flagRepeat: boolean = false;
  @Local flagBrushFree: boolean = false;
  @Local flagBrushRss: boolean = false;
  @Local flagPackage: boolean = false;
  @Local flagHr: boolean = false;
  @Local flagSearch: boolean = false;
  @Local flagDash: boolean = false;
  @Local flagLoadingKey: string = '';
  @Event onClose: () => void = () => {};

  aboutToAppear(): void {
    if (this.siteId > 0) {
      this.load();
    }
  }

  private async load(): Promise<void> {
    this.loaded = false;
    this.failed = false;
    try {
      const raw = await Http.get<Object>(`${API.MYSITE_LIST}/${this.siteId}`);
      if (!raw || typeof raw !== 'object' || Array.isArray(raw)) throw new Error('没有站点详情');
      if (raw) {
        this.site = SiteInfo.fromJson(raw as Record<string, Object>);
        this.progress = new SiteProgress(this.levels, this.site);
        this.flagSign = this.site.isSign;
        this.configSignIn = this.signConfigured;
        this.flagAvailable = this.site.available;
        this.flagGetInfo = this.site.getInfo;
        this.flagRepeat = this.site.repeatTorrents;
        this.flagBrushFree = this.site.brushFree;
        this.flagBrushRss = this.site.brushRss;
        this.flagPackage = this.site.packageFile;
        this.flagHr = this.site.hrDiscern;
        this.flagSearch = this.site.searchTorrents;
        this.flagDash = this.site.showInDash;
        this.loaded = true;
      }
    } catch (e) {
      this.failed = true;
    } finally {
      this.loaded = true;
    }
  }

  /** 应用开关状态到对应原始类型 state */
  private applyFlag(key: string, v: boolean): void {
    switch (key) {
      case 'signIn':
        this.flagSign = v;
        break;
      case 'available':
        this.flagAvailable = v;
        break;
      case 'get_info':
        this.flagGetInfo = v;
        break;
      case 'repeatTorrents':
        this.flagRepeat = v;
        break;
      case 'brushFree':
        this.flagBrushFree = v;
        break;
      case 'brushRss':
        this.flagBrushRss = v;
        break;
      case 'packageFile':
        this.flagPackage = v;
        break;
      case 'hrDiscern':
        this.flagHr = v;
        break;
      case 'searchTorrents':
        this.flagSearch = v;
        break;
      case 'showInDash':
        this.flagDash = v;
        break;
      default:
        break;
    }
  }

  /** 功能开关切换：点击先 loading，成功后改变显示，失败退回原状态 */
  private async toggleFlag(label: string, key: string, next: boolean): Promise<void> {
    if (this.flagLoadingKey.length > 0) {
      return;
    }
    this.flagLoadingKey = key;
    const fields: Record<string, string> = {
      'available': 'available', 'signIn': 'sign_in', 'get_info': 'get_info', 'repeatTorrents': 'repeat_torrents',
      'brushFree': 'brush_free', 'brushRss': 'brush_rss', 'packageFile': 'package_file', 'hrDiscern': 'hr_discern',
      'searchTorrents': 'search_torrents', 'showInDash': 'show_in_dash'
    };
    try {
      const change: Record<string, Object> = {};
      change[fields[key]] = next;
      await Http.put<Object>(`${API.MYSITE_LIST}/${this.siteId}`, change);
      this.applyFlag(key, next);
      this.changed();
      promptAction.showToast({ message: `${label} 已${next ? '开启' : '关闭'}` });
    } catch (e) {
      // 失败：显示保持原状态（退回）
      Logger.warn(`站点开关更新失败 ${key}`);
      promptAction.showToast({ message: `${label} 切换失败` });
    } finally {
      this.flagLoadingKey = '';
    }
  }

  /** Passkey/Authkey 掩码（1:1 对应 maskKey） */
  private maskKey(key: string): string {
    if (key.length <= 8) {
      return key.length > 0 ? '****' : '-';
    }
    return `${key.substring(0, 4)}****${key.substring(key.length - 4)}`;
  }

  /** 截断长文本 */
  private truncate(text: string, max: number): string {
    if (text.length <= max) {
      return text.length > 0 ? text : '-';
    }
    return `${text.substring(0, max)}…`;
  }

  /** 签到记录 key 按日期倒序 */
  private sortedSignKeys(): string[] {
    if (this.site.signInfo === null) {
      return [];
    }
    return Object.keys(this.site.signInfo).sort().reverse();
  }

  build() {
    Column({ space: 12 }) {
      // 头部：拖拽指示 + 站点名 + 关闭
      Column()
        .width(36)
        .height(4)
        .borderRadius(2)
        .backgroundColor(AppTheme.currentBorder)
        .margin({ top: 8 })

      Row({ space: 8 }) {
        Text(this.site.nickname || this.site.name || this.siteName)
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.currentTextPrimary)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')

      // 数据加载完成前显示 loading
      if (!this.loaded) {
        LoadingView()
      } else if (this.failed) {
        RetryPanel({ message: '站点详情加载失败', retry: () => this.load() })
      } else {
        // 页签：基础信息 | 状态图表 | 签到信息（仅签到开启站点）
        Row({ space: 0 }) {
          this.tabItem('基础信息', 0)
          this.tabItem('状态图表', 1)
          if (this.flagSign) {
            this.tabItem('签到信息', 2)
          }
          if (this.levels.length) {
            this.tabItem('等级', 3)
          }
        }
        .width('100%')

        Scroll() {
          Column({ space: 10 }) {
            if (this.activeTab === 0) {
              this.basicTab()
            } else if (this.activeTab === 1) {
              if (this.site.latestDailyStatus) {
                SiteTrendChart({ site: this.site })
              }
              this.statusTab()
              if (this.history().length > 1) {
                this.sectionTitle('历史数据')
                ForEach(this.history().slice(0, this.historyLimit), (day: SiteDailyStatus) => {
                  Row({ space: 6 }) {
                    Text(day.date).fontSize(13).fontColor(AppTheme.currentTextSecondary)
                    Blank()
                    Text('↑ ' + formatSize(day.uploaded)).fontSize(13).fontColor(AppTheme.currentTextPrimary)
                    Text('↓ ' + formatSize(day.downloaded)).fontSize(13).fontColor(AppTheme.currentTextPrimary)
                  }.width('100%').padding(10).borderRadius(10).backgroundColor(AppTheme.currentCardBackground)
                }, (day: SiteDailyStatus) => day.date)
                if (this.historyLimit < this.history().length) {
                  Button('查看更多历史').height(42).onClick(() => this.historyLimit += 30)
                    .type(ButtonType.Normal)
                    .borderRadius(AppTheme.radiusButton)
                }
              }
            } else if (this.activeTab === 2 && this.flagSign) {
              this.signTab()
            } else {
              this.levelTab()
            }
          }
          .width('100%')
        }
        .scrollBar(BarState.Auto)
        .constraintSize({ maxHeight: SafeArea.sheetBodyHeight(132) })
      }
    }
    .width('100%')
    .constraintSize({ maxHeight: SafeArea.sheetMaxHeight })
    .backgroundColor(AppTheme.currentBackground)
    .padding({ left: 12, right: 12, bottom: 12 })
  }

  @Builder
  private tabItem(label: string, index: number) {
    Text(label)
      .fontSize(14)
      .fontWeight(this.activeTab === index ? FontWeight.Bold : FontWeight.Normal)
      .fontColor(this.activeTab === index ? AppTheme.currentAccent : AppTheme.currentTextMuted)
      .padding({ left: 14, right: 14, top: 8, bottom: 8 })
      .onClick(() => {
        this.activeTab = index;
      })
  }

  /** 基础信息页签（1:1 对应 _buildBasicTab） */
  @Builder
  private basicTab() {
    // 用户卡片：头像 + 用户名 + 邮箱 + 等级
    Row({ space: 10 }) {
      Column() {
        Text(this.site.username.length > 0 ? this.site.username.substring(0, 1).toUpperCase() : '?')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
      }
      .width(44)
      .height(44)
      .justifyContent(FlexAlign.Center)
      .borderRadius(22)
      .linearGradient({
        direction: GradientDirection.RightBottom,
        colors: [[AppTheme.currentAccent, 0], ['#38BDF8', 1]]
      })

      Column({ space: 2 }) {
        Text(this.site.username.length > 0 ? this.site.username : '未配置')
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.currentTextPrimary)
        Text(this.site.email.length > 0 ? this.site.email : '-')
          .fontSize(10)
          .fontColor(AppTheme.currentTextMuted)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (this.site.levelName.length > 0) {
        Text(this.site.levelName)
          .fontSize(10)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .borderRadius(8)
          .linearGradient({
            direction: GradientDirection.RightBottom,
            colors: [['#38BDF8', 0], ['#0EA5E9', 1]]
          })
      }
    }
    .width('100%')
    .padding(AppTheme.spaceInner)
    .borderRadius(12)
    .backgroundColor(AppTheme.currentCardBackground)
    .border({ width: 0.5, color: AppTheme.currentBorder })

    // 功能开关网格（可点击切换，loading 中显示 spinner）
    this.sectionTitle('功能开关')
    Flex({ wrap: FlexWrap.Wrap }) {
      FlagChip({
        label: '可用',
        on: this.flagAvailable,
        loading: this.flagLoadingKey === 'available',
        toggle: (next: boolean) => this.toggleFlag('可用', 'available', next)
      })
      if (this.flagSign) {
        FlagChip({
          label: '签到',
          on: this.flagSign,
          loading: this.flagLoadingKey === 'signIn',
          toggle: (next: boolean) => this.toggleFlag('签到', 'signIn', next)
        })
      }
      FlagChip({
        label: '信息',
        on: this.flagGetInfo,
        loading: this.flagLoadingKey === 'get_info',
        toggle: (next: boolean) => this.toggleFlag('信息', 'get_info', next)
      })
      FlagChip({
        label: '辅种',
        on: this.flagRepeat,
        loading: this.flagLoadingKey === 'repeatTorrents',
        toggle: (next: boolean) => this.toggleFlag('辅种', 'repeatTorrents', next)
      })
      FlagChip({
        label: '刷流',
        on: this.flagBrushFree,
        loading: this.flagLoadingKey === 'brushFree',
        toggle: (next: boolean) => this.toggleFlag('刷流', 'brushFree', next)
      })
      FlagChip({
        label: 'RSS',
        on: this.flagBrushRss,
        loading: this.flagLoadingKey === 'brushRss',
        toggle: (next: boolean) => this.toggleFlag('RSS', 'brushRss', next)
      })
      FlagChip({
        label: '拆包',
        on: this.flagPackage,
        loading: this.flagLoadingKey === 'packageFile',
        toggle: (next: boolean) => this.toggleFlag('拆包', 'packageFile', next)
      })
      FlagChip({
        label: 'HR',
        on: this.flagHr,
        loading: this.flagLoadingKey === 'hrDiscern',
        toggle: (next: boolean) => this.toggleFlag('HR', 'hrDiscern', next)
      })
      FlagChip({
        label: '搜索',
        on: this.flagSearch,
        loading: this.flagLoadingKey === 'searchTorrents',
        toggle: (next: boolean) => this.toggleFlag('搜索', 'searchTorrents', next)
      })
      FlagChip({
        label: '首页',
        on: this.flagDash,
        loading: this.flagLoadingKey === 'showInDash',
        toggle: (next: boolean) => this.toggleFlag('首页', 'showInDash', next)
      })
    }
    .width('100%')

    // 基本信息
    this.sectionTitle('基本信息')
    this.basicInfoCard()

    // 账号信息
    this.sectionTitle('账号信息')
    this.accountInfoCard()

    // 连接设置
    this.sectionTitle('连接设置')
    this.connectionCard()
  }

  /** 状态图表页签（1:1 对应 _buildStatusTab） */
  private history(): SiteDailyStatus[] {
    const history = this.site.dailyStatus;
    if (!history) return [];
    return Object.keys(history).sort().reverse().map(date => history[date]);
  }

  @Builder
  private statusTab() {
    if (this.site.latestDailyStatus !== null) {
      // 详细数据标题
      Row({ space: 6 }) {
        Text('📊')
          .fontSize(13)
        Text('详细数据')
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.currentTextPrimary)
        Blank()
        if (this.site.latestDailyStatus.updatedAt.length > 0) {
          Text(this.site.latestDailyStatus.updatedAt)
            .fontSize(10)
            .fontColor(AppTheme.currentTextMuted)
        }
      }
      .width('100%')

      // 站点组
      this.groupLabel('站点')
      Row({ space: 6 }) {
        this.statCard('等级', this.site.latestDailyStatus.myLevel.length > 0 ? this.site.latestDailyStatus.myLevel : '-', AppTheme.violet)
        this.statCard('发布', `${this.site.latestDailyStatus.publish}`, AppTheme.currentAccent)
        this.statCard('邀请', `${this.site.latestDailyStatus.invitation}`, AppTheme.cyan)
      }
      .width('100%')

      // 传输组
      this.groupLabel('传输')
      Row({ space: 6 }) {
        this.statCard('上传量', formatSize(this.site.latestDailyStatus.uploaded), AppTheme.success)
        this.statCard('下载量', formatSize(this.site.latestDailyStatus.downloaded), AppTheme.danger)
        this.statCard('分享率', this.site.latestDailyStatus.ratio.toFixed(2), this.site.latestDailyStatus.ratio >= 1 ? AppTheme.success : AppTheme.warning)
      }
      .width('100%')

      // 做种组
      this.groupLabel('做种')
      Row({ space: 6 }) {
        this.statCard('做种数', `${this.site.latestDailyStatus.seed}`, AppTheme.success)
        this.statCard('下载数', `${this.site.latestDailyStatus.leech}`, AppTheme.danger)
        this.statCard('做种量', formatSize(this.site.latestDailyStatus.seedVolume), AppTheme.violet)
      }
      .width('100%')

      // 积分组
      this.groupLabel('积分')
      Row({ space: 6 }) {
        this.statCard('魔力值', formatCompact(this.site.latestDailyStatus.myBonus), AppTheme.warning)
        this.statCard('做种积分', formatCompact(this.site.latestDailyStatus.myScore), AppTheme.warning)
        this.statCard('时魔', formatCompact(this.site.latestDailyStatus.bonusHour), AppTheme.danger)
      }
      .width('100%')

      // 最近状态明细
      this.sectionTitle('最近状态')
      Column({ space: 8 }) {
        this.detailRow('日期', this.site.latestDailyStatus.date)
        this.detailRow('HR', this.site.latestDailyStatus.myHr)
        this.detailRow('做种时长', `${this.site.latestDailyStatus.seedDays} 天`)
        this.detailRow('做种体积', formatSize(this.site.latestDailyStatus.seedVolume))
        this.detailRow('时魔/小时', `${this.site.latestDailyStatus.bonusHour.toFixed(2)}`)
      }
      .width('100%')
      .padding(AppTheme.spaceInner)
      .borderRadius(12)
      .backgroundColor(AppTheme.currentCardBackground)
      .border({ width: 0.5, color: AppTheme.currentBorder })
    } else {
      EmptyView('暂无状态数据')
    }
  }

  private goalValue(goal: LevelGoal, value: number): string {
    if (value < 0) return '未登记';
    return (goal.bytes ? formatCompactBytes(value) : formatRatio(value, 3)) + goal.suffix;
  }

  @Builder
  private levelTab() {
    Column({ space: 10 }) {
      if (this.progress.milestone) {
        Text('已达到' + this.progress.milestone + '等级').fontSize(14).fontWeight(FontWeight.Bold)
          .fontColor(AppTheme.currentAccent)
      }
      Text(this.progress.title).fontSize(16).fontWeight(FontWeight.Bold).fontColor(AppTheme.currentTextPrimary)
      ForEach(this.progress.goals, (goal: LevelGoal) => {
        Column({ space: 5 }) {
          Row({ space: 6 }) {
            Text(goal.label).fontSize(14).fontColor(AppTheme.currentTextPrimary).layoutWeight(1)
            Text(goal.value < 0 ? '注册日期未知' : goal.remaining > 0 ? '还差 ' + this.goalValue(goal, goal.remaining) : '已达标')
              .fontSize(13).fontColor(goal.remaining > 0 ? AppTheme.currentTextSecondary : AppTheme.currentAccent)
          }.width('100%')
          Progress({ value: goal.percent, total: 100 }).width('100%').color(AppTheme.currentAccent)
          Text(this.goalValue(goal, goal.value) + ' / ' + this.goalValue(goal, goal.required))
            .fontSize(13).fontColor(AppTheme.currentTextSecondary)
        }.width('100%').alignItems(HorizontalAlign.Start)
      }, (goal: LevelGoal) => goal.label)
    }.alignItems(HorizontalAlign.Start).width('100%').padding(14)
    .backgroundColor(AppTheme.currentCardBackground).borderRadius(AppTheme.radiusCard)
    this.sectionTitle('站点等级')
    ForEach(this.progress.ordered, (level: SiteLevel) => {
      Column({ space: 8 }) {
        Row({ space: 8 }) {
          Text(level.displayName()).fontSize(15).fontWeight(FontWeight.Bold)
            .layoutWeight(1).fontColor(AppTheme.currentTextPrimary)
          if (level.keep || level.graduation) {
            Text(level.graduation ? '毕业' : '保号').fontSize(13).fontColor(AppTheme.currentTextSecondary)
          }
          if (level.matches(this.site.levelName.trim())) {
            Text('当前等级').fontSize(13).fontColor(AppTheme.currentAccent).fontWeight(FontWeight.Bold)
          }
        }.width('100%')
        if (level.requirements.length) {
          Text(level.requirements.join(' · ')).fontSize(14).fontColor(AppTheme.currentTextSecondary).width('100%')
        }
        if (level.rights) {
          Text(level.rights).fontSize(13).fontColor(AppTheme.currentTextMuted).width('100%')
        }
      }.width('100%').padding(14).borderRadius(AppTheme.radiusCard).backgroundColor(AppTheme.currentCardBackground)
      .border({ width: 1, color: level.matches(this.site.levelName.trim()) ? AppTheme.currentAccent : AppTheme.currentBorder })
    }, (level: SiteLevel) => level.key)
  }

  @Builder
  private signTab() {
    this.sectionTitle('签到记录')
    if (this.site.signInfo === null || Object.keys(this.site.signInfo).length === 0) {
      Text('暂无签到记录')
        .fontSize(12)
        .fontColor(AppTheme.currentTextMuted)
        .padding({ top: 20, bottom: 20 })
    } else {
      ForEach(this.sortedSignKeys(), (key: string) => {
        Column({ space: 8 }) {
          Row({ space: 8 }) {
            Text(key).fontSize(14).fontWeight(FontWeight.Medium).fontColor(AppTheme.currentTextPrimary).layoutWeight(1)
            Text(this.site.signRecord(key).updatedAt).fontSize(12).fontColor(AppTheme.currentTextMuted)
          }.width('100%')
          Text(this.site.signRecord(key).message || '暂无签到返回信息').fontSize(14)
            .fontColor(AppTheme.currentTextSecondary).width('100%')
        }.width('100%').padding(12).borderRadius(AppTheme.radiusCard).backgroundColor(AppTheme.currentCardBackground)
      }, (key: string) => key)
    }
  }

  @Builder
  private sectionTitle(title: string) {
    Text(title)
      .fontSize(13)
      .fontWeight(FontWeight.Bold)
      .fontColor(AppTheme.currentTextPrimary)
      .alignSelf(ItemAlign.Start)
      .margin({ top: 2 })
  }

  @Builder
  private groupLabel(label: string) {
    Text(label)
      .fontSize(11)
      .fontColor(AppTheme.currentTextMuted)
      .alignSelf(ItemAlign.Start)
      .margin({ top: 2 })
  }

  /** 统计卡片（1:1 对应 _statCard） */
  @Builder
  private statCard(label: string, value: string, color: string) {
    Column({ space: 3 }) {
      Text(label)
        .fontSize(9)
        .fontColor(AppTheme.currentTextMuted)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(value)
        .fontSize(12)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.chipTextColor(color))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .alignItems(HorizontalAlign.Start)
    .layoutWeight(1)
    .padding({ left: 8, right: 8, top: 8, bottom: 8 })
    .borderRadius(10)
    .backgroundColor(AppTheme.currentSurface)
    .border({ width: 0.5, color: AppTheme.currentBorder })
  }

  /** 强调色 → 文字用色：浅色系加深保证灰底可读 */
  private chipTextColor(color: string): string {
    switch (color) {
      case AppTheme.success:
        return '#16A34A';
      case AppTheme.currentAccent:
        return '#0284C7';
      case AppTheme.cyan:
        return '#0891B2';
      case AppTheme.warning:
        return '#B45309';
      case AppTheme.violet:
        return '#7C3AED';
      case AppTheme.danger:
        return '#BE123C';
      default:
        return color;
    }
  }

  /** 基本信息卡片 */
  @Builder
  private basicInfoCard() {
    Column({ space: 8 }) {
      this.detailRow('站点名称', this.site.name)
      this.detailRow('昵称', this.site.nickname.length > 0 ? this.site.nickname : '-')
      this.detailRow('排序 ID', `${this.site.sortId}`)
      this.detailRow('标签', this.site.tags.length > 0 ? this.site.tags.join(', ') : '-')
      if (this.site.timeJoin.length > 0) {
        this.detailRow('注册时间', this.site.timeJoin)
      }
    }
    .width('100%')
    .padding(AppTheme.spaceInner)
    .borderRadius(12)
    .backgroundColor(AppTheme.currentCardBackground)
    .border({ width: 0.5, color: AppTheme.currentBorder })
  }

  /** 账号信息卡片 */
  @Builder
  private accountInfoCard() {
    Column({ space: 8 }) {
      this.detailRow('用户 ID', this.site.userId.length > 0 ? this.site.userId : '-')
      this.detailRow('用户名', this.site.username.length > 0 ? this.site.username : '-')
      this.detailRow('邮箱', this.site.email.length > 0 ? this.site.email : '-')
      this.detailRow('Passkey', this.maskKey(this.site.passkey))
      this.detailRow('Authkey', this.maskKey(this.site.authkey))
    }
    .width('100%')
    .padding(AppTheme.spaceInner)
    .borderRadius(12)
    .backgroundColor(AppTheme.currentCardBackground)
    .border({ width: 0.5, color: AppTheme.currentBorder })
  }

  /** 连接设置卡片 */
  @Builder
  private connectionCard() {
    Column({ space: 8 }) {
      this.detailRow('代理', this.site.proxy.length > 0 ? this.site.proxy : '-')
      this.detailRow('镜像', this.site.mirror.length > 0 ? this.site.mirror : '-')
      this.detailRow('RSS', this.site.rss.length > 0 ? this.site.rss : '-')
      this.detailRow('种子地址', this.site.torrents.length > 0 ? this.site.torrents : '-')
      this.detailRow('Cookie', this.truncate(this.site.cookie, 40))
      this.detailRow('User-Agent', this.truncate(this.site.userAgent, 50))
    }
    .width('100%')
    .padding(AppTheme.spaceInner)
    .borderRadius(12)
    .backgroundColor(AppTheme.currentCardBackground)
    .border({ width: 0.5, color: AppTheme.currentBorder })
  }

  @Builder
  private detailRow(label: string, value: string) {
    Row({ space: 8 }) {
      Text(label)
        .fontSize(12)
        .opacity(0.6)
        .width(90)
      Text(value)
        .fontSize(12)
        .layoutWeight(1)
    }
    .width('100%')
  }
}