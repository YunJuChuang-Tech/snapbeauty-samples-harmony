import {
  SnapBeautyEngine, SkinParams, FaceParams, Catalog,
  EyeMakeupParams, LowLightParams, StudioLightingParams, ChromaKeyParams, AvatarMode
} from '@snapbeauty/core';
import preferences from '@ohos.data.preferences';
import common from '@ohos.app.ability.common';
import { DecodedBgImage, StickerPackSpec } from './StickerAssets';
import { AvatarPackSpec } from './AvatarAssets';

export class EffectOption {
  id: string;
  label: string;
  neutral: number;
  constructor(id: string, label: string, neutral: number = 0) {
    this.id = id; this.label = label; this.neutral = neutral;
  }
}
export const TABS: string[] = [
  '美肤', '美型', '妆容', '滤镜', '口红', '腮红', '眉毛', '眼妆', '贴纸', '手势', '暗光', '背景', '追光', '绿幕', '3D头像'
];
export const SKIN: EffectOption[] = [
  new EffectOption('smoothing', '磨皮'), new EffectOption('brightening', '美白'),
  new EffectOption('rosiness', '红润'), new EffectOption('aegyoSal', '卧蚕'),
  new EffectOption('sharpness', '锐化'), new EffectOption('texture', '清晰'),
  new EffectOption('blemishRemoval', '祛斑痘'), new EffectOption('eyeBrightening', '亮眼'),
  new EffectOption('teethWhitening', '美牙'), new EffectOption('undereyeBags', '去黑眼圈'),
  new EffectOption('smileLines', '去法令纹'), new EffectOption('faceContour', '五官立体')
];
export const FACE: EffectOption[] = [
  new EffectOption('faceSlimming', '瘦脸'), new EffectOption('faceVTaper', 'V 脸'),
  new EffectOption('faceNarrowing', '窄脸'), new EffectOption('faceShortening', '短脸'),
  new EffectOption('faceShrinking', '小脸'), new EffectOption('cheekboneWidth', '颧骨'),
  new EffectOption('jawWidth', '下颌骨'), new EffectOption('eyeScale', '大眼'),
  new EffectOption('eyeRoundness', '圆眼'), new EffectOption('chinLength', '下巴', 0.5),
  new EffectOption('foreheadHeight', '额头', 0.5), new EffectOption('noseWidth', '瘦鼻'),
  new EffectOption('mouthSize', '嘴型', 0.5), new EffectOption('lipFullness', '唇厚', 0.5),
  new EffectOption('eyePosition', '眼睛高度', 0.5), new EffectOption('eyeCornerOpening', '开眼角'),
  new EffectOption('eyelidFold', '眼睑下至'), new EffectOption('eyeDistance', '眼距', 0.5),
  new EffectOption('eyeTilt', '眼睛倾斜', 0.5), new EffectOption('noseLength', '鼻长', 0.5),
  new EffectOption('philtrumLength', '人中', 0.5), new EffectOption('mouthCorners', '微笑嘴角'),
  new EffectOption('browPosition', '眉高', 0.5), new EffectOption('browDistance', '眉间距', 0.5),
  new EffectOption('browThickness', '眉毛粗细', 0.5)
];
const LIPSTICKS: EffectOption[] = [new EffectOption('', '无'), new EffectOption('coral', '珊瑚色'),
  new EffectOption('grapefruit', '西柚色'), new EffectOption('rosewood', '豆沙粉'),
  new EffectOption('tangerine', '元气橘'), new EffectOption('vintage', '复古红')];
const LIP_COLORS: number[][] = [[], [.425, .135, .130, .780], [.495, .088, .075, .850],
  [.455, .120, .106, .820], [.515, .118, .088, .840], [.415, .012, .032, .900]];
