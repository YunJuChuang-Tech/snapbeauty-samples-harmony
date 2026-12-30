import common from '@ohos.app.ability.common';
import fs from '@ohos.file.fs';
import promptAction from '@ohos.promptAction';
import photoAccessHelper from '@ohos.file.photoAccessHelper';
import { image } from '@kit.ImageKit';
import { SnapBeautyEngine, FaceAnchor, HandAnchor, AvatarMode, FaceBlendshape } from '@snapbeauty/core';
import { installDemoAssets } from '../model/MakeupAssets';
import { CameraPreview } from '../model/CameraPreview';
import { BACKGROUNDS, EffectOption, EffectSettings, TABS } from '../model/EffectSettings';
import { gestureLabel, StickerAssetManager } from '../model/StickerAssets';
import { AvatarAssetManager } from '../model/AvatarAssets';
import { demoAnalytics, DEMO_ANALYTICS_PRIVACY_NOTICE } from '../model/DemoAnalytics';

interface FilterCatalog { inputScale: Record<string, number>; }
interface HostFilter { id: string; file: string; width: number; height: number; }
interface HostFilterIndex { schema: number; filters: HostFilter[]; }

@Entry
@Component
struct Index {
  @StorageLink('sampleForeground') @Watch('foregroundChanged') foreground: boolean = true;
  @StorageProp('safeTopPx') safeTopPx: number = 0;
  @StorageProp('safeBottomPx') safeBottomPx: number = 0;
  @State message: string = '正在校验美颜资源…';
  @State ready: boolean = false;
  @State tab: number = 0;
  @State options: EffectOption[] = [];
  @State selected: number = 0;
  @State strength: number = 0.35;
  @State bidirectional: boolean = false;
  @State panel: boolean = true;
  @State malePreset: boolean = false;
  @State original: boolean = false;
  @State capturing: boolean = false;
  @State shutterFlash: boolean = false;
  @State anchorHud: boolean = false;
  @State pendingId: string = '';
  @State pendingTitle: string = '';
  @State sliderTitle: string = '';
  @State sliderEnabled: boolean = false;
  @State downloadTick: number = 0;
  @State showFaceSettings: boolean = false;
  @State showAbout: boolean = false;
  @State analyticsEnabled: boolean = true;
  @State maxFaces: number = 2;
  @State frameBudgetMs: number = 1000 / 30;
  @State avatarModeHead: boolean = false;
  private controller: XComponentController = new XComponentController();
  private engine: SnapBeautyEngine = new SnapBeautyEngine();
  private settings: EffectSettings = new EffectSettings();
  private stickerAssets: StickerAssetManager = new StickerAssetManager();
  private avatarAssets: AvatarAssetManager = new AvatarAssetManager();
  private camera: CameraPreview | undefined;
  private hostContext: common.UIAbilityContext | undefined;
  private root: string = '';
  private surface: string = '';
  private visible: boolean = false;
  private disposed: boolean = false;
  private statusTimer: number = -1;
  private faceHudText: string = '';
  private handHudText: string = '';
  private avatarHudText: string = '';
  private anchorListenersBound: boolean = false;
  private blendshapeListenerBound: boolean = false;
  private lastProgressBucket: number = -1;

