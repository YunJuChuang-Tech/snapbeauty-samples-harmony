import common from '@ohos.app.ability.common';
import fs from '@ohos.file.fs';
import util from '@ohos.util';
import crypto from '@ohos.security.cryptoFramework';
import { http } from '@kit.NetworkKit';
import { image } from '@kit.ImageKit';

export interface StickerPackSpec {
  id: string;
  name: string;
  category: string;
  isGesture: boolean;
  archiveFormat: string;
  archiveUrl: string;
  archiveSha256: string;
  archiveBytes: number;
}

export interface HandBundleSpec {
  id: string;
  version: string;
  bundleUrl: string;
  bundleSha256: string;
  bundleBytes: number;
}

export interface DecodedBgImage {
  rgba: ArrayBuffer;
  width: number;
  height: number;
}

interface RawPackEntry {
  id?: string;
  name?: string;
  category?: string;
  triggers?: string[];
  archiveFormat?: string;
  archiveUrl?: string;
  archiveSha256?: string;
  archiveBytes?: number;
}

interface RawStickerManifest {
  schema?: number;
  manifestUrl?: string;
  packs?: RawPackEntry[];
}

interface RawHandManifest {
  id?: string;
  version?: string;
  bundleUrl?: string;
  bundleSha256?: string;
  bundleBytes?: number;
}

interface ProgressInfo {
  receiveSize: number;
  totalSize: number;
}

class PendingDownload {
  progress: number = 0;
  progressListeners: Array<(pct: number) => void> = [];
  resultListeners: Array<(path: string | null, err: string) => void> = [];
}

const HAND_TASK_KEY: string = '__hand_bundle__';
const DEFAULT_MANIFEST_URL: string = 'https://downloads.snapbeauty.cn/samples/stickers/v2/manifest.json';
const MANIFEST_REFRESH_MIN_MS: number = 60_000;

export function gestureLabel(gesture: number): string {
  switch (gesture) {
    case 1: return '单手比心';
    case 2: return '双手比心';
    case 3: return '比耶';
    case 4: return '点赞';
    case 5: return 'OK';
    case 6: return '张开手掌';
    case 7: return '握拳';
    case 8: return '食指指点';
    case 9: return '摇滚/爱你';
    case 10: return '666';
    case 11: return '比枪';
    case 12: return '抱拳';
    case 13: return '合十';
    default: return '';
  }
}

export class StickerAssetManager {
  private specsList: StickerPackSpec[] = [];
  private manifestUrl: string = DEFAULT_MANIFEST_URL;
  private lastManifestText: string = '';
  private lastManifestFetchMs: number = 0;
  private manifestFetching: boolean = false;
  private handSpec: HandBundleSpec | undefined;
  private initialized: boolean = false;
  private cacheRoot: string = '';
  private inFlight: Map<string, PendingDownload> = new Map();
  private packDownloadProgress: Map<string, number> = new Map();
  private handHudDownloading: boolean = false;
  private cachedPackPaths: Map<string, string> = new Map();
  private cachedHandPath: string | null = null;
  private bgCache: Map<string, DecodedBgImage> = new Map();

  private manifestCachePath(): string {
    const dir = `${this.cacheRoot}/stickers-manifest-v1`;
    this.ensureDir(dir);
    return `${dir}/manifest.json`;
  }

  private parseManifestText(rawText: string): StickerPackSpec[] | null {
    try {
      const parsed = JSON.parse(rawText) as RawStickerManifest;
      if (parsed.schema !== undefined && parsed.schema !== 1) { return null; }
      const packs = parsed.packs || [];
      if (packs.length === 0) { return null; }
      const list: StickerPackSpec[] = [];
      const seen: Set<string> = new Set();
      for (const p of packs) {
        const id = p.id || '';
        if (id.length === 0 || seen.has(id)) { continue; }
        seen.add(id);
        const cat = p.category || 'face';
        let isGesture = cat === 'gesture';
        if (!isGesture && p.triggers) {
          for (const t of p.triggers) {
            if (t.startsWith('gesture_')) { isGesture = true; break; }
          }
        }
        list.push({
          id: id,
          name: p.name || id,
          category: cat,
          isGesture: isGesture,
          archiveFormat: p.archiveFormat || 'zip',
          archiveUrl: p.archiveUrl || '',
          archiveSha256: p.archiveSha256 || '',
          archiveBytes: p.archiveBytes || 0
        });
      }
      if (list.length === 0) { return null; }
      if (parsed.manifestUrl && parsed.manifestUrl.startsWith('https://')) {
        this.manifestUrl = parsed.manifestUrl;
      }
      return list;
    } catch (_) {
      return null;
    }
  }