export const BLUSHES: EffectOption[] = [
  new EffectOption('', '关闭'), new EffectOption('peach', '日常'), new EffectOption('apricot', '甜橙'),
  new EffectOption('rose', '蔷薇'), new EffectOption('berry', '知性'),
  new EffectOption('sunburn', '冻伤'), new EffectOption('tipsy', '微醺')
];
export const EYEBROWS: EffectOption[] = [
  new EffectOption('', '关闭'), new EffectOption('natural', '自然'), new EffectOption('soft', '柔雾'),
  new EffectOption('wild', '野生'), new EffectOption('arch', '弯月'),
  new EffectOption('fine', '细挑'), new EffectOption('bold', '英气')
];
export const EYE_MAKEUPS: EffectOption[] = [
  new EffectOption('', '关闭'), new EffectOption('daily', '日常裸棕'), new EffectOption('sweet', '纯欲蜜桃'),
  new EffectOption('smoky', '轻烟熏'), new EffectOption('glam', '碎钻闪耀'),
  new EffectOption('cool', '清冷蓝灰'), new EffectOption('forest', '森系微醺'),
  new EffectOption('lens:amber_brown', '美瞳·琥珀'), new EffectOption('lens:milk_tea', '美瞳·奶咖'),
  new EffectOption('lens:mist_gray', '美瞳·冷灰'), new EffectOption('lens:hazel_gold', '美瞳·榛果'),
  new EffectOption('lens:ocean_blue', '美瞳·蓝灰'), new EffectOption('lens:olive_green', '美瞳·橄榄')
];
export const LOW_LIGHTS: EffectOption[] = [
  new EffectOption('', '关闭'), new EffectOption('auto', '智能暗光'),
  new EffectOption('night', '夜播增强'), new EffectOption('backlit', '逆光补光')
];
export const BACKGROUNDS: EffectOption[] = [
  new EffectOption('', '关闭'), new EffectOption('blur', '背景虚化'),
  new EffectOption('office', '办公室'), new EffectOption('studio', '影棚'), new EffectOption('lounge', '客厅')
];
export const STUDIO_LIGHTS: EffectOption[] = [
  new EffectOption('', '关闭'), new EffectOption('studio_key', '影棚'),
  new EffectOption('cinematic_cool', '冷调'), new EffectOption('color_pop', '留色')
];
export const CHROMA_KEYS: EffectOption[] = [
  new EffectOption('', '关闭'), new EffectOption('green', '绿幕'),
  new EffectOption('blue', '蓝幕'), new EffectOption('smoothness', '边缘羽化'),
  new EffectOption('spill', '去溢色')
];

// Unified 5-platform female/male presets (unchanged).
const DEFAULT_SKIN: number[] = [0.65, 0.35, 0.1, 0.9, 0.4, 0.12, 0.38, 0.28, 0, 0.45, 0.35, 0.28];
const MALE_SKIN: number[] = [0.65, 0.35, 0.12, 0.4, 0.22, 0.06, 0.48, 0.28, 0, 0.55, 0.35, 0.18];
const DEFAULT_FACE: number[] = [0.28, 0.22, 0, 0, 0.15, 0.15, 0.18, 0.18, 0.10, 0.5, 0.5, 0.14, 0.5, 0.5, 0.5, 0, 0, 0.5, 0.5, 0.5, 0.5, 0, 0.5, 0.5, 0.5];
const MALE_FACE: number[] = [0.24, 0.16, 0, 0, 0.15, 0, 0, 0.18, 0, 0.5, 0.5, 0.14, 0.5, 0.5, 0.5, 0, 0, 0.5, 0.5, 0.5, 0.5, 0, 0.5, 0.5, 0.5];
const SETTINGS_SCHEMA: number = 4;

function seriesName(family: string): string {
  if (family === 'bright') { return '明亮'; }
  if (family === 'rose') { return '玫瑰'; }
  if (family === 'stylized') { return '个性'; }
  if (family === 'mono') { return '黑白'; }
  if (family === 'cool') { return '冷调'; }
  if (family === 'peach') { return '蜜桃'; }
  if (family === 'warm') { return '暖调'; }
  if (family === 'fresh') { return '清新'; }
  if (family === 'muted') { return '柔灰'; }
  if (family === 'natural') { return '自然'; }
  return '';
}
export function filterLabel(key: string): string {
  let end = key.length;
  while (end > 0 && key.charCodeAt(end - 1) >= 48 && key.charCodeAt(end - 1) <= 57) { end--; }
  const series = seriesName(key.substring(0, end));
  if (series.length > 0) { return `${series} ${key.substring(end)}`; }
  let hash = 0;
  for (let i = 0; i < key.length; i++) { hash = (Math.imul(31, hash) + key.charCodeAt(i)) | 0; }
  const hex = (hash < 0 ? hash + 4294967296 : hash).toString(16);
  return `光谱 ${hex.length > 4 ? hex.substring(hex.length - 4) : hex}`;
}
interface SavedSettings {
  schema: number; skin: number[]; face: number[]; filter: string; filterStrength: number;
  makeup: string; makeupStrength: number; coupled: boolean; front: boolean; tab: number; selected: number[];
}

function unit(value: number, fallback: number = 0): number {
  return Number.isFinite(value) ? Math.max(0, Math.min(1, value)) : fallback;
}