  aboutToAppear(): void {
    const context = getContext(this) as common.UIAbilityContext;
    this.hostContext = context;
    this.analyticsEnabled = demoAnalytics.isEnabled();
    this.camera = new CameraPreview(context, this.engine, (message: string) => { if (!this.disposed) { this.message = message; } });
    Promise.all([installDemoAssets(context), this.stickerAssets.initialize(context), this.avatarAssets.initialize(context)]).then((results) => {
      if (this.disposed) { return; }
      const assets = results[0];
      this.root = assets.root;
      const lutsJsonPath = `${assets.root}/snapbeauty/luts/luts.json`;
      const coreBundlePath = `${assets.root}/snapbeauty/snapbeauty_core.bundle`;
      let sdkFilterIds: string[];
      if (fs.accessSync(lutsJsonPath)) {
        const filters = JSON.parse(fs.readTextSync(lutsJsonPath)) as FilterCatalog;
        sdkFilterIds = Object.keys(filters.inputScale);
      } else if (fs.accessSync(coreBundlePath)) {
        sdkFilterIds = [
          'bright1', 'bright2', 'bright4',
          'cool1', 'cool4', 'cool11',
          'fresh2', 'fresh3',
          'muted1', 'natural1',
          'peach1', 'peach5',
          'rose1', 'rose2', 'rose7', 'rose8',
          'stylized5',
        ];
      } else {
        throw new Error('缺少内置滤镜资源');
      }
      const hostFilters = JSON.parse(fs.readTextSync(`${assets.root}/host-filters/index.json`)) as HostFilterIndex;
      for (const f of hostFilters.filters) {
        const file = fs.openSync(`${assets.root}/${f.file}`, fs.OpenMode.READ_ONLY);
        try {
          const rgba = new ArrayBuffer(f.width * f.height * 4);
          if (fs.readSync(file.fd, rgba) !== rgba.byteLength) { throw new Error(`滤镜资源不完整: ${f.id}`); }
          this.engine.registerFilter(f.id, rgba, f.width, f.height);
        } finally { fs.closeSync(file); }
      }
      this.settings.initialize(context, assets.catalog,
        sdkFilterIds.concat(hostFilters.filters.map((f: HostFilter) => f.id)).sort(),
        this.stickerAssets.specs(), this.avatarAssets.specs());
      const cachedHand = this.stickerAssets.cachedHandBundlePath();
      if (cachedHand !== null) { this.settings.handBundlePath = cachedHand; }
      const cachedBs = this.avatarAssets.cachedModelPath();
      if (cachedBs !== null) { this.settings.blendshapeModelPath = cachedBs; }
      this.settings.apply(this.engine);
      this.ready = true;
      this.refresh();
      this.requestCamera();
      this.startStatusTimer();
      this.stickerAssets.refreshManifest(false, (specs) => {
        if (this.disposed) { return; }
        this.settings.updateStickerSpecs(specs);
        this.refresh(true);
      });
      this.avatarAssets.refreshManifest(false, (specs) => {
        if (this.disposed) { return; }
        this.settings.updateAvatarSpecs(specs);
        this.refresh(true);
      });
    }).catch((error: Error) => { this.message = `资源初始化失败：${error.message}`; });
  }
  onPageShow(): void { this.visible = true; this.requestCamera(); this.startStatusTimer(); }
  onPageHide(): void { this.visible = false; this.clearOriginal(); this.stopStatusTimer(); this.requestCamera(); this.settings.save(); }
  aboutToDisappear(): void {
    this.disposed = true; this.visible = false; this.clearOriginal(); this.stopStatusTimer();
    this.engine.setFaceAnchorListener(null);
    this.engine.setHandAnchorListener(null);
    this.engine.setFaceBlendshapeListener(null);
    this.requestCamera(); this.settings.save();
  }
  private startStatusTimer(): void {
    if (this.statusTimer !== -1 || !this.ready || this.disposed) { return; }
    this.statusTimer = setInterval(() => {
      if (!this.visible || !this.ready || this.disposed) { return; }
      try {
        const prefixParts: string[] = [];
        if (this.settings.avatarId.length > 0 && this.avatarHudText.length > 0) { prefixParts.push(this.avatarHudText); }
        if (this.settings.anchorHud && this.faceHudText.length > 0) { prefixParts.push(this.faceHudText); }
        if (this.settings.anchorHud && this.handHudText.length > 0) { prefixParts.push(this.handHudText); }
        const prefix = prefixParts.length > 0 ? `${prefixParts.join(' · ')} · ` : '';
        const faces = this.engine.faceDetected ? `人脸 ${this.engine.faceCount}/${this.settings.maxFaces}` : '将面部放入画面';
        const cost = Math.round(this.engine.lastCostMs);
        if (this.engine.lastCostMs > 0) {
          demoAnalytics.recordStatusSample(this.engine.lastCostMs, this.countActiveModules());
        }
        const nextMsg = `${prefix}${faces} · ${cost} ms`;
        if (nextMsg !== this.message) { this.message = nextMsg; }
      } catch (_) {}
    }, 450);
  }
  private stopStatusTimer(): void {
    if (this.statusTimer !== -1) { clearInterval(this.statusTimer); this.statusTimer = -1; }
  }
  private foregroundChanged(): void { if (!this.foreground) { this.clearOriginal(); } this.requestCamera(); }
  private requestCamera(): void {
    this.settings.invalidateApplied();
    this.camera?.request(this.visible && this.foreground && this.ready && !this.disposed,
      this.settings.front, this.surface, this.root);
  }
  private clearOriginal(): void { this.original = false; this.engine.setShowOriginal(false); }
  private async captureAndSavePhoto(): Promise<void> {
    if (this.capturing || !this.ready || !this.hostContext) { return; }
    this.capturing = true;
    try {
      const frame = this.engine.captureFrame();
      if (frame === null || frame.width <= 0 || frame.height <= 0 || frame.data.byteLength === 0) {
        promptAction.showToast({ message: '画面尚未就绪，请稍后再试' });
        return;
      }
      this.shutterFlash = true;
      setTimeout(() => { this.shutterFlash = false; }, 120);
      const pixelMap = await image.createPixelMap(frame.data, {
        editable: false,
        srcPixelFormat: image.PixelMapFormat.RGBA_8888,
        pixelFormat: image.PixelMapFormat.RGBA_8888,
        size: { width: frame.width, height: frame.height }
      });
      const packer = image.createImagePacker();
      let file: fs.File | undefined;
      try {
        const helper = photoAccessHelper.getPhotoAccessHelper(this.hostContext);
        const uri = await helper.createAsset(photoAccessHelper.PhotoType.IMAGE, 'jpg');
        file = fs.openSync(uri, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE);
        await packer.packToFile(pixelMap, file.fd, { format: 'image/jpeg', quality: 95 });
        promptAction.showToast({ message: '照片已保存到相册' });
      } finally {
        if (file !== undefined) {
          try { fs.closeSync(file); } catch (_) {}
        }
        try { await packer.release(); } catch (_) {}
        try { await pixelMap.release(); } catch (_) {}
      }
    } catch (error) {
      const msg = (error as Error)?.message || '保存失败';
      promptAction.showToast({ message: `拍照保存失败：${msg}` });
    } finally {
      this.capturing = false;
    }
  }
  private syncAnchorListeners(): void {
    if (!this.settings.anchorHud) {
      if (!this.anchorListenersBound) { return; }
      this.anchorListenersBound = false;
      this.faceHudText = '';
      this.handHudText = '';
      this.engine.setFaceAnchorListener(null);
      this.engine.setHandAnchorListener(null);
      return;
    }
    if (this.anchorListenersBound) { return; }
    this.anchorListenersBound = true;
    this.engine.setFaceAnchorListener((anchors: FaceAnchor[]) => {
      if (anchors.length === 0) { this.faceHudText = '无脸'; return; }
      const f = anchors[0];
      const flags: string[] = [];
      if (f.mouthOpen) { flags.push('张嘴'); }
      if (f.eyeBlink) { flags.push('眨眼'); }
      if (f.headNod) { flags.push('点头'); }
      this.faceHudText = `Y${Math.round(f.yaw)}°P${Math.round(f.pitch)}° ${flags.length > 0 ? flags.join('/') : '常态'}`;
    });
    this.engine.setHandAnchorListener((hands: HandAnchor[]) => {
      if (hands.length === 0) { this.handHudText = '无手'; return; }
      const h = hands[0];
      const name = gestureLabel(h.gesture);
      this.handHudText = name.length > 0 ? `${name} ${Math.round(h.gestureConfidence * 100)}%` : `手×${hands.length}`;
    });
  }
  private syncBlendshapeListener(): void {
    const active = this.settings.avatarId.length > 0;
    if (!active) {
      if (!this.blendshapeListenerBound) { return; }
      this.blendshapeListenerBound = false;
      this.avatarHudText = '';
      this.engine.setFaceBlendshapeListener(null);
      return;
    }
    if (this.blendshapeListenerBound) { return; }
    this.blendshapeListenerBound = true;
    this.engine.setFaceBlendshapeListener((list: FaceBlendshape[]) => {
      if (list.length === 0) { this.avatarHudText = '3D:无脸'; return; }
      const f = list[0];
      const jaw = Math.round(f.weight('jawOpen') * 100);
      const blink = Math.round(Math.max(f.weight('eyeBlinkLeft'), f.weight('eyeBlinkRight')) * 100);
      const smile = Math.round(Math.max(f.weight('mouthSmileLeft'), f.weight('mouthSmileRight')) * 100);
      this.avatarHudText = `Y${Math.round(f.yaw)}°P${Math.round(f.pitch)}°R${Math.round(f.roll)}° 嘴${jaw} 眨${blink} 笑${smile}`;
    });
  }
  private refresh(bumpDownload: boolean = false): void {
    this.tab = this.settings.tab;
    this.options = this.settings.options();
    this.selected = this.settings.selected[this.tab];
    this.strength = this.settings.strength();
    this.bidirectional = this.options[this.selected]?.neutral === 0.5;
    this.malePreset = this.settings.malePreset;
    this.anchorHud = this.settings.anchorHud;
    this.maxFaces = this.settings.maxFaces;
    this.frameBudgetMs = this.settings.frameBudgetMs;
    this.avatarModeHead = this.settings.avatarMode === AvatarMode.HEAD_OVERLAY;
    this.updatePendingTitle();
    this.sliderTitle = this.settings.sliderTitle(this.pendingTitle);
    this.sliderEnabled = this.settings.sliderEnabled();
    if (bumpDownload) { this.downloadTick++; }
  }
  private chipKey(item: EffectOption): string {
    if (this.tab === 14) {
      const tick = this.downloadTick;
      if (item.id.length === 0) { return '14_none'; }
      const pct = this.avatarAssets.downloadProgress(item.id);
      if (pct !== null) { return `14_${item.id}_dl_${pct}_${tick}`; }
      return this.avatarAssets.isDownloaded(item.id) ? `14_${item.id}_ready` : `14_${item.id}_need`;
    }
    if (this.tab !== 8 && this.tab !== 9) { return `${this.tab}_${item.id}`; }
    // Read downloadTick so ArkUI diffs only tabs 8/9 when a download state changes.
    const tick = this.downloadTick;
    if (item.id.length === 0) { return `${this.tab}_none`; }
    if (item.id === 'anchor_hud') {
      if (this.tab === 9) {
        const hp = this.stickerAssets.handBundleProgress();
        if (hp !== null) { return `${this.tab}_hud_dl_${hp}_${tick}`; }
        return this.stickerAssets.isHandBundleReady() ? `${this.tab}_hud_ready` : `${this.tab}_hud_need`;
      }
      return `${this.tab}_hud`;
    }
    const pct = this.stickerAssets.downloadProgress(item.id);
    if (pct !== null) { return `${this.tab}_${item.id}_dl_${pct}_${tick}`; }
    return this.stickerAssets.isDownloaded(item.id)
      ? `${this.tab}_${item.id}_ready`
      : `${this.tab}_${item.id}_need`;
  }
  private updatePendingTitle(): void {
    if (this.pendingId.length === 0) { this.pendingTitle = ''; return; }
    const opt = this.options.find((item: EffectOption) => item.id === this.pendingId);
    if (!opt) { this.pendingTitle = ''; return; }
    const pct = this.tab === 14
      ? this.avatarAssets.downloadProgress(this.pendingId)
      : (this.pendingId === 'anchor_hud'
        ? this.stickerAssets.handBundleProgress()
        : this.stickerAssets.downloadProgress(this.pendingId));
    this.pendingTitle = pct !== null ? `下载 ${opt.label} ${pct}%` : '';
  }
  private update(): void {
    const cachedHand = this.stickerAssets.cachedHandBundlePath();
    if (cachedHand !== null) { this.settings.handBundlePath = cachedHand; }
    const cachedBs = this.avatarAssets.cachedModelPath();
    if (cachedBs !== null) { this.settings.blendshapeModelPath = cachedBs; }
    this.settings.apply(this.engine);
    this.syncAnchorListeners();
    this.syncBlendshapeListener();
    this.settings.save();
    this.refresh();
  }
  private valueLabel(): string {
    if (!this.sliderEnabled) { return '—'; }
    const value = Math.round(this.strength * 100 - (this.bidirectional ? 50 : 0));
    return `${this.bidirectional && value > 0 ? '+' : ''}${value}`;
  }
  private chipText(item: EffectOption): string {
    if (this.tab === 14) {
      if (item.id.length === 0) { return item.label; }
      const pct = this.avatarAssets.downloadProgress(item.id);
      if (pct !== null) { return `${item.label} ${pct}%`; }
      if (!this.avatarAssets.isDownloaded(item.id)) { return `${item.label} ↓`; }
      return item.label;
    }
    if (this.tab !== 8 && this.tab !== 9) { return item.label; }
    if (item.id.length === 0) { return item.label; }
    if (item.id === 'anchor_hud') {
      if (this.tab === 9) {
        const hp = this.stickerAssets.handBundleProgress();
        if (hp !== null) { return `${item.label} ${hp}%`; }
        if (!this.stickerAssets.isHandBundleReady()) { return `${item.label} ↓`; }
      }
      return item.label;
    }
    const pct = this.stickerAssets.downloadProgress(item.id);
    if (pct !== null) { return `${item.label} ${pct}%`; }
    if (!this.stickerAssets.isDownloaded(item.id)) { return `${item.label} ↓`; }
    return item.label;
  }
  private chipPicked(item: EffectOption, index: number): boolean {
    if ((this.tab === 8 || this.tab === 9) && item.id === 'anchor_hud') { return this.anchorHud; }
    return this.selected === index;
  }
  private chipDownloading(item: EffectOption): boolean {
    if (this.tab === 14) {
      if (item.id.length === 0) { return false; }
      return this.avatarAssets.downloadProgress(item.id) !== null;
    }
    if (this.tab !== 8 && this.tab !== 9) { return false; }
    if (item.id === 'anchor_hud') { return this.tab === 9 && this.stickerAssets.handBundleProgress() !== null; }
    if (item.id.length === 0) { return false; }
    return this.stickerAssets.downloadProgress(item.id) !== null;
  }
  private handleOptionClick(item: EffectOption, index: number): void {
    if (this.tab === 14) {
      if (item.id.length === 0) {
        this.pendingId = '';
        this.settings.setActiveAvatar('', '');
        this.update();
        return;
      }
      if (this.avatarAssets.isDownloaded(item.id)) {
        this.pendingId = '';
        const localPath = item.id === 'hud_only' ? '' : (this.avatarAssets.cachedPackPath(item.id) || '');
        this.settings.setActiveAvatar(item.id, localPath);
        demoAnalytics.trackFeatureTry('avatar_3d', item.id);
        this.update();
        return;
      }
      this.pendingId = item.id;
      this.lastProgressBucket = -1;
      this.refresh(true);
      this.avatarAssets.downloadPack(
        item.id,
        (pct: number) => {
          const bucket = Math.floor(pct / 2);
          if (bucket !== this.lastProgressBucket || pct === 0 || pct >= 99) {
            this.lastProgressBucket = bucket;
            this.refresh(true);
          }
        },
        (path: string | null, err: string) => {
          if (path !== null) {
            const mp = this.avatarAssets.cachedModelPath();
            if (mp !== null) { this.settings.blendshapeModelPath = mp; }
            if (this.pendingId === item.id) {
              this.pendingId = '';
              this.settings.setActiveAvatar(item.id, path);
              demoAnalytics.trackFeatureTry('avatar_3d', item.id);
              this.update();
              this.downloadTick++;
              return;
            }
          } else if (this.pendingId === item.id) {
            this.pendingId = '';
            promptAction.showToast({ message: `${item.label} 下载失败：${err}` });
          }
          this.refresh(true);
        }
      );
      return;
    }
    if (this.tab === 8 || this.tab === 9) {
      if (item.id === 'anchor_hud') {
        if (this.tab === 9 && !this.settings.anchorHud && !this.stickerAssets.isHandBundleReady()) {
          this.pendingId = 'anchor_hud';
          this.lastProgressBucket = -1;
          this.refresh(true);
          this.stickerAssets.downloadHandBundleForHud(
            (pct: number) => {
              const bucket = Math.floor(pct / 2);
              if (bucket !== this.lastProgressBucket || pct === 0 || pct >= 99) {
                this.lastProgressBucket = bucket;
                this.refresh(true);
              }
            },
            (path: string | null, err: string) => {
              if (path !== null) {
                this.settings.handBundlePath = path;
                if (this.pendingId === 'anchor_hud') {
                  this.pendingId = '';
                  this.settings.anchorHud = true;
                  this.update();
                  this.downloadTick++;
                  return;
                }
              } else if (this.pendingId === 'anchor_hud') {
                this.pendingId = '';
                promptAction.showToast({ message: `手势模型下载失败：${err}` });
              }
              this.refresh(true);
            }
          );
          return;
        }
        this.settings.anchorHud = !this.settings.anchorHud;
        this.update();
        return;
      }
      if (item.id.length === 0) {
        this.pendingId = '';
        this.settings.setActiveSticker('', '');
        this.update();
        return;
      }
      if (this.stickerAssets.isDownloaded(item.id)) {
        this.pendingId = '';
        const localPath = this.stickerAssets.cachedPackPath(item.id) || '';
        this.settings.setActiveSticker(item.id, localPath);
        demoAnalytics.trackFeatureTry(this.tab === 9 ? 'gesture' : 'sticker', item.id);
        this.update();
        return;
      }
      // On-demand download: do not activate sticker/gesture until download & SHA-256 verification succeed.
      this.pendingId = item.id;
      this.lastProgressBucket = -1;
      this.refresh(true);
      this.stickerAssets.downloadPack(
        item.id,
        (pct: number) => {
          const bucket = Math.floor(pct / 2);
          if (bucket !== this.lastProgressBucket || pct === 0 || pct >= 99) {
            this.lastProgressBucket = bucket;
            this.refresh(true);
          }
        },
        (path: string | null, err: string) => {
          if (path !== null) {
            const hp = this.stickerAssets.cachedHandBundlePath();
            if (hp !== null) { this.settings.handBundlePath = hp; }
            if (this.pendingId === item.id) {
              this.pendingId = '';
              this.settings.setActiveSticker(item.id, path);
              demoAnalytics.trackFeatureTry(this.tab === 9 ? 'gesture' : 'sticker', item.id);
              this.update();
              this.downloadTick++;
              return;
            }
          } else if (this.pendingId === item.id) {
            this.pendingId = '';
            promptAction.showToast({ message: `${item.label} 下载失败：${err}` });
          }
          this.refresh(true);
        }
      );
      return;
    }

    if (this.tab === 11 && index >= 2 && this.hostContext) {
      const bgKey = BACKGROUNDS[index]?.id || '';
      this.settings.select(index);
      demoAnalytics.trackFeatureTry('segmentation', bgKey || `bg_${index}`);
      this.refresh();
      this.stickerAssets.loadBackgroundImage(this.hostContext, bgKey).then((decoded) => {
        if (this.disposed || decoded === null) { return; }
        this.settings.backgroundImage = decoded;
        this.settings.backgroundImageKey = bgKey;
        this.update();
      });
      return;
    }

    if (this.tab === 13 && (index === 1 || index === 2 || (index > 2 && this.settings.chromaMode.length === 0))) {
      this.settings.select(index);
      demoAnalytics.trackFeatureTry('segmentation', item.id || `chroma_${index}`);
      const bgIdx = this.settings.selected[11];
      if (bgIdx >= 2 && this.hostContext) {
        const bgKey = BACKGROUNDS[bgIdx]?.id || 'studio';
        this.stickerAssets.loadBackgroundImage(this.hostContext, bgKey).then((decoded) => {
          if (this.disposed) { return; }
          if (decoded !== null) {
            this.settings.backgroundImage = decoded;
            this.settings.backgroundImageKey = bgKey;
          }
          this.update();
        });
        return;
      }
      this.update();
      return;
    }

    this.settings.select(index);
    this.trackOptionFeature(item, index);
    this.update();
  }