  async initialize(context: common.UIAbilityContext): Promise<void> {
    if (this.initialized) { return; }
    this.cacheRoot = context.cacheDir;
    const manager = context.resourceManager;
    const decoder = util.TextDecoder.create('utf-8');
    let loaded = false;
    try {
      const cachePath = this.manifestCachePath();
      if (fs.accessSync(cachePath)) {
        const cachedText = fs.readTextSync(cachePath);
        const parsed = this.parseManifestText(cachedText);
        if (parsed !== null) {
          this.specsList = parsed;
          this.lastManifestText = cachedText;
          loaded = true;
        }
      }
    } catch (_) { /* Fallback to bundled manifest. */ }
    if (!loaded) {
      try {
        const raw = await manager.getRawFileContent('stickers/manifest.json');
        const bundledText = decoder.decodeToString(raw);
        const parsed = this.parseManifestText(bundledText);
        this.specsList = parsed !== null ? parsed : [];
        this.lastManifestText = parsed !== null ? bundledText : '';
      } catch (_) {
        this.specsList = [];
      }
    }
    try {
      const rawHand = await manager.getRawFileContent('hand/manifest.json');
      const hj = JSON.parse(decoder.decodeToString(rawHand)) as RawHandManifest;
      if (hj.bundleUrl && hj.bundleUrl.length > 0) {
        this.handSpec = {
          id: hj.id || 'snapbeauty_hand',
          version: hj.version || '1.0.0',
          bundleUrl: hj.bundleUrl,
          bundleSha256: hj.bundleSha256 || '',
          bundleBytes: hj.bundleBytes || 0
        };
      }
    } catch (_) {
      this.handSpec = undefined;
    }
    this.refreshCacheIndex();
    this.initialized = true;
  }

  refreshManifest(force: boolean = false, onUpdated?: (specs: StickerPackSpec[]) => void): void {
    if (!this.initialized || this.manifestFetching) { return; }
    const now = Date.now();
    if (!force && (now - this.lastManifestFetchMs) < MANIFEST_REFRESH_MIN_MS) { return; }
    this.manifestFetching = true;
    this.lastManifestFetchMs = now;
    const req = http.createHttp();
    req.request(this.manifestUrl, {
      method: http.RequestMethod.GET,
      connectTimeout: 8000,
      readTimeout: 8000,
      expectDataType: http.HttpDataType.STRING,
      header: { 'Cache-Control': 'no-cache' }
    }).then((res: http.HttpResponse) => {
      if (res.responseCode !== 200 || typeof res.result !== 'string') { return; }
      const body = res.result;
      if (body.length === 0 || body.length > 512 * 1024 || body === this.lastManifestText) { return; }
      const parsed = this.parseManifestText(body);
      if (parsed === null) { return; }
      try {
        const target = this.manifestCachePath();
        const tmp = `${target}.tmp`;
        const f = fs.openSync(tmp, fs.OpenMode.CREATE | fs.OpenMode.TRUNC | fs.OpenMode.READ_WRITE);
        try { fs.writeSync(f.fd, body); } finally { fs.closeSync(f); }
        if (fs.accessSync(target)) { fs.unlinkSync(target); }
        fs.renameSync(tmp, target);
      } catch (_) { /* Keep in-memory update even if cache write fails. */ }
      this.lastManifestText = body;
      this.specsList = parsed;
      this.refreshCacheIndex();
      if (onUpdated) { onUpdated(this.specsList); }
    }).catch(() => { /* Keep existing manifest offline. */ }).finally(() => {
      this.manifestFetching = false;
      try { req.destroy(); } catch (_) {}
    });
  }

  private refreshCacheIndex(): void {
    this.cachedPackPaths.clear();
    for (const s of this.specsList) {
      if (s.archiveUrl.length === 0) { continue; }
      const p = this.packTargetPath(s);
      if (this.fileValid(p, s.archiveBytes)) {
        this.cachedPackPaths.set(s.id, p);
      }
    }
    if (this.handSpec) {
      const hp = this.handTargetPath(this.handSpec);
      this.cachedHandPath = this.fileValid(hp, this.handSpec.bundleBytes) ? hp : null;
    } else {
      this.cachedHandPath = null;
    }
  }

  specs(): StickerPackSpec[] { return this.specsList; }

  spec(packId: string): StickerPackSpec | undefined {
    return this.specsList.find((item: StickerPackSpec) => item.id === packId);
  }

