import { asset } from '@kit.AssetStoreKit';
import { util } from '@kit.ArkTS';

/** 保存的登录凭据 */
export class Credential {
  username: string = '';
  password: string = '';
}

const ALIAS: string = 'cqu_sso_login';

function toBytes(s: string): Uint8Array {
  return new util.TextEncoder().encodeInto(s);
}

function fromBytes(b: Uint8Array): string {
  return util.TextDecoder.create('utf-8').decodeToString(b);
}

/**
 * 账号密码存进系统 Asset Store（关键资产存储服务，系统加密，卸载应用即删除），
 * 不放明文 Preferences。密码作为 SECRET，账号放普通标签 DATA_LABEL_NORMAL_1。
 */
export class CredentialStore {
  static async save(c: Credential): Promise<void> {
    const attr: asset.AssetMap = new Map();
    attr.set(asset.Tag.ALIAS, toBytes(ALIAS));
    attr.set(asset.Tag.SECRET, toBytes(c.password));
    attr.set(asset.Tag.DATA_LABEL_NORMAL_1, toBytes(c.username));
    attr.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_FIRST_UNLOCKED);
    attr.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.OVERWRITE);
    await asset.add(attr);
  }

  /** 没有保存过返回 undefined */
  static async load(): Promise<Credential | undefined> {
    const query: asset.AssetMap = new Map();
    query.set(asset.Tag.ALIAS, toBytes(ALIAS));
    query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
    try {
      const res: Array<asset.AssetMap> = await asset.query(query);
      if (res.length === 0) {
        return undefined;
      }
      const c = new Credential();
      c.password = fromBytes(res[0].get(asset.Tag.SECRET) as Uint8Array);
      c.username = fromBytes(res[0].get(asset.Tag.DATA_LABEL_NORMAL_1) as Uint8Array);
      return c;
    } catch (e) {
      // 未找到时 query 抛 24000002，按没有保存处理
      return undefined;
    }
  }

  static async remove(): Promise<void> {
    const query: asset.AssetMap = new Map();
    query.set(asset.Tag.ALIAS, toBytes(ALIAS));
    try {
      await asset.remove(query);
    } catch (e) {
      // 本来就没有，忽略
    }
  }
}