  private trackOptionFeature(item: EffectOption, index: number): void {
    if (this.tab === 2 && item.id.length > 0) { demoAnalytics.trackFeatureTry('makeup', item.id); }
    else if (this.tab === 3 && item.id.length > 0) { demoAnalytics.trackFeatureTry('filter', item.id); }
    else if (this.tab === 4 && item.id.length > 0) { demoAnalytics.trackFeatureTry('makeup', `lipstick_${item.id}`); }
    else if (this.tab === 5 && item.id.length > 0) { demoAnalytics.trackFeatureTry('makeup', `blush_${item.id}`); }
    else if (this.tab === 6 && item.id.length > 0) { demoAnalytics.trackFeatureTry('makeup', `eyebrow_${item.id}`); }
    else if (this.tab === 7 && item.id.length > 0) { demoAnalytics.trackFeatureTry('makeup', item.id); }
    else if (this.tab === 10 && item.id.length > 0) { demoAnalytics.trackFeatureTry('retouch', `lowlight_${item.id}`); }
    else if (this.tab === 11 && index > 0) { demoAnalytics.trackFeatureTry('segmentation', item.id || `bg_${index}`); }
    else if (this.tab === 12 && index > 0) { demoAnalytics.trackFeatureTry('retouch', `studio_${item.id || index}`); }
    else if (this.tab === 13 && index > 0) { demoAnalytics.trackFeatureTry('segmentation', `chroma_${item.id || index}`); }
  }