  private ensureDir(dir: string): void {
    if (!fs.accessSync(dir)) { fs.mkdirSync(dir, true); }
  }

  private packTargetPath(spec: StickerPackSpec): string {
    const dir = `${this.cacheRoot}/stickers-dl-v1`;
    this.ensureDir(dir);
    const ext = spec.archiveFormat === 'bundle' ? 'bundle' : 'zip';
    const rev = spec.archiveSha256.length >= 12 ? spec.archiveSha256.substring(0, 12) : 'v1';
    return `${dir}/${spec.id}_${rev}.${ext}`;
  }

  private handTargetPath(spec: HandBundleSpec): string {
    const dir = `${this.cacheRoot}/hand-dl-v1`;
    this.ensureDir(dir);
    const rev = spec.bundleSha256.length >= 12 ? spec.bundleSha256.substring(0, 12) : 'v1';
    return `${dir}/${spec.id}_${rev}.bundle`;
  }

  private fileValid(path: string, expectedBytes: number): boolean {
    try {
      if (!fs.accessSync(path)) { return false; }
      const st = fs.statSync(path);
      if (st.size <= 0) { return false; }
      if (expectedBytes > 0 && st.size !== expectedBytes) { return false; }
      return true;
    } catch (_) { return false; }
  }

  cachedPackPath(packId: string): string | null {
    const cached = this.cachedPackPaths.get(packId);
    if (cached !== undefined) { return cached; }
    const spec = this.spec(packId);
    if (!spec || spec.archiveUrl.length === 0) { return null; }
    const path = this.packTargetPath(spec);
    if (this.fileValid(path, spec.archiveBytes)) {
      this.cachedPackPaths.set(packId, path);
      return path;
    }
    return null;
  }

  cachedHandBundlePath(): string | null {
    if (this.cachedHandPath !== null) { return this.cachedHandPath; }
    if (!this.handSpec) { return null; }
    const path = this.handTargetPath(this.handSpec);
    if (this.fileValid(path, this.handSpec.bundleBytes)) {
      this.cachedHandPath = path;
      return path;
    }
    return null;
  }

  isHandBundleReady(): boolean {
    if (!this.handSpec) { return true; }
    return this.cachedHandPath !== null;
  }

  isDownloaded(packId: string): boolean {
    const spec = this.spec(packId);
    if (!spec) { return true; }
    const packReady = spec.archiveUrl.length === 0 || this.cachedPackPaths.has(packId);
    return spec.isGesture ? (packReady && this.isHandBundleReady()) : packReady;
  }

  handBundleProgress(): number | null {
    if (!this.handHudDownloading) { return null; }
    const t = this.inFlight.get(HAND_TASK_KEY);
    return t !== undefined ? t.progress : 0;
  }

  downloadProgress(packId: string): number | null {
    const pct = this.packDownloadProgress.get(packId);
    return pct !== undefined ? pct : null;
  }

  downloadHandBundleForHud(
    onProgress: (pct: number) => void,
    onComplete: (path: string | null, err: string) => void
  ): void {
    this.handHudDownloading = true;
    this.downloadHandBundle(
      (pct: number) => { onProgress(pct); },
      (path: string | null, err: string) => {
        this.handHudDownloading = false;
        if (path !== null) { this.cachedHandPath = path; }
        onComplete(path, err);
      }
    );
  }

  downloadHandBundle(
    onProgress: (pct: number) => void,
    onComplete: (path: string | null, err: string) => void
  ): void {
    const spec = this.handSpec;
    if (!spec) { onComplete(null, '缺少手势模型清单'); return; }
    const existing = this.cachedHandBundlePath();
    if (existing !== null) { onComplete(existing, ''); return; }
    this.enqueue(
      HAND_TASK_KEY,
      `${spec.id}_`,
      spec.bundleUrl,
      spec.bundleBytes,
      spec.bundleSha256,
      this.handTargetPath(spec),
      onProgress,
      (path: string | null, err: string) => {
        if (path !== null) { this.cachedHandPath = path; }
        onComplete(path, err);
      }
    );
  }

