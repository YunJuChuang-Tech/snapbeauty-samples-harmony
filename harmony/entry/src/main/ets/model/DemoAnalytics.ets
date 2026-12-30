import common from '@ohos.app.ability.common';
import Want from '@ohos.app.ability.Want';
import preferences from '@ohos.data.preferences';
import bundleManager from '@ohos.bundle.bundleManager';
import deviceInfo from '@ohos.deviceInfo';
import display from '@ohos.display';
import i18n from '@ohos.i18n';
import { http } from '@kit.NetworkKit';
import promptAction from '@ohos.promptAction';

const ENDPOINT: string = 'https://snapbeauty.cn/u/api/send';
const WEBSITE_ID: string = '5e7082a6-7119-4919-8d16-dcdba90da963';
const HOSTNAME: string = 'www.snapbeauty.cn';
const PLATFORM: string = 'harmonyos';
const VIRTUAL_URL: string = '/demo-app/harmonyos';
const APP_VERSION: string = '1.4.8';
const UTM_CAMPAIGN: string = 'demo_v148';
const PREFS_NAME: string = 'snapbeauty_demo_analytics';
const KEY_ENABLED: string = 'analytics_enabled';
const PERF_WINDOW_MS: number = 5000;

export const DEMO_ANALYTICS_PRIVACY_NOTICE: string =
  '本体验包仅上报匿名功能体验与帧率分桶统计（不含设备唯一标识与画面数据），正式交付的 SDK 不含任何统计上报';

interface UmamiEventData {
  platform: string;
  app_version?: string;
  os_major?: string;
  lang?: string;
  status?: string;
  error_code?: string;
  resolution?: string;
  module?: string;
  preset?: string;
  fps_bucket?: string;
  frame_ms_bucket?: string;
  active_modules_count?: number;
  modules_tried_count?: number;
  stay_bucket?: string;
  target?: string;
}

interface UmamiPayload {
  website: string;
  hostname: string;
  url: string;
  language: string;
  screen: string;
  name: string;
  data: UmamiEventData;
}

interface UmamiRequestBody {
  type: string;
  payload: UmamiPayload;
}

interface UmamiHeaders {
  'Content-Type': string;
  'x-umami-website-id': string;
  'x-umami-hostname': string;
  'User-Agent': string;
}

class DemoAnalyticsImpl {
  private pref: preferences.Preferences | undefined;
  private releaseBuild: boolean = false;
  private userEnabled: boolean = true;
  private forceUploadForTesting: boolean = false;
  private screenDim: string = '0x0';
  private osMajor: string = '5';
  private lang: string = 'zh-CN';
  private sessionStartMs: number = Date.now();
  private launchReported: boolean = false;
  private cameraReported: boolean = false;
  private depthReported: boolean = false;
  private triedModules: Set<string> = new Set<string>();

  private perfReportsSent: number = 0;
  private perfHeavyTriggered: boolean = false;
  private perfWindowStartMs: number = 0;
  private perfSampleCount: number = 0;
  private perfCostMsSum: number = 0;

  init(context: common.UIAbilityContext): void {
    try {
      const info = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
      this.releaseBuild = !(info.appInfo?.debug ?? true);
    } catch (_) {
      this.releaseBuild = false;
    }
    try {
      this.pref = preferences.getPreferencesSync(context, { name: PREFS_NAME });
      this.userEnabled = this.pref.getSync(KEY_ENABLED, true) as boolean;
    } catch (_) {
      this.userEnabled = true;
    }
    try {
      const d = display.getDefaultDisplaySync();
      const density = d.densityPixels > 0 ? d.densityPixels : 1;
      const wVp = Math.round(d.width / density);
      const hVp = Math.round(d.height / density);
      this.screenDim = (wVp > 0 && hVp > 0) ? `${wVp}x${hVp}` : '0x0';
    } catch (_) {
      this.screenDim = '0x0';
    }
    try {
      this.osMajor = `${deviceInfo.majorVersion || deviceInfo.sdkApiVersion}`;
    } catch (_) {
      this.osMajor = '5';
    }
    try {
      const sysLocale = i18n.System.getSystemLocale();
      if (sysLocale && sysLocale.length > 0) {
        this.lang = sysLocale.replace('_', '-');
      }
    } catch (_) {
      this.lang = 'zh-CN';
    }
  }

