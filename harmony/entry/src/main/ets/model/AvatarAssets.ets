import common from '@ohos.app.ability.common';
import fs from '@ohos.file.fs';
import http from '@ohos.net.http';
import util from '@ohos.util';
import cryptoFramework from '@ohos.security.cryptoFramework';

export interface AvatarModelSpec {
  id: string;
  version: string;
  bundleUrl: string;
  bundleSha256: string;
  bundleBytes: number;
}

export interface AvatarPackSpec {
  id: string;
  name: string;
  mode: string; // "replace_bg" | "head_overlay"
  archiveFormat: string;
  archiveUrl: string;
  archiveSha256: string;
  archiveBytes: number;
}

interface RawAvatarModel {
  id?: string;
  version?: string;
  bundleUrl?: string;
  bundleSha256?: string;
  bundleBytes?: number;
}

interface RawAvatarEntry {
  id?: string;
  name?: string;
  mode?: string;
  archiveFormat?: string;
  archiveUrl?: string;
  archiveSha256?: string;
  archiveBytes?: number;
}

interface RawAvatarManifest {
  schema?: number;
  manifestUrl?: string;
  model?: RawAvatarModel;
  avatars?: RawAvatarEntry[];
}

interface ParsedAvatarManifest {
  manifestUrl: string;
  model: AvatarModelSpec | undefined;
  avatars: AvatarPackSpec[];
}

interface ProgressInfo {
  receiveSize: number;
  totalSize: number;
}

class PendingAvatarDownload {
  progress: number = 0;
  progressListeners: ((pct: number) => void)[] = [];
  resultListeners: ((path: string | null, err: string) => void)[] = [];
}

const MODEL_TASK_KEY: string = '__avatar_blendshape_model__';
const DEFAULT_AVATAR_MANIFEST_URL: string = 'https://downloads.snapbeauty.cn/samples/avatar/v1/manifest.json';
const MANIFEST_REFRESH_MIN_MS: number = 60_000;

export class AvatarAssetManager {
  private specsList: AvatarPackSpec[] = [];
  private modelSpec: AvatarModelSpec | undefined;
  private manifestUrl: string = DEFAULT_AVATAR_MANIFEST_URL;
  private lastManifestText: string = '';
  private lastManifestFetchMs: number = 0;
  private manifestFetching: boolean = false;
  private initialized: boolean = false;
  private cacheRoot: string = '';
  private inFlight: Map<string, PendingAvatarDownload> = new Map();
  private packDownloadProgress: Map<string, number> = new Map();
  private cachedPackPaths: Map<string, string> = new Map();
  private cachedModelPathStr: string | null = null;

  private manifestCachePath(): string {
    const dir = `${this.cacheRoot}/avatar-manifest-v1`;
    this.ensureDir(dir);
    return `${dir}/manifest.json`;
  }