export class EffectSettings {
  skin: number[] = DEFAULT_SKIN.slice();
  face: number[] = DEFAULT_FACE.slice();
  filters: EffectOption[] = [new EffectOption('', '原色')];
  makeups: EffectOption[] = [new EffectOption('', '无妆')];
  stickers: EffectOption[] = [new EffectOption('', '关闭'), new EffectOption('anchor_hud', '锚点 HUD')];
  gestures: EffectOption[] = [new EffectOption('', '关闭'), new EffectOption('anchor_hud', '手势 HUD')];
  avatars: EffectOption[] = [new EffectOption('', '关闭'), new EffectOption('hud_only', '52维数据')];
  filter: string = '';
  filterStrength: number = 0.6;
  makeup: string = '';
  makeupStrength: number = 0.6;
  coupled: boolean = false;
  front: boolean = true;
  tab: number = 0;
  selected: number[] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
  lipstickLevels: number[] = [0.6, 0.6, 0.6, 0.6, 0.6, 0.6];
  blushStrength: number = 0.50;
  eyebrowStrength: number = 0.58;
  eyeMakeupStrength: number = 0.75;
  stickerId: string = '';
  stickerPath: string = '';
  handBundlePath: string = '';
  avatarId: string = '';
  avatarPath: string = '';
  avatarMode: AvatarMode = AvatarMode.HEAD_OVERLAY;
  blendshapeModelPath: string = '';
  anchorHud: boolean = false;
  lowLightStrength: number = 1.0;
  backgroundBlur: number = 0.70;
  backgroundImage: DecodedBgImage | null = null;
  backgroundImageKey: string = '';
  studioStrength: number = 1.0;
  chromaMode: string = '';
  chromaSimilarity: number = 0.40;
  chromaSmoothness: number = 0.10;
  chromaSpill: number = 0.35;
  maxFaces: number = 2;
  frameBudgetMs: number = 1000 / 30;
  malePreset: boolean = false;
  private catalog: Catalog | undefined;
  private store: preferences.Preferences | undefined;
  private appliedStickerPath: string = '';
  private appliedHandBundlePath: string = '';
  private appliedBlendshapeModelPath: string = '';
  private appliedAvatarPath: string = '';
  private appliedAvatarMode: AvatarMode = AvatarMode.OFF;
  private appliedBgKey: string = '';
  private appliedBgBlur: number = -1;

  initialize(context: common.UIAbilityContext, catalog: Catalog, filterIds: string[], specs: StickerPackSpec[] = [], avatarSpecs: AvatarPackSpec[] = []): void {
    this.catalog = catalog;
    const filterKeys: string[] = [];
    for (const id of filterIds) {
      if (id !== 'origin' && !filterKeys.includes(id)) { filterKeys.push(id); }
    }
    filterKeys.sort();
    this.filters = [new EffectOption('', '原色')].concat(filterKeys.map((id: string) => new EffectOption(id, filterLabel(id))));
    this.makeups = [new EffectOption('', '无妆')].concat(catalog.makeup.map((row) =>
      new EffectOption(row.key, row.label.length > 0 ? row.label : row.key)));
    const faceStickers: EffectOption[] = [new EffectOption('', '关闭')];
    const gestureStickers: EffectOption[] = [new EffectOption('', '关闭')];
    const safeSpecs = specs || [];
    for (const s of safeSpecs) {
      const opt = new EffectOption(s.id, s.name);
      if (s.isGesture) { gestureStickers.push(opt); } else { faceStickers.push(opt); }
    }
    faceStickers.push(new EffectOption('anchor_hud', '锚点 HUD'));
    gestureStickers.push(new EffectOption('anchor_hud', '手势 HUD'));
    this.stickers = faceStickers;
    this.gestures = gestureStickers;
    this.updateAvatarSpecs(avatarSpecs || []);

    this.useAndroidDefaults();
    this.store = preferences.getPreferencesSync(context, { name: 'camera-effects-v1' });
    try {
      const saved = JSON.parse(this.store.getSync('settings', '{}') as string) as SavedSettings;
      if (saved.schema !== SETTINGS_SCHEMA) { return; }
      this.front = saved.front !== false;
      this.useAndroidDefaults();
    } catch (_) { /* Invalid or older preferences keep safe defaults. */ }
  }

  updateStickerSpecs(specs: StickerPackSpec[]): void {
    const faceStickers: EffectOption[] = [new EffectOption('', '关闭')];
    const gestureStickers: EffectOption[] = [new EffectOption('', '关闭')];
    for (const s of specs) {
      const opt = new EffectOption(s.id, s.name);
      if (s.isGesture) { gestureStickers.push(opt); } else { faceStickers.push(opt); }
    }
    faceStickers.push(new EffectOption('anchor_hud', '锚点 HUD'));
    gestureStickers.push(new EffectOption('anchor_hud', '手势 HUD'));
    this.stickers = faceStickers;
    this.gestures = gestureStickers;
    const sIdx = this.stickers.findIndex((o: EffectOption) => o.id === this.stickerId);
    const gIdx = this.gestures.findIndex((o: EffectOption) => o.id === this.stickerId);
    this.selected[8] = sIdx >= 0 ? sIdx : 0;
    this.selected[9] = gIdx >= 0 ? gIdx : 0;
  }

