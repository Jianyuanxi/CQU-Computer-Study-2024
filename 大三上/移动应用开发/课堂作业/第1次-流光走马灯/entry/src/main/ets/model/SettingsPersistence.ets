import { Context } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import {
  DEFAULT_TEXT,
  K_BG_COLOR,
  K_BOLD,
  K_FONT_SIZE,
  K_RTL,
  K_SPEED,
  K_TEXT,
  K_TEXT_COLOR
} from './Settings';

const PREFERENCES_NAME: string = 'marquee_settings';

export interface SettingsSnapshot {
  text: string;
  fontSize: number;
  speed: number;
  textColor: string;
  bgColor: string;
  rightToLeft: boolean;
  bold: boolean;
}

export async function loadSettings(context: Context): Promise<SettingsSnapshot> {
  const store = await preferences.getPreferences(context, PREFERENCES_NAME);
  return {
    text: await store.get(K_TEXT, DEFAULT_TEXT) as string,
    fontSize: await store.get(K_FONT_SIZE, 48) as number,
    speed: await store.get(K_SPEED, 120) as number,
    textColor: await store.get(K_TEXT_COLOR, '#FFFFFF') as string,
    bgColor: await store.get(K_BG_COLOR, '#000000') as string,
    rightToLeft: await store.get(K_RTL, true) as boolean,
    bold: await store.get(K_BOLD, false) as boolean
  };
}

export async function saveSettings(context: Context, settings: SettingsSnapshot): Promise<void> {
  const store = await preferences.getPreferences(context, PREFERENCES_NAME);
  await store.put(K_TEXT, settings.text);
  await store.put(K_FONT_SIZE, settings.fontSize);
  await store.put(K_SPEED, settings.speed);
  await store.put(K_TEXT_COLOR, settings.textColor);
  await store.put(K_BG_COLOR, settings.bgColor);
  await store.put(K_RTL, settings.rightToLeft);
  await store.put(K_BOLD, settings.bold);
  await store.flush();
}
