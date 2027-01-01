import { AppTheme } from '../common/AppTheme';
import { SafeArea } from '../common/SafeArea';

@Component
export struct BrowserDialogHeader {
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop symbol: Resource = $r('sys.symbol.ellipsis_circle');
  @Prop danger: boolean = false;
  @Prop hasFooter: boolean = false;
  close: () => void = () => {};

  build() {
    Row({ space: 12 }) {
      Column() {
        SymbolGlyph(this.symbol).fontSize(18)
          .fontColor([this.danger ? AppTheme.danger : AppTheme.currentAccent])
      }.width(36).height(36).justifyContent(FlexAlign.Center).borderRadius(11)
      .backgroundColor(this.danger ? AppTheme.dangerLight : AppTheme.accentLight)
      Column({ space: 3 }) {
        Text(this.title).fontSize(16).fontWeight(FontWeight.Bold).fontColor(AppTheme.currentTextPrimary)
          .maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.subtitle) {
          Text(this.subtitle).fontSize(12).fontColor(AppTheme.currentTextSecondary).maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      Button({ type: ButtonType.Normal }) {
        SymbolGlyph($r('sys.symbol.xmark')).fontSize(17).fontColor([AppTheme.currentTextSecondary])
      }.width(32).height(32).padding(0).borderRadius(16).backgroundColor(AppTheme.currentSurface)
      .accessibilityText('关闭').onClick(this.close)
    }.width('100%').alignItems(VerticalAlign.Center)
  }
}

@Component
export struct BrowserSectionTitle {
  @Prop title: string = '';
  build() {
    Text(this.title).fontSize(12).fontWeight(FontWeight.Medium).fontColor(AppTheme.currentTextSecondary)
      .width('100%').margin({ top: 2 })
  }
}

@Component
export struct BrowserActionRow {
  @Prop label: string = '';
  @Prop subtitle: string = '';
  @Prop symbol: Resource = $r('sys.symbol.chevron_right');
  @Prop selected: boolean = false;
  @Prop danger: boolean = false;
  @Prop disabled: boolean = false;
  action: () => void = () => {};

  build() {
    Row({ space: 11 }) {
      Column() {
        SymbolGlyph(this.symbol).fontSize(17)
          .fontColor([this.danger ? AppTheme.danger : (this.selected ? AppTheme.currentAccent : AppTheme.currentTextSecondary)])
      }.width(30).height(30).justifyContent(FlexAlign.Center).borderRadius(9)
      .backgroundColor(this.danger ? AppTheme.dangerLight : (this.selected ? AppTheme.accentLight : AppTheme.currentBackground))
      Column({ space: 2 }) {
        Text(this.label).fontSize(14).fontWeight(FontWeight.Medium)
          .fontColor(this.danger ? AppTheme.danger : AppTheme.currentTextPrimary).maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.subtitle) {
          Text(this.subtitle).fontSize(11).fontColor(AppTheme.currentTextMuted).maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      SymbolGlyph(this.selected ? $r('sys.symbol.checkmark') : $r('sys.symbol.chevron_right')).fontSize(14)
        .fontColor([this.selected ? AppTheme.currentAccent : AppTheme.currentTextMuted])
    }.width('100%').constraintSize({ minHeight: 44 }).padding({ left: 8, right: 8, top: 5, bottom: 5 })
    .borderRadius(13).backgroundColor(this.selected ? AppTheme.accentLight : AppTheme.currentSurface)
    .border({ width: this.selected ? 1 : 0.5, color: this.selected ? AppTheme.currentAccent : AppTheme.currentBorder })
    .opacity(this.disabled ? 0.45 : 1).enabled(!this.disabled).onClick(this.action)
  }
}

@Component
export struct BrowserActionTile {
  @Prop label: string = '';
  @Prop symbol: Resource = $r('sys.symbol.chevron_right');
  @Prop selected: boolean = false;
  @Prop danger: boolean = false;
  @Prop disabled: boolean = false;
  action: () => void = () => {};

  build() {
    Column({ space: 7 }) {
      SymbolGlyph(this.symbol).fontSize(17)
        .fontColor([this.danger ? AppTheme.danger : (this.selected ? AppTheme.onAccent : AppTheme.currentAccent)])
      Text(this.label).fontSize(12).fontWeight(FontWeight.Medium).maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis }).textAlign(TextAlign.Center)
        .fontColor(this.danger ? AppTheme.danger : (this.selected ? AppTheme.onAccent : AppTheme.currentTextPrimary))
    }.width('100%').height(54).justifyContent(FlexAlign.Center).padding({ left: 5, right: 5 })
    .borderRadius(13).backgroundColor(this.selected ? AppTheme.currentAccent :
      (this.danger ? AppTheme.dangerLight : AppTheme.currentSurface))
    .border({ width: 0.5, color: this.selected ? AppTheme.currentAccent : AppTheme.currentBorder })
    .opacity(this.disabled ? 0.45 : 1).enabled(!this.disabled).onClick(this.action)
  }
}

@Component
export struct BrowserMessageBanner {
  @Prop text: string = '';
  @Prop kind: string = 'info';

  build() {
    if (this.text) {
      Row({ space: 8 }) {
        SymbolGlyph(this.kind === 'error' ? $r('sys.symbol.exclamationmark_triangle') :
          (this.kind === 'success' ? $r('sys.symbol.checkmark_circle') : $r('sys.symbol.info_circle'))).fontSize(16)
          .fontColor([this.kind === 'error' ? AppTheme.danger : (this.kind === 'success' ? AppTheme.success : AppTheme.currentAccent)])
        Text(this.text).fontSize(12).fontColor(AppTheme.currentTextPrimary).layoutWeight(1)
      }.width('100%').padding(10).borderRadius(11)
      .backgroundColor(this.kind === 'error' ? AppTheme.dangerLight :
        (this.kind === 'success' ? AppTheme.successLight : AppTheme.accentLight))
    }
  }
}

@Component
export struct BrowserSheetFrame {
  @StorageLink('safeAreaRevision') safeAreaRevision: number = 0;
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop symbol: Resource = $r('sys.symbol.ellipsis_circle');
  @Prop danger: boolean = false;
  @Prop hasFooter: boolean = false;
  close: () => void = () => {};
  @BuilderParam body: () => void = this.emptyBody;
  @BuilderParam footer: () => void = this.emptyBody;

  @Builder
  private emptyBody() {}

  build() {
    Column({ space: 10 }) {
      BrowserDialogHeader({ title: this.title, subtitle: this.subtitle, symbol: this.symbol,
        danger: this.danger, close: this.close })
      Divider().color(AppTheme.currentBorder)
      Scroll() {
        this.body()
      }.constraintSize({ maxHeight: SafeArea.sheetBodyHeight(this.hasFooter ? 168 : 112) }).width('100%').align(Alignment.Top)
      this.footer()
    }.width('100%').padding({ left: 16, right: 16, top: 12, bottom: SafeArea.bottomPadding + 12 })
    .backgroundColor(AppTheme.currentCardBackground).constraintSize({ maxHeight: SafeArea.sheetMaxHeight })
  }
}