  updateAvatarSpecs(specs: AvatarPackSpec[]): void {
    const list: EffectOption[] = [new EffectOption('', '关闭')];
    for (const s of specs) {
      list.push(new EffectOption(s.id, s.name));
    }
    list.push(new EffectOption('hud_only', '52维数据'));
    this.avatars = list;
    const aIdx = this.avatars.findIndex((o: EffectOption) => o.id === this.avatarId);
    this.selected[14] = aIdx >= 0 ? aIdx : 0;
  }

  setActiveAvatar(packId: string, localPath: string, mode?: AvatarMode): void {
    this.avatarId = packId;
    this.avatarPath = packId === 'hud_only' ? '' : localPath;
    if (mode !== undefined) { this.avatarMode = mode; }
    const aIdx = this.avatars.findIndex((o: EffectOption) => o.id === packId);
    this.selected[14] = aIdx >= 0 ? aIdx : 0;
  }

  options(tab: number = this.tab): EffectOption[] {
    switch (tab) {
      case 0: return SKIN;
      case 1: return FACE;
      case 2: return this.makeups;
      case 3: return this.filters;
      case 4: return LIPSTICKS;
      case 5: return BLUSHES;
      case 6: return EYEBROWS;
      case 7: return EYE_MAKEUPS;
      case 8: return this.stickers;
      case 9: return this.gestures;
      case 10: return LOW_LIGHTS;
      case 11: return BACKGROUNDS;
      case 12: return STUDIO_LIGHTS;
      case 13: return CHROMA_KEYS;
      case 14: return this.avatars;
      default: return SKIN;
    }
  }

  sliderTitle(pendingLabel: string = ''): string {
    switch (this.tab) {
      case 2: return '妆容浓度';
      case 3: return '滤镜';
      case 4: return '口红';
      case 5: return '腮红强度';
      case 6: return '眉毛强度';
      case 7: {
        const key = EYE_MAKEUPS[this.selected[7]]?.id || '';
        return key.startsWith('lens:') ? '美瞳强度' : '眼妆强度';
      }
      case 8: return pendingLabel.length > 0 ? pendingLabel : '2D 贴纸';
      case 9: return pendingLabel.length > 0 ? pendingLabel : '手势特效';
      case 10: return '暗光强度';
      case 11: return this.selected[11] === 1 ? '虚化强度' : '虚拟背景';
      case 12: return '追光强度';
      case 13: {
        const idx = this.selected[13];
        if (idx === 1) { return '绿幕相似度'; }
        if (idx === 2) { return '蓝幕相似度'; }
        if (idx === 3) { return '边缘羽化'; }
        if (idx === 4) { return '去溢色'; }
        return '绿幕抠图';
      }
      case 14: return pendingLabel.length > 0 ? pendingLabel : (this.avatarMode === AvatarMode.HEAD_OVERLAY ? '3D头像 · AR头套' : '3D头像 · 背景替换');
      default: return this.options()[this.selected[this.tab]]?.label || '强度';
    }
  }

  sliderEnabled(): boolean {
    if (this.tab < 2) { return true; }
    if (this.tab === 8 || this.tab === 9 || this.tab === 14) { return false; }
    if (this.tab === 11) { return this.selected[11] === 1; }
    if (this.tab === 13) { return this.chromaMode.length > 0 && this.selected[13] > 0; }
    return this.selected[this.tab] > 0;
  }

  setActiveSticker(packId: string, localPath: string): void {
    this.stickerId = packId;
    this.stickerPath = localPath;
    const sIdx = this.stickers.findIndex((o: EffectOption) => o.id === packId);
    const gIdx = this.gestures.findIndex((o: EffectOption) => o.id === packId);
    this.selected[8] = sIdx >= 0 ? sIdx : 0;
    this.selected[9] = gIdx >= 0 ? gIdx : 0;
  }

  select(index: number): void {
    this.selected[this.tab] = index;
    if (this.tab === 2) {
      this.makeup = this.makeups[index].id;
      const row = this.catalog?.makeup.find((item) => item.key === this.makeup);
      if (this.makeup) {
        this.filter = row?.filter && this.filters.some((item: EffectOption) => item.id === row.filter) ? row.filter : '';
        this.filterStrength = this.makeupStrength;
        this.coupled = true;
      } else if (this.coupled) { this.filter = ''; this.coupled = false; }
      this.selected[3] = this.filters.findIndex((item: EffectOption) => item.id === this.filter);
    } else if (this.tab === 3) {
      this.filter = this.filters[index].id; this.coupled = false;
    } else if (this.tab === 13) {
      if (index === 0) { this.chromaMode = ''; }
      else if (index === 1) {
        this.chromaMode = 'green';
        if (this.selected[11] === 0) { this.selected[11] = 3; }
      } else if (index === 2) {
        this.chromaMode = 'blue';
        if (this.selected[11] === 0) { this.selected[11] = 3; }
      } else if (this.chromaMode.length === 0) {
        this.chromaMode = 'green';
        if (this.selected[11] === 0) { this.selected[11] = 3; }
      }
    }
  }

