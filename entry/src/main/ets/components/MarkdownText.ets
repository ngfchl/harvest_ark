import { AppTheme } from '../common/AppTheme';
import { MarkdownSpan, markdownSpans } from '../model/Markdown';

@Component
export struct MarkdownText {
  @Prop content: string = '';
  link: (url: string) => void = () => {};
  @Prop textSize: number = 14;

  build() {
    Text() {
      ForEach(markdownSpans(this.content), (part: MarkdownSpan, index: number) => {
        Span(part.text)
          .fontSize(part.style === 1 ? this.textSize + 3 : this.textSize)
          .fontWeight(part.style === 1 || part.style === 2 ? FontWeight.Bold : FontWeight.Normal)
          .fontStyle(part.style === 4 ? FontStyle.Italic : FontStyle.Normal)
          .fontFamily(part.style === 3 ? 'monospace' : 'sans-serif')
          .fontColor(part.style === 5 ? AppTheme.currentAccent : AppTheme.currentTextPrimary)
          .decoration({ type: part.style === 5 ? TextDecorationType.Underline : TextDecorationType.None })
          .onClick(() => { if (part.url) this.link(part.url); })
      }, (part: MarkdownSpan, index: number) => String(index) + ':' + part.style + ':' + part.text + ':' + part.url)
    }.fontSize(this.textSize).lineHeight(this.textSize + 8).width('100%')
      .wordBreak(WordBreak.BREAK_ALL).copyOption(CopyOptions.LocalDevice)
      .fontColor(AppTheme.currentTextPrimary)
  }
}