  private trackSliderFeature(): void {
    const opt = this.options[this.selected];
    const key = opt ? opt.id : 'default';
    if (this.tab === 0) {
      const isRetouch = key === 'blemishRemoval' || key === 'eyeBrightening' || key === 'teethWhitening' ||
        key === 'undereyeBags' || key === 'smileLines' || key === 'faceContour' || key === 'aegyoSal';
      demoAnalytics.trackFeatureTry(isRetouch ? 'retouch' : 'skin_beauty', key);
    } else if (this.tab === 1) {
      demoAnalytics.trackFeatureTry('face_reshape', key);
    } else if (this.tab === 2 || this.tab === 4 || this.tab === 5 || this.tab === 6 || this.tab === 7) {
      demoAnalytics.trackFeatureTry('makeup', key);
    } else if (this.tab === 3) {
      demoAnalytics.trackFeatureTry('filter', key);
    } else if (this.tab === 10 || this.tab === 12) {
      demoAnalytics.trackFeatureTry('retouch', key);
    } else if (this.tab === 11 || this.tab === 13) {
      demoAnalytics.trackFeatureTry('segmentation', key);
    }
  }

  private countActiveModules(): number {
    let count = 2; // skin + face defaults
    if (this.settings.maxFaces > 1) { count += 1; }
    if (this.settings.selected[2] > 0 || this.settings.selected[4] > 0 || this.settings.selected[5] > 0 ||
      this.settings.selected[6] > 0 || this.settings.selected[7] > 0) { count += 1; }
    if (this.settings.selected[3] > 0) { count += 1; }
    if (this.settings.selected[10] > 0 || this.settings.selected[12] > 0) { count += 1; }
    if (this.settings.selected[11] > 0 || this.settings.chromaMode.length > 0) { count += 1; }
    if (this.settings.avatarId.length > 0) { count += 1; }
    return count;
  }