  strength(): number {
    switch (this.tab) {
      case 0: return this.skin[this.selected[0]];
      case 1: return this.face[this.selected[1]];
      case 2: return this.makeupStrength;
      case 3: return this.filterStrength;
      case 4: return this.lipstickLevels[this.selected[4]];
      case 5: return this.blushStrength;
      case 6: return this.eyebrowStrength;
      case 7: return this.eyeMakeupStrength;
      case 10: return this.lowLightStrength;
      case 11: return this.backgroundBlur;
      case 12: return this.studioStrength;
      case 13:
        if (this.selected[13] === 3) { return this.chromaSmoothness; }
        if (this.selected[13] === 4) { return this.chromaSpill; }
        return this.chromaSimilarity;
      default: return 0;
    }
  }

  change(value: number): void {
    const v = unit(value);
    switch (this.tab) {
      case 0: this.skin[this.selected[0]] = v; break;
      case 1: this.face[this.selected[1]] = v; break;
      case 2: this.makeupStrength = v; if (this.coupled) { this.filterStrength = v; } break;
      case 3: this.filterStrength = v; this.coupled = false; break;
      case 4: this.lipstickLevels[this.selected[4]] = v; break;
      case 5: this.blushStrength = v; break;
      case 6: this.eyebrowStrength = v; break;
      case 7: this.eyeMakeupStrength = v; break;
      case 10: this.lowLightStrength = v; break;
      case 11: this.backgroundBlur = v; break;
      case 12: this.studioStrength = v; break;
      case 13:
        if (this.selected[13] === 3) { this.chromaSmoothness = v; }
        else if (this.selected[13] === 4) { this.chromaSpill = v; }
        else { this.chromaSimilarity = v; }
        break;
    }
  }

  resetItem(): void {
    if (this.tab === 0) {
      const defaults = this.malePreset ? MALE_SKIN : DEFAULT_SKIN;
      this.change(defaults[this.selected[0]]);
    } else if (this.tab === 1) {
      const defaults = this.malePreset ? MALE_FACE : DEFAULT_FACE;
      this.change(defaults[this.selected[1]]);
    } else if (this.tab === 13 && this.chromaMode.length > 0 && this.selected[13] > 0) {
      if (this.selected[13] === 3) { this.chromaSmoothness = 0.10; }
      else if (this.selected[13] === 4) { this.chromaSpill = 0.35; }
      else { this.chromaSimilarity = 0.40; }
    } else {
      this.select(0);
    }
  }

