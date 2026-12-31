/** 备份恢复扩展：系统备份、换机迁移时保留曲库和听歌记录 */
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BackupExtensionAbility, BundleVersion } from '@kit.CoreFileKit';

// hilog 日志域
const DOMAIN = 0x0000;

export default class EntryBackupAbility extends BackupExtensionAbility {
  /** 系统备份时回调（数据都在沙箱 files 目录，按默认规则备份） */
  async onBackup() {
    hilog.info(DOMAIN, 'testTag', 'onBackup ok');
    await Promise.resolve();
  }

  /** 系统恢复时回调 */
  async onRestore(bundleVersion: BundleVersion) {
    hilog.info(DOMAIN, 'testTag', 'onRestore ok %{public}s', JSON.stringify(bundleVersion));
    await Promise.resolve();
  }
}