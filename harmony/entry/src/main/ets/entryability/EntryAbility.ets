import UIAbility from '@ohos.app.ability.UIAbility';
import window from '@ohos.window';
import { SnapBeauty } from '@snapbeauty/core';
import { util } from '@kit.ArkTS';
import { demoAnalytics } from '../model/DemoAnalytics';

function updateAvoidAreas(main: window.Window): void {
  try {
    const sys = main.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
    const cutout = main.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT);
    const nav = main.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
    const topPx = Math.max(sys.topRect.height, cutout.topRect.height);
    const bottomPx = Math.max(sys.bottomRect.height, nav.bottomRect.height);
    AppStorage.setOrCreate('safeTopPx', topPx);
    AppStorage.setOrCreate('safeBottomPx', bottomPx);
  } catch (_) {}
}

export default class EntryAbility extends UIAbility {
  onForeground(): void { AppStorage.setOrCreate('sampleForeground', true); }
  onBackground(): void {
    AppStorage.setOrCreate('sampleForeground', false);
    demoAnalytics.trackSessionDepth();
  }
  onWindowStageCreate(stage: window.WindowStage): void {
    demoAnalytics.init(this.context);
    demoAnalytics.trackAppLaunch();
    let license: string = '';
    try {
      license = new util.TextDecoder('utf-8').decodeToString(
        this.context.resourceManager.getRawFileContentSync('snapbeauty.license'));
    } catch (_) { /* The optional application-bound license is not installed. */ }
    const status = SnapBeauty.init(this.context, license);
    console.info(`SnapBeauty license status: code=${status.code}, usable=${status.usable}, features=${status.featureBits}`);
    AppStorage.setOrCreate('safeTopPx', 0);
    AppStorage.setOrCreate('safeBottomPx', 0);
    stage.getMainWindow().then(async (main: window.Window) => {
      await main.setPreferredOrientation(window.Orientation.PORTRAIT);
      await main.setWindowLayoutFullScreen(true);
      await main.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        navigationBarColor: '#00000000',
        statusBarContentColor: '#F2F4EC',
        navigationBarContentColor: '#F2F4EC'
      });
      updateAvoidAreas(main);
      main.on('avoidAreaChange', () => { updateAvoidAreas(main); });
    }).catch(() => {}).then(() => { stage.loadContent('pages/Index'); });
  }
}
