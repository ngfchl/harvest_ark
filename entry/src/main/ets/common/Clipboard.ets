import { pasteboard } from '@kit.BasicServicesKit';
import { redactLog } from '../model/Redaction';

export class Clipboard {
  static async copy(text: string): Promise<void> {
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, redactLog(text));
    await pasteboard.getSystemPasteboard().setData(data);
  }
}

export async function copySensitive(text: string): Promise<void> {
  const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
  await pasteboard.getSystemPasteboard().setData(data);
}