  downloadPack(
    packId: string,
    onProgress: (pct: number) => void,
    onComplete: (path: string | null, err: string) => void
  ): void {
    const spec = this.spec(packId);
    if (!spec) { onComplete(null, '未知贴纸包'); return; }
    const needHand = spec.isGesture && !this.isHandBundleReady();
    const needPack = spec.archiveUrl.length > 0 && this.cachedPackPath(packId) === null;
    if (!needHand && !needPack) {
      onComplete(this.cachedPackPath(packId), '');
      return;
    }
    this.packDownloadProgress.set(packId, 0);
    const finishPack = (path: string | null, err: string): void => {
      this.packDownloadProgress.delete(packId);
      if (path !== null) { this.cachedPackPaths.set(packId, path); }
      onComplete(path, err);
    };
    const reportPack = (pct: number): void => {
      this.packDownloadProgress.set(packId, pct);
      onProgress(pct);
    };
    if (!needHand) {
      this.enqueue(
        spec.id,
        `${spec.id}_`,
        spec.archiveUrl,
        spec.archiveBytes,
        spec.archiveSha256,
        this.packTargetPath(spec),
        reportPack,
        finishPack
      );
      return;
    }
    if (!needPack) {
      this.downloadHandBundle(reportPack, (hpath: string | null, herr: string) => {
        if (hpath !== null) { finishPack(this.cachedPackPath(packId), ''); }
        else { finishPack(null, herr); }
      });
      return;
    }

    const handW = Math.max(1, this.handSpec ? this.handSpec.bundleBytes : 1);
    const packW = Math.max(1, spec.archiveBytes);
    const totalW = handW + packW;
    let handPct = 0;
    let packPct = 0;
    let handDone = false;
    let packDone = false;
    let packPath: string | null = null;
    let delivered = false;

    const emit = (): void => {
      if (delivered) { return; }
      const pct = Math.min(99, Math.max(0, Math.floor((handPct * handW + packPct * packW) / totalW)));
      reportPack(pct);
    };
    const finish = (): void => {
      if (delivered) { return; }
      if (handDone && packDone) {
        delivered = true;
        finishPack(packPath, '');
      }
    };

    this.downloadHandBundle(
      (pct: number) => { handPct = pct; emit(); },
      (hpath: string | null, herr: string) => {
        if (hpath === null) {
          if (!delivered) { delivered = true; finishPack(null, herr || '手势模型下载失败'); }
          return;
        }
        handPct = 100; handDone = true; emit(); finish();
      }
    );
    this.enqueue(
      spec.id,
      `${spec.id}_`,
      spec.archiveUrl,
      spec.archiveBytes,
      spec.archiveSha256,
      this.packTargetPath(spec),
      (pct: number) => { packPct = pct; emit(); },
      (ppath: string | null, perr: string) => {
        if (ppath === null) {
          if (!delivered) { delivered = true; finishPack(null, perr || '资源下载失败'); }
          return;
        }
        this.cachedPackPaths.set(spec.id, ppath);
        packPct = 100; packPath = ppath; packDone = true; emit(); finish();
      }
    );
  }

  private enqueue(
    taskKey: string,
    prefix: string,
    url: string,
    expectedBytes: number,
    expectedSha: string,
    finalPath: string,
    onProgress: (pct: number) => void,
    onComplete: (path: string | null, err: string) => void
  ): void {
    const existing = this.inFlight.get(taskKey);
    if (existing !== undefined) {
      existing.progressListeners.push(onProgress);
      existing.resultListeners.push(onComplete);
      onProgress(existing.progress);
      return;
    }
    const task = new PendingDownload();
    task.progressListeners.push(onProgress);
    task.resultListeners.push(onComplete);
    this.inFlight.set(taskKey, task);
    onProgress(0);

    this.runStreamDownload(taskKey, prefix, url, expectedBytes, expectedSha, finalPath).then((resPath: string) => {
      const done = this.inFlight.get(taskKey);
      this.inFlight.delete(taskKey);
      if (done) {
        for (const cb of done.resultListeners) { cb(resPath, ''); }
      }
    }).catch((err: Error) => {
      const done = this.inFlight.get(taskKey);
      this.inFlight.delete(taskKey);
      if (done) {
        const msg = err && err.message ? err.message : '下载失败';
        for (const cb of done.resultListeners) { cb(null, msg); }
      }
    });
  }