  applyGenderPreset(male: boolean): void {
    this.malePreset = male;
    this.blushStrength = 0.50;
    this.eyebrowStrength = 0.58;
    this.eyeMakeupStrength = 0.75;
    this.stickerId = '';
    this.stickerPath = '';
    this.avatarId = '';
    this.avatarPath = '';
    this.avatarMode = AvatarMode.HEAD_OVERLAY;
    this.anchorHud = false;
    this.lowLightStrength = 1.0;
    this.backgroundBlur = 0.70;
    this.studioStrength = 1.0;
    this.chromaMode = '';
    this.chromaSimilarity = 0.40;
    this.chromaSmoothness = 0.10;
    this.chromaSpill = 0.35;
    if (male) {
      this.skin = MALE_SKIN.slice();
      this.face = MALE_FACE.slice();
      this.makeup = ''; this.filter = ''; this.coupled = false;
      this.makeupStrength = 0.6; this.filterStrength = 0.0;
      this.selected = [this.selected[0], this.selected[1], 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
      this.lipstickLevels = [0.6, 0.26, 0.6, 0.6, 0.6, 0.6];
    } else {
      this.useAndroidDefaults();
    }
  }

  reset(): void { this.applyGenderPreset(this.malePreset); }

  private useAndroidDefaults(): void {
    this.malePreset = false;
    this.skin = DEFAULT_SKIN.slice();
    this.face = DEFAULT_FACE.slice();
    this.makeup = ''; this.filter = ''; this.coupled = false;
    this.makeupStrength = 0.6; this.filterStrength = 0.6;
    this.selected = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
    this.lipstickLevels = [0.6, 0.6, 0.6, 0.6, 0.6, 0.6];
    this.blushStrength = 0.50;
    this.eyebrowStrength = 0.58;
    this.eyeMakeupStrength = 0.75;
    this.stickerId = '';
    this.stickerPath = '';
    this.avatarId = '';
    this.avatarPath = '';
    this.avatarMode = AvatarMode.HEAD_OVERLAY;
    this.anchorHud = false;
    this.lowLightStrength = 1.0;
    this.backgroundBlur = 0.70;
    this.studioStrength = 1.0;
    this.chromaMode = '';
    this.chromaSimilarity = 0.40;
    this.chromaSmoothness = 0.10;
    this.chromaSpill = 0.35;
    if (this.makeups.length > 1) {
      const tab = this.tab;
      this.tab = 2;
      this.select(1);
      this.tab = tab;
    }
  }

  invalidateApplied(): void {
    this.appliedStickerPath = '';
    this.appliedHandBundlePath = '';
    this.appliedBlendshapeModelPath = '';
    this.appliedAvatarPath = '';
    this.appliedAvatarMode = AvatarMode.OFF;
    this.appliedBgKey = '';
    this.appliedBgBlur = -1;
  }

  applyActiveTab(engine: SnapBeautyEngine): void {
    switch (this.tab) {
      case 0: {
        const s = new SkinParams();
        s.smoothing = this.skin[0] * 6; s.brightening = this.skin[1]; s.rosiness = this.skin[2];
        s.aegyoSal = this.skin[3]; s.sharpness = this.skin[4]; s.texture = this.skin[5];
        s.blemishRemoval = this.skin[6]; s.eyeBrightening = this.skin[7]; s.teethWhitening = this.skin[8];
        s.undereyeBags = this.skin[9]; s.smileLines = this.skin[10]; s.faceContour = this.skin[11];
        engine.skin = s;
        return;
      }
      case 1: {
        const f = new FaceParams();
        f.faceSlimming = this.face[0]; f.faceVTaper = this.face[1]; f.faceNarrowing = this.face[2];
        f.faceShortening = this.face[3]; f.faceShrinking = this.face[4]; f.cheekboneWidth = this.face[5];
        f.jawWidth = this.face[6]; f.eyeScale = this.face[7]; f.eyeRoundness = this.face[8];
        f.chinLength = this.face[9]; f.foreheadHeight = this.face[10]; f.noseWidth = this.face[11];
        f.mouthSize = this.face[12]; f.lipFullness = this.face[13]; f.eyePosition = this.face[14];
        f.eyeCornerOpening = this.face[15]; f.eyelidFold = this.face[16]; f.eyeDistance = this.face[17];
        f.eyeTilt = this.face[18]; f.noseLength = this.face[19]; f.philtrumLength = this.face[20];
        f.mouthCorners = this.face[21]; f.browPosition = this.face[22]; f.browDistance = this.face[23];
        f.browThickness = this.face[24];
        engine.face = f;
        return;
      }
      case 2:
        engine.setMakeup(this.makeup.length === 0 || this.makeupStrength <= 0 ? '' : this.makeup, this.makeupStrength);
        if (this.coupled) { engine.setFilter(this.filter, this.filterStrength); }
        return;
      case 3:
        engine.setFilter(this.filter, this.filterStrength);
        return;
      case 4: {
        const lip = this.selected[4];
        engine.setLipstick(lip > 0 ? LIP_COLORS[lip] : null, lip > 0 ? this.lipstickLevels[lip] : 0);
        return;
      }
      case 5: {
        const blushKey = BLUSHES[this.selected[5]]?.id || '';
        engine.setBlush(blushKey.length > 0 ? blushKey : null, blushKey.length > 0 ? this.blushStrength : 0);
        return;
      }
      case 6: {
        const browKey = EYEBROWS[this.selected[6]]?.id || '';
        engine.setEyebrow(browKey.length > 0 ? browKey : null, browKey.length > 0 ? this.eyebrowStrength : 0);
        return;
      }
      case 7: {
        const eyeKey = EYE_MAKEUPS[this.selected[7]]?.id || '';
        if (eyeKey.length === 0 || this.eyeMakeupStrength <= 0) {
          engine.eyeMakeup = EyeMakeupParams.off();
        } else if (eyeKey.startsWith('lens:')) {
          engine.eyeMakeup = EyeMakeupParams.contactLensOnly(eyeKey.substring(5), this.eyeMakeupStrength);
        } else {
          const em = new EyeMakeupParams();
          em.id = eyeKey;
          em.strength = this.eyeMakeupStrength;
          engine.eyeMakeup = em;
        }
        return;
      }
      case 10: {
        const llKey = LOW_LIGHTS[this.selected[10]]?.id || '';
        if (llKey === 'auto') {
          const ll = LowLightParams.auto(); ll.strength *= this.lowLightStrength; engine.lowLightEnhance = ll;
        } else if (llKey === 'night') {
          const ll = LowLightParams.night(); ll.strength *= this.lowLightStrength; engine.lowLightEnhance = ll;
        } else if (llKey === 'backlit') {
          const ll = LowLightParams.backlit(); ll.strength *= this.lowLightStrength; engine.lowLightEnhance = ll;
        } else {
          engine.lowLightEnhance = LowLightParams.off();
        }
        return;
      }
      case 11: {
        const bgKey = BACKGROUNDS[this.selected[11]]?.id || '';
        if (bgKey === 'blur' && (this.appliedBgKey !== 'blur' || Math.abs(this.appliedBgBlur - this.backgroundBlur) > 0.001)) {
          engine.setVirtualBackgroundBlur(this.backgroundBlur);
          this.appliedBgKey = 'blur';
          this.appliedBgBlur = this.backgroundBlur;
        }
        return;
      }
      case 12: {
        const slKey = STUDIO_LIGHTS[this.selected[12]]?.id || '';
        if (slKey === 'studio_key' || slKey === 'cinematic_cool' || slKey === 'color_pop') {
          const sl = slKey === 'studio_key' ? StudioLightingParams.studioKey()
            : slKey === 'cinematic_cool' ? StudioLightingParams.cinematicCool()
            : StudioLightingParams.colorPop();
          sl.bgDim *= this.studioStrength;
          sl.bgDesaturate *= this.studioStrength;
          sl.bgWarmth *= this.studioStrength;
          sl.fgLift *= this.studioStrength;
          sl.rimLight *= this.studioStrength;
          engine.studioLighting = sl;
        } else {
          engine.studioLighting = StudioLightingParams.off();
        }
        return;
      }
      case 13: {
        if (this.chromaMode === 'green' || this.chromaMode === 'blue') {
          const ck = this.chromaMode === 'blue' ? ChromaKeyParams.blueScreen() : ChromaKeyParams.greenScreen();
          ck.similarity = this.chromaSimilarity;
          ck.smoothness = this.chromaSmoothness;
          ck.spill = this.chromaSpill;
          engine.chromaKey = ck;
        } else {
          engine.chromaKey = ChromaKeyParams.off();
        }
        return;
      }
      default:
        this.apply(engine);
    }
  }

  apply(engine: SnapBeautyEngine): void {
    const s = new SkinParams();
    s.smoothing = this.skin[0] * 6; s.brightening = this.skin[1]; s.rosiness = this.skin[2];
    s.aegyoSal = this.skin[3]; s.sharpness = this.skin[4]; s.texture = this.skin[5];
    s.blemishRemoval = this.skin[6]; s.eyeBrightening = this.skin[7]; s.teethWhitening = this.skin[8];
    s.undereyeBags = this.skin[9]; s.smileLines = this.skin[10]; s.faceContour = this.skin[11];
    const f = new FaceParams();
    f.faceSlimming = this.face[0]; f.faceVTaper = this.face[1]; f.faceNarrowing = this.face[2];
    f.faceShortening = this.face[3]; f.faceShrinking = this.face[4]; f.cheekboneWidth = this.face[5];
    f.jawWidth = this.face[6]; f.eyeScale = this.face[7]; f.eyeRoundness = this.face[8];
    f.chinLength = this.face[9]; f.foreheadHeight = this.face[10]; f.noseWidth = this.face[11];
    f.mouthSize = this.face[12]; f.lipFullness = this.face[13]; f.eyePosition = this.face[14];
    f.eyeCornerOpening = this.face[15]; f.eyelidFold = this.face[16]; f.eyeDistance = this.face[17];
    f.eyeTilt = this.face[18]; f.noseLength = this.face[19]; f.philtrumLength = this.face[20];
    f.mouthCorners = this.face[21]; f.browPosition = this.face[22]; f.browDistance = this.face[23];
    f.browThickness = this.face[24];
    engine.skin = s; engine.face = f;
    engine.maxFaces = this.maxFaces;
    engine.frameBudgetMs = this.frameBudgetMs;
    engine.setMakeup(this.makeup.length === 0 || this.makeupStrength <= 0 ? '' : this.makeup, this.makeupStrength);
    engine.setFilter(this.filter, this.filterStrength);
    const lip = this.selected[4];
    engine.setLipstick(lip > 0 ? LIP_COLORS[lip] : null, lip > 0 ? this.lipstickLevels[lip] : 0);

    const blushKey = BLUSHES[this.selected[5]]?.id || '';
    engine.setBlush(blushKey.length > 0 ? blushKey : null, blushKey.length > 0 ? this.blushStrength : 0);
    const browKey = EYEBROWS[this.selected[6]]?.id || '';
    engine.setEyebrow(browKey.length > 0 ? browKey : null, browKey.length > 0 ? this.eyebrowStrength : 0);

    const eyeKey = EYE_MAKEUPS[this.selected[7]]?.id || '';
    if (eyeKey.length === 0 || this.eyeMakeupStrength <= 0) {
      engine.eyeMakeup = EyeMakeupParams.off();
    } else if (eyeKey.startsWith('lens:')) {
      engine.eyeMakeup = EyeMakeupParams.contactLensOnly(eyeKey.substring(5), this.eyeMakeupStrength);
    } else {
      const em = new EyeMakeupParams();
      em.id = eyeKey;
      em.strength = this.eyeMakeupStrength;
      engine.eyeMakeup = em;
    }

    if (this.handBundlePath.length > 0 && this.handBundlePath !== this.appliedHandBundlePath) {
      engine.setHandBundle(this.handBundlePath);
      this.appliedHandBundlePath = this.handBundlePath;
    }
    if (this.stickerPath !== this.appliedStickerPath) {
      if (this.stickerPath.length > 0) { engine.setSticker(this.stickerPath); }
      else { engine.clearSticker(); }
      this.appliedStickerPath = this.stickerPath;
    }

    if (this.blendshapeModelPath.length > 0 && this.blendshapeModelPath !== this.appliedBlendshapeModelPath) {
      engine.setBlendshapeModelPath(this.blendshapeModelPath);
      this.appliedBlendshapeModelPath = this.blendshapeModelPath;
    }
    const desiredAvatarPath = this.avatarId.length > 0 && this.avatarId !== 'hud_only' ? this.avatarPath : '';
    const desiredAvatarMode = desiredAvatarPath.length > 0 ? this.avatarMode : AvatarMode.OFF;
    if (desiredAvatarPath !== this.appliedAvatarPath || desiredAvatarMode !== this.appliedAvatarMode) {
      if (desiredAvatarPath.length > 0 && desiredAvatarMode !== AvatarMode.OFF) {
        engine.setAvatarAsset(desiredAvatarPath, desiredAvatarMode);
      } else {
        engine.clearAvatar();
      }
      this.appliedAvatarPath = desiredAvatarPath;
      this.appliedAvatarMode = desiredAvatarMode;
    }

    const llKey = LOW_LIGHTS[this.selected[10]]?.id || '';
    if (llKey === 'auto') {
      const ll = LowLightParams.auto(); ll.strength *= this.lowLightStrength; engine.lowLightEnhance = ll;
    } else if (llKey === 'night') {
      const ll = LowLightParams.night(); ll.strength *= this.lowLightStrength; engine.lowLightEnhance = ll;
    } else if (llKey === 'backlit') {
      const ll = LowLightParams.backlit(); ll.strength *= this.lowLightStrength; engine.lowLightEnhance = ll;
    } else {
      engine.lowLightEnhance = LowLightParams.off();
    }

    const bgKey = BACKGROUNDS[this.selected[11]]?.id || '';
    if (bgKey === 'blur') {
      if (this.appliedBgKey !== 'blur' || Math.abs(this.appliedBgBlur - this.backgroundBlur) > 0.001) {
        engine.setVirtualBackgroundBlur(this.backgroundBlur);
        this.appliedBgKey = 'blur';
        this.appliedBgBlur = this.backgroundBlur;
      }
    } else if (bgKey === 'office' || bgKey === 'studio' || bgKey === 'lounge') {
      if (this.backgroundImage !== null && this.backgroundImageKey === bgKey && this.appliedBgKey !== bgKey) {
        engine.setVirtualBackgroundImage(this.backgroundImage.rgba, this.backgroundImage.width, this.backgroundImage.height);
        this.appliedBgKey = bgKey;
        this.appliedBgBlur = -1;
      }
    } else {
      if (this.appliedBgKey !== '') {
        engine.clearVirtualBackground();
        this.appliedBgKey = '';
        this.appliedBgBlur = -1;
      }
    }

    const slKey = STUDIO_LIGHTS[this.selected[12]]?.id || '';
    if (slKey === 'studio_key' || slKey === 'cinematic_cool' || slKey === 'color_pop') {
      const sl = slKey === 'studio_key' ? StudioLightingParams.studioKey()
        : slKey === 'cinematic_cool' ? StudioLightingParams.cinematicCool()
        : StudioLightingParams.colorPop();
      sl.bgDim *= this.studioStrength;
      sl.bgDesaturate *= this.studioStrength;
      sl.bgWarmth *= this.studioStrength;
      sl.fgLift *= this.studioStrength;
      sl.rimLight *= this.studioStrength;
      engine.studioLighting = sl;
    } else {
      engine.studioLighting = StudioLightingParams.off();
    }

    if (this.chromaMode === 'green' || this.chromaMode === 'blue') {
      const ck = this.chromaMode === 'blue' ? ChromaKeyParams.blueScreen() : ChromaKeyParams.greenScreen();
      ck.similarity = this.chromaSimilarity;
      ck.smoothness = this.chromaSmoothness;
      ck.spill = this.chromaSpill;
      engine.chromaKey = ck;
    } else {
      engine.chromaKey = ChromaKeyParams.off();
    }
  }

  save(): void {
    const snapshot: SavedSettings = { schema: SETTINGS_SCHEMA, skin: this.skin, face: this.face, filter: this.filter,
      filterStrength: this.filterStrength, makeup: this.makeup, makeupStrength: this.makeupStrength,
      coupled: this.coupled, front: this.front, tab: this.tab, selected: this.selected };
    this.store?.putSync('settings', JSON.stringify(snapshot));
    this.store?.flush().catch(() => {});
  }
}
