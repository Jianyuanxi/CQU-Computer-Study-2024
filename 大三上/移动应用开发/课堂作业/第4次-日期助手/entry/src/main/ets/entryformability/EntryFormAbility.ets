// 服务卡片：桌面展示最近一个倒计时
import { formBindingData, FormExtensionAbility, formInfo } from '@kit.FormKit';
import { Want } from '@kit.AbilityKit';
import { Store } from '../common/Store';

export default class EntryFormAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    const id: string = (want.parameters?.[formInfo.FormParam.IDENTITY_KEY] ?? '') as string;
    if (id.length > 0) {
      Store.addFormId(this.context, id);
    }
    return Store.cardBinding(this.context);
  }

  onUpdateForm(formId: string): void {
    Store.refreshForms(this.context);
  }

  onRemoveForm(formId: string): void {
    Store.removeFormId(this.context, formId);
  }

  onFormEvent(formId: string, message: string): void {
  }

  onAcquireFormState(want: Want): formInfo.FormState {
    return formInfo.FormState.READY;
  }
}
