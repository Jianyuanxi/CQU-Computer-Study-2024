/**
 * 桌面卡片扩展（独立进程）：只负责记下卡片 id，并让新卡片立刻显示当前歌曲。
 * 播放状态变化后的刷新由主进程的 CardSync.push 完成。
 */
import { Want } from '@kit.AbilityKit';
import { formBindingData, FormExtensionAbility, formInfo } from '@kit.FormKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { CardSync } from '../model/CardSync';

/** 桌面卡片扩展：运行在独立进程，只做轻量工作，播放控制通过卡片按钮 call 到主进程 */
export default class EntryFormAbility extends FormExtensionAbility {
  /** 添加卡片：记下卡片 id，并立刻返回当前歌曲的数据，新卡片不会空白 */
  onAddForm(want: Want): formBindingData.FormBindingData {
    CardSync.dir = this.context.filesDir;
    // 系统在 want 里带卡片 id（IDENTITY_KEY）
    const id: string = (want.parameters?.[formInfo.FormParam.IDENTITY_KEY] ?? '') as string;
    if (id) {
      CardSync.add(id);
    }
    const fds: number[] = [];
    const data: formBindingData.FormBindingData =
      formBindingData.createFormBindingData(CardSync.build(CardSync.readState(), fds));
    // 文件描述符在数据交给系统后由系统复制，这里稍后关闭
    setTimeout(() => fds.forEach((fd: number) => fs.closeSync(fd)), 3000);
    return data;
  }

  /** 卡片从桌面移除：从记录里删掉，主进程之后不再刷新它 */
  onRemoveForm(formId: string): void {
    CardSync.dir = this.context.filesDir;
    CardSync.remove(formId);
  }

  onUpdateForm(formId: string): void {
    // 不做定时刷新：状态变化时主进程会主动推送
  }

  // 卡片按钮走 postCardAction 的 call 方式到主进程，这里的 message 事件没有用到
  onFormEvent(formId: string, message: string): void {
  }

  /** 查询卡片状态：始终就绪 */
  onAcquireFormState(want: Want): formInfo.FormState {
    return formInfo.FormState.READY;
  }
}
