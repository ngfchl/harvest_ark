import { AppConfig } from '../common/AppConfig';
import { AppTheme } from '../common/AppTheme';

@Component
export struct SiteBadge {
  @Prop name: string = '';
  @Prop color: string = '';
  @Prop logo: string = '';
  @Prop privacy: boolean = false;
  @State index: number = 0;
  private urls: string[] = [];

  aboutToAppear(): void {
    const name = this.name.trim();
    if (name && AppConfig.baseUrl) {
      this.urls = ['png', 'gif', 'jpg', 'jpeg', 'webp', 'ico'].map(ext =>
        AppConfig.apiUrl('/local/icons/' + encodeURIComponent(name) + '.' + ext));
    }
    if (this.logo) this.urls.push(this.logo);
  }

  build() {
    Stack() {
      Text(this.privacy ? '·' : (this.name.trim()[0] || '?').toUpperCase()).fontWeight(FontWeight.Bold)
        .fontSize(16).fontColor(Color.White)
      if (!this.privacy && this.index < this.urls.length) {
        Image(this.urls[this.index]).width('100%').height('100%').objectFit(ImageFit.Cover)
          .onError(() => this.index++)
      }
    }.width(34).height(34).borderRadius(17).clip(true)
      .backgroundColor(/^#[\da-f]{6}$/i.test(this.color) ? this.color : AppTheme.currentAccent)
  }
}