  private async runStreamDownload(
    taskKey: string,
    prefix: string,
    url: string,
    expectedBytes: number,
    expectedSha: string,
    finalPath: string
  ): Promise<string> {
    const partPath = `${finalPath}.part`;
    try { if (fs.accessSync(partPath)) { fs.unlinkSync(partPath); } } catch (_) {}

    const file = fs.openSync(partPath, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    const client = http.createHttp();
    let writeError: string = '';
    try {
      client.on('dataReceive', (chunk: ArrayBuffer) => {
        if (writeError.length > 0 || chunk.byteLength === 0) { return; }
        try {
          let written = 0;
          while (written < chunk.byteLength) {
            const n = fs.writeSync(file.fd, written === 0 ? chunk : chunk.slice(written));
            if (n <= 0) { writeError = '写入缓存文件失败'; break; }
            written += n;
          }
        } catch (_) {
          writeError = '写入缓存文件异常';
        }
      });
      client.on('dataReceiveProgress', (info: ProgressInfo) => {
        const total = info.totalSize > 0 ? info.totalSize : expectedBytes;
        if (total <= 0) { return; }
        const pct = Math.min(99, Math.max(0, Math.floor((info.receiveSize * 100) / total)));
        const task = this.inFlight.get(taskKey);
        if (task && pct > task.progress) {
          task.progress = pct;
          for (const cb of task.progressListeners) { cb(pct); }
        }
      });
      const code = await client.requestInStream(url, {
        method: http.RequestMethod.GET,
        connectTimeout: 15000,
        readTimeout: 60000
      });
      if (code !== 200) { throw new Error(`HTTP ${code}`); }
      if (writeError.length > 0) { throw new Error(writeError); }
    } catch (e) {
      try { fs.closeSync(file); } catch (_) {}
      try { if (fs.accessSync(partPath)) { fs.unlinkSync(partPath); } } catch (_) {}
      client.destroy();
      throw e as Error;
    }
    try { fs.closeSync(file); } catch (_) {}
    client.destroy();

    const st = fs.statSync(partPath);
    if (st.size <= 0 || (expectedBytes > 0 && st.size !== expectedBytes)) {
      try { fs.unlinkSync(partPath); } catch (_) {}
      throw new Error(`文件大小不匹配 (${st.size})`);
    }
    if (expectedSha.length > 0) {
      const actual = await this.sha256File(partPath);
      if (actual.toLowerCase() !== expectedSha.toLowerCase()) {
        try { fs.unlinkSync(partPath); } catch (_) {}
        throw new Error('SHA-256 校验失败');
      }
    }
    // Remove stale cached revisions of the same pack id.
    const dir = finalPath.substring(0, finalPath.lastIndexOf('/'));
    const finalName = finalPath.substring(finalPath.lastIndexOf('/') + 1);
    const partName = partPath.substring(partPath.lastIndexOf('/') + 1);
    try {
      const names = fs.listFileSync(dir);
      for (const n of names) {
        if (n.startsWith(prefix) && n !== finalName && n !== partName) {
          try { fs.unlinkSync(`${dir}/${n}`); } catch (_) {}
        }
      }
    } catch (_) {}
    try { if (fs.accessSync(finalPath)) { fs.unlinkSync(finalPath); } } catch (_) {}
    fs.renameSync(partPath, finalPath);
    return finalPath;
  }

  private async sha256File(path: string): Promise<string> {
    const md = crypto.createMd('SHA256');
    const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
    try {
      const buf = new ArrayBuffer(64 * 1024);
      while (true) {
        const count = fs.readSync(file.fd, buf);
        if (count <= 0) { break; }
        const view = count === buf.byteLength ? new Uint8Array(buf) : new Uint8Array(buf.slice(0, count));
        await md.update({ data: view });
      }
      const digest = await md.digest();
      let hex = '';
      for (let i = 0; i < digest.data.length; i++) {
        hex += digest.data[i].toString(16).padStart(2, '0');
      }
      return hex;
    } finally {
      fs.closeSync(file);
    }
  }

  async loadBackgroundImage(context: common.UIAbilityContext, name: string): Promise<DecodedBgImage | null> {
    const cached = this.bgCache.get(name);
    if (cached !== undefined) { return cached; }
    try {
      const raw = await context.resourceManager.getRawFileContent(`vbg/${name}.jpg`);
      const buf = raw.buffer.slice(raw.byteOffset, raw.byteOffset + raw.byteLength);
      const src = image.createImageSource(buf);
      try {
        const pm = await src.createPixelMap({
          editable: false,
          desiredPixelFormat: image.PixelMapFormat.RGBA_8888
        });
        try {
          const info = await pm.getImageInfo();
          const rgba = new ArrayBuffer(info.size.width * info.size.height * 4);
          pm.readPixelsToBufferSync(rgba);
          const decoded: DecodedBgImage = { rgba: rgba, width: info.size.width, height: info.size.height };
          this.bgCache.set(name, decoded);
          return decoded;
        } finally {
          pm.release();
        }
      } finally {
        src.release();
      }
    } catch (_) {
      return null;
    }
  }
}