  isEnabled(): boolean {
    return this.userEnabled;
  }

  setEnabled(enabled: boolean): void {
    this.userEnabled = enabled;
    try {
      if (this.pref) {
        this.pref.putSync(KEY_ENABLED, enabled);
        this.pref.flush().catch(() => {});
      }
    } catch (_) {}
  }

  setForceUploadForTesting(enabled: boolean): void {
    this.forceUploadForTesting = enabled;
  }

  trackAppLaunch(): void {
    if (this.launchReported) { return; }
    this.launchReported = true;
    const data: UmamiEventData = {
      platform: PLATFORM,
      app_version: APP_VERSION,
      os_major: this.osMajor,
      lang: this.lang
    };
    this.sendEvent('demo_app_launch', data);
  }

  trackCameraReady(status: string, errorCode: string, width: number, height: number): void {
    if (this.cameraReported) { return; }
    this.cameraReported = true;
    const data: UmamiEventData = {
      platform: PLATFORM,
      status: status,
      error_code: errorCode.length > 0 ? errorCode : 'none',
      resolution: this.resolutionBucket(width, height)
    };
    this.sendEvent('demo_camera_ready', data);
  }

  trackFeatureTry(module: string, preset: string = 'default'): void {
    const clean = module.trim();
    if (clean.length === 0 || this.triedModules.has(clean)) { return; }
    this.triedModules.add(clean);
    if (clean === 'avatar_3d' || clean === 'segmentation' ||
      clean === 'sticker' || clean === 'gesture' || clean === 'multi_face') {
      if (!this.perfHeavyTriggered && this.perfReportsSent === 1) {
        this.perfHeavyTriggered = true;
        this.perfWindowStartMs = 0;
        this.perfSampleCount = 0;
        this.perfCostMsSum = 0;
      }
    }
    const data: UmamiEventData = {
      platform: PLATFORM,
      module: clean,
      preset: preset.length > 0 ? preset : 'default'
    };
    this.sendEvent('demo_feature_try', data);
  }

  recordStatusSample(costMs: number, activeModulesCount: number): void {
    if (costMs <= 0) { return; }
    if (this.perfReportsSent >= 2) { return; }
    if (this.perfReportsSent === 1 && !this.perfHeavyTriggered) { return; }
    const now = Date.now();
    if (this.perfWindowStartMs === 0) {
      this.perfWindowStartMs = now;
      this.perfSampleCount = 1;
      this.perfCostMsSum = costMs;
      return;
    }
    this.perfSampleCount += 1;
    this.perfCostMsSum += costMs;
    if (now - this.perfWindowStartMs < PERF_WINDOW_MS || this.perfSampleCount < 5) { return; }

    const avgMs = this.perfCostMsSum / this.perfSampleCount;
    const estFps = Math.min(30.0, 1000.0 / Math.max(avgMs, 33.33));
    this.perfReportsSent += 1;
    this.perfWindowStartMs = 0;
    this.perfSampleCount = 0;
    this.perfCostMsSum = 0;

    const data: UmamiEventData = {
      platform: PLATFORM,
      fps_bucket: this.fpsBucket(estFps),
      frame_ms_bucket: this.frameMsBucket(avgMs),
      active_modules_count: Math.max(0, activeModulesCount)
    };
    this.sendEvent('demo_perf_bucket', data);
  }

  trackSessionDepth(): void {
    if (this.depthReported) { return; }
    this.depthReported = true;
    const staySec = Math.max(0, Math.floor((Date.now() - this.sessionStartMs) / 1000));
    const data: UmamiEventData = {
      platform: PLATFORM,
      modules_tried_count: this.triedModules.size,
      stay_bucket: this.stayBucket(staySec)
    };
    this.sendEvent('demo_session_depth', data);
  }