  private parseManifestText(text: string): ParsedAvatarManifest | null {
    try {
      const parsed = JSON.parse(text) as RawAvatarManifest;
      if (parsed.schema !== 1 || !parsed.avatars || parsed.avatars.length === 0) { return null; }
      const url = (parsed.manifestUrl && parsed.manifestUrl.startsWith('https://'))
        ? parsed.manifestUrl : DEFAULT_AVATAR_MANIFEST_URL;
      let model: AvatarModelSpec | undefined;
      if (parsed.model && parsed.model.bundleUrl && parsed.model.bundleUrl.length > 0 &&
          parsed.model.bundleSha256 && parsed.model.bundleSha256.length === 64) {
        model = {
          id: parsed.model.id || 'snapbeauty_blendshape',
          version: parsed.model.version || '1.0.0',
          bundleUrl: parsed.model.bundleUrl,
          bundleSha256: parsed.model.bundleSha256,
          bundleBytes: parsed.model.bundleBytes || 0
        };
      }
      const list: AvatarPackSpec[] = [];
      const seen = new Set<string>();
      for (const a of parsed.avatars) {
        if (!a.id || a.id.length === 0 || seen.has(a.id)) { continue; }
        seen.add(a.id);
        list.push({
          id: a.id,
          name: a.name || a.id,
          mode: a.mode === 'head_overlay' ? 'head_overlay' : 'replace_bg',
          archiveFormat: a.archiveFormat || 'bundle',
          archiveUrl: a.archiveUrl || '',
          archiveSha256: a.archiveSha256 || '',
          archiveBytes: a.archiveBytes || 0
        });
      }
      if (list.length === 0) { return null; }
      return { manifestUrl: url, model, avatars: list };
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
          this.manifestUrl = parsed.manifestUrl;
          this.modelSpec = parsed.model;
          this.specsList = parsed.avatars;
          this.lastManifestText = cachedText;
          loaded = true;
        }
      }
    } catch (_) { /* Fallback to bundled manifest. */ }
    if (!loaded) {
      try {
        const raw = await manager.getRawFileContent('avatar/manifest.json');
        const bundledText = decoder.decodeToString(raw);
        const parsed = this.parseManifestText(bundledText);
        if (parsed !== null) {
          this.manifestUrl = parsed.manifestUrl;
          this.modelSpec = parsed.model;
          this.specsList = parsed.avatars;
          this.lastManifestText = bundledText;
        }
      } catch (_) {
        this.specsList = [];
      }
    }
    this.refreshCacheIndex();
    this.initialized = true;
  }

  refreshManifest(force: boolean = false, onUpdated?: (specs: AvatarPackSpec[]) => void): void {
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
      this.manifestUrl = parsed.manifestUrl;
      this.modelSpec = parsed.model;
      this.specsList = parsed.avatars;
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
    if (this.modelSpec) {
      const mp = this.modelTargetPath(this.modelSpec);
      this.cachedModelPathStr = this.fileValid(mp, this.modelSpec.bundleBytes) ? mp : null;
    } else {
      this.cachedModelPathStr = null;
    }
  }

  specs(): AvatarPackSpec[] { return this.specsList; }

  spec(packId: string): AvatarPackSpec | undefined {
    return this.specsList.find((item: AvatarPackSpec) => item.id === packId);
  }

  private ensureDir(dir: string): void {
    if (!fs.accessSync(dir)) { fs.mkdirSync(dir, true); }
  }

  private packTargetPath(spec: AvatarPackSpec): string {
    const dir = `${this.cacheRoot}/avatar-dl-v1`;
    this.ensureDir(dir);
    const ext = spec.archiveFormat === 'glb' ? 'glb' : 'bundle';
    const rev = spec.archiveSha256.length >= 12 ? spec.archiveSha256.substring(0, 12) : 'v1';
    return `${dir}/${spec.id}_${rev}.${ext}`;
  }

  private modelTargetPath(spec: AvatarModelSpec): string {
    const dir = `${this.cacheRoot}/avatar-model-v1`;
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

  cachedModelPath(): string | null {
    if (this.cachedModelPathStr !== null) { return this.cachedModelPathStr; }
    if (!this.modelSpec) { return null; }
    const path = this.modelTargetPath(this.modelSpec);
    if (this.fileValid(path, this.modelSpec.bundleBytes)) {
      this.cachedModelPathStr = path;
      return path;
    }
    return null;
  }

  isModelReady(): boolean {
    if (!this.modelSpec) { return true; }
    return this.cachedModelPath() !== null;
  }

  isDownloaded(packId: string): boolean {
    if (packId === 'hud_only') { return this.isModelReady(); }
    const spec = this.spec(packId);
    if (!spec) { return false; }
    return this.cachedPackPath(packId) !== null && this.isModelReady();
  }

  downloadProgress(packId: string): number | null {
    if (packId === 'hud_only') {
      const task = this.inFlight.get(MODEL_TASK_KEY);
      return task !== undefined ? task.progress : null;
    }
    const pct = this.packDownloadProgress.get(packId);
    if (pct !== undefined) { return pct; }
    const task = this.inFlight.get(packId);
    return task !== undefined ? task.progress : null;
  }

  downloadModel(
    onProgress: (pct: number) => void,
    onComplete: (path: string | null, err: string) => void
  ): void {
    const spec = this.modelSpec;
    if (!spec) { onComplete('', ''); return; }
    const existing = this.cachedModelPath();
    if (existing !== null) { onComplete(existing, ''); return; }
    this.enqueue(
      MODEL_TASK_KEY,
      `${spec.id}_`,
      spec.bundleUrl,
      spec.bundleBytes,
      spec.bundleSha256,
      this.modelTargetPath(spec),
      onProgress,
      (path: string | null, err: string) => {
        if (path !== null) { this.cachedModelPathStr = path; }
        onComplete(path, err);
      }
    );
  }

  downloadPack(
    packId: string,
    onProgress: (pct: number) => void,
    onComplete: (path: string | null, err: string) => void
  ): void {
    if (packId === 'hud_only') {
      this.downloadModel(onProgress, (mpath: string | null, merr: string) => {
        if (mpath !== null) { onComplete('', ''); }
        else { onComplete(null, merr || '表情模型下载失败'); }
      });
      return;
    }
    const spec = this.spec(packId);
    if (!spec) { onComplete(null, '未知 3D 头像资产'); return; }
    const needModel = !this.isModelReady();
    const needPack = spec.archiveUrl.length > 0 && this.cachedPackPath(packId) === null;
    if (!needModel && !needPack) {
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
    if (!needModel) {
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
      this.downloadModel(reportPack, (mpath: string | null, merr: string) => {
        if (mpath !== null) { finishPack(this.cachedPackPath(packId), ''); }
        else { finishPack(null, merr || '表情模型下载失败'); }
      });
      return;
    }

    const modelW = Math.max(1, this.modelSpec ? this.modelSpec.bundleBytes : 1);
    const packW = Math.max(1, spec.archiveBytes);
    const totalW = modelW + packW;
    let modelPct = 0;
    let packPct = 0;
    let modelDone = false;
    let packDone = false;
    let packPath: string | null = null;
    let delivered = false;

    const emit = (): void => {
      if (delivered) { return; }
      const pct = Math.min(99, Math.max(0, Math.floor((modelPct * modelW + packPct * packW) / totalW)));
      reportPack(pct);
    };
    const finish = (): void => {
      if (delivered) { return; }
      if (modelDone && packDone) {
        delivered = true;
        finishPack(packPath, '');
      }
    };

    this.downloadModel(
      (pct: number) => { modelPct = pct; emit(); },
      (mpath: string | null, merr: string) => {
        if (mpath === null) {
          if (!delivered) { delivered = true; finishPack(null, merr || '表情模型下载失败'); }
          return;
        }
        modelPct = 100; modelDone = true; emit(); finish();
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
          if (!delivered) { delivered = true; finishPack(null, perr || '3D 头像下载失败'); }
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
    const task = new PendingAvatarDownload();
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
    if (expectedSha.length === 64) {
      const actualSha = await this.sha256File(partPath);
      if (actualSha !== expectedSha.toLowerCase()) {
        try { fs.unlinkSync(partPath); } catch (_) {}
        throw new Error('SHA-256 校验失败');
      }
    }
    try { if (fs.accessSync(finalPath)) { fs.unlinkSync(finalPath); } } catch (_) {}
    fs.renameSync(partPath, finalPath);
    this.cleanupOldVersions(finalPath, prefix);
    return finalPath;
  }

  private async sha256File(path: string): Promise<string> {
    const md = cryptoFramework.createMd('SHA256');
    const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
    try {
      const buf = new ArrayBuffer(65536);
      let offset = 0;
      while (true) {
        const n = fs.readSync(file.fd, buf, { offset });
        if (n <= 0) { break; }
        await md.update({ data: new Uint8Array(buf, 0, n) });
        offset += n;
      }
    } finally {
      try { fs.closeSync(file); } catch (_) {}
    }
    const digest = await md.digest();
    let hex = '';
    for (let i = 0; i < digest.data.length; i++) {
      const b = digest.data[i];
      hex += (b < 16 ? '0' : '') + b.toString(16);
    }
    return hex.toLowerCase();
  }

  private cleanupOldVersions(keepPath: string, prefix: string): void {
    try {
      const slash = keepPath.lastIndexOf('/');
      if (slash <= 0) { return; }
      const dir = keepPath.substring(0, slash);
      const keepName = keepPath.substring(slash + 1);
      const entries = fs.listFileSync(dir);
      for (const name of entries) {
        if (name.startsWith(prefix) && name !== keepName && !name.endsWith('.part')) {
          try { fs.unlinkSync(`${dir}/${name}`); } catch (_) {}
        }
      }
    } catch (_) {}
  }
}