  build() {
    Column() {
      Row({ space: 8 }) {
        Text('✦').fontSize(22).fontColor('#DDFF9A')
        Column({ space: 2 }) {
          Text('SNAPBEAUTY').fontSize(12).fontWeight(FontWeight.Bold).fontColor('#F2F4EC')
          Text('实时美颜  /  相机体验').fontSize(9).fontColor('#A3ADA4')
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        Text('关于·试用').fontSize(10).fontColor('#DDFF9A')
          .padding({ left: 10, right: 10, top: 5, bottom: 5 }).backgroundColor('#802B332D').borderRadius(12)
          .onClick(() => { this.showFaceSettings = false; this.showAbout = !this.showAbout; })
      }.width('100%').padding({ left: 14, right: 14, top: px2vp(this.safeTopPx) + 6, bottom: 6 })
      Stack({ alignContent: Alignment.Bottom }) {
        XComponent({ id: 'camera-preview', type: XComponentType.SURFACE, controller: this.controller })
          .width('100%').height('100%')
          .onLoad(() => { this.surface = this.controller.getXComponentSurfaceId(); this.requestCamera(); })
          .onDestroy(() => { this.surface = ''; this.clearOriginal(); this.requestCamera(); })
          .onClick(() => { this.clearOriginal(); this.showFaceSettings = false; this.showAbout = false; this.panel = !this.panel; })
        if (this.shutterFlash) {
          Column().width('100%').height('100%').backgroundColor('#55FFFFFF').hitTestBehavior(HitTestMode.None)
        }
        Column() {
            Row({ space: 6 }) {
              Text(this.original ? '正在查看原图' : this.message).fontSize(10).fontColor('#F2F4EC').maxLines(1)
                .padding({ left: 10, right: 10, top: 6, bottom: 6 }).backgroundColor('#88101311').borderRadius(14)
              Blank()
              Row({ space: 2 }) {
                Text('女生').fontSize(11).fontWeight(!this.malePreset ? FontWeight.Bold : FontWeight.Normal)
                  .fontColor(!this.malePreset ? '#101311' : '#F2F4EC')
                  .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                  .backgroundColor(!this.malePreset ? '#DDFF9A' : Color.Transparent).borderRadius(12)
                  .onClick(() => { this.pendingId = ''; this.clearOriginal(); this.settings.applyGenderPreset(false); this.update(); })
                Text('男生').fontSize(11).fontWeight(this.malePreset ? FontWeight.Bold : FontWeight.Normal)
                  .fontColor(this.malePreset ? '#101311' : '#F2F4EC')
                  .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                  .backgroundColor(this.malePreset ? '#DDFF9A' : Color.Transparent).borderRadius(12)
                  .onClick(() => { this.pendingId = ''; this.clearOriginal(); this.settings.applyGenderPreset(true); this.update(); })
              }.padding(3).backgroundColor('#99101311').borderRadius(15)
              Button('翻转').fontSize(11).fontColor('#F2F4EC').backgroundColor('#99101311').height(28)
                .padding({ left: 10, right: 10 }).enabled(this.ready)
                .onClick(() => { this.clearOriginal(); this.settings.front = !this.settings.front; this.settings.save(); this.requestCamera(); })
            }.width('100%').padding({ left: 12, right: 12, top: 10 })
            Blank()
            if (this.showAbout) {
              Column({ space: 10 }) {
                Row() {
                  Text('关于与隐私设置').fontSize(13).fontWeight(FontWeight.Bold).fontColor('#F2F4EC')
                  Blank()
                  Text('关闭').fontSize(12).fontColor('#DDFF9A').onClick(() => { this.showAbout = false; })
                }.width('100%')
                Text(DEMO_ANALYTICS_PRIVACY_NOTICE).fontSize(11).fontColor('#A3ADA4').lineHeight(16)
                Row() {
                  Text('允许匿名功能与帧率统计').fontSize(12).fontColor('#F2F4EC')
                  Blank()
                  Toggle({ type: ToggleType.Switch, isOn: this.analyticsEnabled })
                    .selectedColor('#DDFF9A')
                    .onChange((isOn: boolean) => {
                      this.analyticsEnabled = isOn;
                      demoAnalytics.setEnabled(isOn);
                    })
                }.width('100%')
                Row({ space: 8 }) {
                  Text('15 天全功能试用 ↗').fontSize(11).fontColor('#101311').fontWeight(FontWeight.Medium)
                    .padding({ left: 10, right: 10, top: 6, bottom: 6 }).backgroundColor('#DDFF9A').borderRadius(12)
                    .onClick(() => { this.showAbout = false; demoAnalytics.openCta(this.hostContext, 'trial'); })
                  Text('五端接入文档 ↗').fontSize(11).fontColor('#F2F4EC')
                    .padding({ left: 10, right: 10, top: 6, bottom: 6 }).backgroundColor('#7A262D28').borderRadius(12)
                    .onClick(() => { this.showAbout = false; demoAnalytics.openCta(this.hostContext, 'api_docs'); })
                  Text('在线咨询 ↗').fontSize(11).fontColor('#F2F4EC')
                    .padding({ left: 10, right: 10, top: 6, bottom: 6 }).backgroundColor('#7A262D28').borderRadius(12)
                    .onClick(() => { this.showAbout = false; demoAnalytics.openCta(this.hostContext, 'chat'); })
                }.width('100%')
              }.width('92%').padding(14).margin({ bottom: 8 }).backgroundColor('#EB141A15').borderRadius(16)
            }
            if (this.showFaceSettings) {
              Column({ space: 10 }) {
                Row() {
                  Text('人脸设置').fontSize(13).fontWeight(FontWeight.Bold).fontColor('#F2F4EC')
                  Blank()
                  Text('完成').fontSize(12).fontColor('#DDFF9A').onClick(() => { this.showFaceSettings = false; })
                }.width('100%')
                Row({ space: 6 }) {
                  Text('最多人脸').fontSize(11).fontColor('#A3ADA4').width(56)
                  ForEach([1, 2, 3, 4], (n: number) => {
                    Text(`${n} 人`).fontSize(11)
                      .fontColor(this.maxFaces === n ? '#101311' : '#F2F4EC')
                      .backgroundColor(this.maxFaces === n ? '#DDFF9A' : '#7A262D28')
                      .padding({ left: 10, right: 10, top: 5, bottom: 5 }).borderRadius(12)
                      .onClick(() => {
                        this.settings.maxFaces = n;
                        if (n > 1) { demoAnalytics.trackFeatureTry('multi_face', `faces_${n}`); }
                        this.update();
                      })
                  })
                }.width('100%')
                Row({ space: 6 }) {
                  Text('帧预算').fontSize(11).fontColor('#A3ADA4').width(56)
                  ForEach([16.67, 33.33, 66.67, 0], (ms: number) => {
                    Text(ms === 0 ? '不限' : `${ms.toFixed(1)}ms`).fontSize(10)
                      .fontColor(Math.abs(this.frameBudgetMs - ms) < 0.5 ? '#101311' : '#F2F4EC')
                      .backgroundColor(Math.abs(this.frameBudgetMs - ms) < 0.5 ? '#DDFF9A' : '#7A262D28')
                      .padding({ left: 8, right: 8, top: 5, bottom: 5 }).borderRadius(12)
                      .onClick(() => { this.settings.frameBudgetMs = ms; this.update(); })
                  })
                }.width('100%')
              }.width('92%').padding(14).margin({ bottom: 8 }).backgroundColor('#E0141A15').borderRadius(16)
            }
            Row({ space: 8 }) {
              Blank()
              if (this.ready) {
                Text('重试').fontSize(10).fontColor('#DDFF9A')
                  .padding({ left: 10, right: 10, top: 5, bottom: 5 }).backgroundColor('#88101311').borderRadius(14)
                  .onClick(() => { this.clearOriginal(); this.requestCamera(); })
              }
              Button('重置').fontSize(11).fontColor('#F2F4EC').backgroundColor('#99101311').height(28)
                .padding({ left: 10, right: 10 })
                .onClick(() => { this.pendingId = ''; this.clearOriginal(); this.settings.reset(); this.update(); })
              Button(this.original ? '原图' : '按住对比').fontSize(11).fontWeight(FontWeight.Medium)
                .fontColor('#F2F4EC').backgroundColor('#99101311').height(28).padding({ left: 10, right: 10 })
                .onTouch((event: TouchEvent) => {
                  if (event.type === TouchType.Down) { this.original = true; this.engine.setShowOriginal(true); }
                  if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.clearOriginal(); }
                })
              SaveButton({ icon: SaveIconStyle.FULL_FILLED, text: SaveDescription.SAVE_IMAGE, buttonType: ButtonType.Capsule })
                .height(32)
                .iconSize(14)
                .fontSize(11)
                .iconColor('#101311')
                .fontColor('#101311')
                .backgroundColor('#DDFF9A')
                .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                .onClick((_event: ClickEvent, result: SaveButtonOnClickResult) => {
                  if (result === SaveButtonOnClickResult.SUCCESS) {
                    this.captureAndSavePhoto();
                  } else {
                    promptAction.showToast({ message: '未获得相册保存授权，请重试' });
                  }
                })
            }.width('100%').padding({ left: 12, right: 12, bottom: 6 })
            Column() {
              Row({ space: 8 }) {
                Text('━━').fontSize(10).fontColor('#95A496')
                Text(this.panel ? '收起面板  ↓' : '展开效果面板  ↑').fontSize(10).fontColor('#DDFF9A')
              }.width('100%').height(28).justifyContent(FlexAlign.Center).onClick(() => {
                this.clearOriginal(); this.panel = !this.panel;
              }).gesture(PanGesture({ direction: PanDirection.Vertical }).onActionEnd((event: GestureEvent) => {
                if (event.offsetY > 20) { this.clearOriginal(); this.panel = false; }
                if (event.offsetY < -20) { this.panel = true; }
              }))
              if (this.panel && this.ready) {
                Row({ space: 6 }) {
                  Text(this.sliderTitle)
                    .fontSize(11).fontColor('#F2F4EC').maxLines(1)
                  if (this.tab === 14) {
                    Blank().layoutWeight(1)
                    Text('背景替换').fontSize(10)
                      .fontColor(!this.avatarModeHead ? '#101311' : '#F2F4EC')
                      .backgroundColor(!this.avatarModeHead ? '#DDFF9A' : '#7A262D28')
                      .padding({ left: 10, right: 10, top: 4, bottom: 4 }).borderRadius(12)
                      .onClick(() => { this.settings.avatarMode = AvatarMode.REPLACE_BG; this.update(); })
                    Text('AR头套').fontSize(10)
                      .fontColor(this.avatarModeHead ? '#101311' : '#F2F4EC')
                      .backgroundColor(this.avatarModeHead ? '#DDFF9A' : '#7A262D28')
                      .padding({ left: 10, right: 10, top: 4, bottom: 4 }).borderRadius(12)
                      .onClick(() => { this.settings.avatarMode = AvatarMode.HEAD_OVERLAY; this.update(); })
                  } else {
                    Slider({ value: this.strength * 100, min: 0, max: 100, step: 1 })
                      .layoutWeight(1).height(28).selectedColor('#DDFF9A').enabled(this.sliderEnabled)
                      .onChange((value: number, mode: SliderChangeMode) => {
                        const unitVal = value / 100;
                        this.strength = unitVal;
                        this.settings.change(unitVal);
                        this.settings.applyActiveTab(this.engine);
                        if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                          this.trackSliderFeature();
                          this.settings.save();
                        }
                      })
                    Text(this.valueLabel()).fontSize(12).fontColor('#DDFF9A').width(30).textAlign(TextAlign.End)
                    if (this.tab < 2 || (this.tab === 13 && this.sliderEnabled)) {
                      Text('恢复').fontSize(10).fontColor('#A3ADA4').padding({ left: 4, right: 2 })
                        .onClick(() => { this.settings.resetItem(); this.update(); })
                    }
                  }
                }.width('100%').height(32)
                Scroll() {
                  Row({ space: 5 }) {
                    ForEach(this.options, (item: EffectOption, index: number) => {
                      Text(this.chipText(item)).fontSize(11)
                        .fontColor(this.chipPicked(item, index) ? '#101311' : '#F2F4EC')
                        .padding({ left: 11, right: 11, top: 6, bottom: 6 })
                        .backgroundColor(this.chipPicked(item, index) ? '#DDFF9A' : '#7A262D28')
                        .border({ width: this.chipDownloading(item) && !this.chipPicked(item, index) ? 1 : 0, color: '#DDFF9A' })
                        .borderRadius(14)
                        .onClick(() => { this.handleOptionClick(item, index); })
                    }, (item: EffectOption) => this.chipKey(item))
                  }
                }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%').height(36)
                Row({ space: 6 }) {
                  Scroll() {
                    Row({ space: 12 }) {
                      ForEach(TABS, (title: string, index: number) => {
                        Text(title).fontSize(13).fontWeight(this.tab === index ? FontWeight.Bold : FontWeight.Normal)
                          .fontColor(this.tab === index ? '#DDFF9A' : '#A3ADA4').textAlign(TextAlign.Center)
                          .height(34).padding({ left: 4, right: 4 })
                          .onClick(() => {
                            this.settings.tab = index;
                            this.refresh();
                            if (index === 8 || index === 9) {
                              this.stickerAssets.refreshManifest(false, (specs) => {
                                if (this.disposed) { return; }
                                this.settings.updateStickerSpecs(specs);
                                this.refresh(true);
                              });
                            } else if (index === 14) {
                              this.avatarAssets.refreshManifest(false, (specs) => {
                                if (this.disposed) { return; }
                                this.settings.updateAvatarSpecs(specs);
                                this.refresh(true);
                              });
                            }
                          })
                      })
                    }
                  }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).layoutWeight(1)
                  Text('人脸设置').fontSize(10).fontColor('#DDFF9A')
                    .padding({ left: 8, right: 8, top: 5, bottom: 5 }).backgroundColor('#802B332D').borderRadius(12)
                    .onClick(() => { this.showFaceSettings = !this.showFaceSettings; })
                }.width('100%').padding({ bottom: 6 })
              }
            }.width('100%').padding({ left: 14, right: 14, bottom: px2vp(this.safeBottomPx) }).backgroundColor('#A8101411')
              .borderRadius({ topLeft: 20, topRight: 20 })
          }.width('100%').height('100%').hitTestBehavior(HitTestMode.Transparent)
      }.width('100%').layoutWeight(1)
    }.width('100%').height('100%').backgroundColor('#101311')
  }
}