  trackCtaClick(target: string): void {
    const data: UmamiEventData = {
      platform: PLATFORM,
      target: target
    };
    this.sendEvent('demo_cta_click', data);
  }

  ctaUrl(target: string): string {
    const utm = `utm_source=demo_app&utm_medium=${PLATFORM}&utm_campaign=${UTM_CAMPAIGN}`;
    if (target === 'trial') { return `https://www.snapbeauty.cn/trial.html?${utm}`; }
    if (target === 'api_docs') { return `https://www.snapbeauty.cn/api.html?${utm}`; }
    if (target === 'pricing') { return `https://www.snapbeauty.cn/?${utm}#pricing`; }
    return `https://www.snapbeauty.cn/?contact=trial&${utm}`;
  }

  openCta(context: common.UIAbilityContext | undefined, target: string): void {
    this.trackCtaClick(target);
    if (!context) { return; }
    const url = this.ctaUrl(target);
    const want: Want = {
      action: 'ohos.want.action.viewData',
      entities: ['entity.system.browsable'],
      uri: url
    };
    context.startAbility(want).catch(() => {
      promptAction.showToast({ message: '请访问 www.snapbeauty.cn' });
    });
  }

  private sendEvent(name: string, data: UmamiEventData): void {
    if (!this.userEnabled) { return; }
    const bodyObj: UmamiRequestBody = {
      type: 'event',
      payload: {
        website: WEBSITE_ID,
        hostname: HOSTNAME,
        url: VIRTUAL_URL,
        language: this.lang,
        screen: this.screenDim,
        name: name,
        data: data
      }
    };
    const json = JSON.stringify(bodyObj);
    if (!this.releaseBuild && !this.forceUploadForTesting) {
      console.info(`[DemoAnalytics][dry-run] ${name} ${json}`);
      return;
    }
    const headers: UmamiHeaders = {
      'Content-Type': 'application/json; charset=utf-8',
      'x-umami-website-id': WEBSITE_ID,
      'x-umami-hostname': HOSTNAME,
      'User-Agent': `Mozilla/5.0 (Phone; OpenHarmony ${this.osMajor}.0) AppleWebKit/537.36 (KHTML, like Gecko) Mobile Safari/537.36 SnapBeautyDemo/${APP_VERSION}`
    };
    const req = http.createHttp();
    req.request(ENDPOINT, {
      method: http.RequestMethod.POST,
      header: headers,
      extraData: json,
      connectTimeout: 2000,
      readTimeout: 3000,
      expectDataType: http.HttpDataType.STRING
    }).catch(() => {
      // Silent drop on network error or timeout.
    }).finally(() => {
      try { req.destroy(); } catch (_) {}
    });
  }

  private resolutionBucket(width: number, height: number): string {
    if (width <= 0 || height <= 0) { return 'other'; }
    const shortSide = Math.min(width, height);
    const longSide = Math.max(width, height);
    if (shortSide >= 680 && shortSide <= 760 && longSide >= 1200 && longSide <= 1360) { return '720p'; }
    if (shortSide >= 1020 && shortSide <= 1120 && longSide >= 1880 && longSide <= 2000) { return '1080p'; }
    return 'other';
  }

  private fpsBucket(fps: number): string {
    if (fps < 20.0) { return '<20'; }
    if (fps < 28.0) { return '20-28'; }
    return '28-30+';
  }

  private frameMsBucket(ms: number): string {
    if (ms < 20.0) { return '<20ms'; }
    if (ms < 30.0) { return '20-30ms'; }
    if (ms < 45.0) { return '30-45ms'; }
    return '>45ms';
  }

  private stayBucket(seconds: number): string {
    if (seconds < 15) { return '<15s'; }
    if (seconds < 60) { return '15-60s'; }
    if (seconds < 180) { return '1-3m'; }
    return '>3m';
  }
}

export const demoAnalytics: DemoAnalyticsImpl = new DemoAnalyticsImpl();
