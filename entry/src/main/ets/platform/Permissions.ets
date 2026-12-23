import { abilityAccessCtrl, common, bundleManager, PermissionRequestResult } from '@kit.AbilityKit';
import { notificationManager } from '@kit.NotificationKit';
import { deviceInfo } from '@kit.BasicServicesKit';
export class PermissionState { camera: boolean=false; notifications: boolean=false; calendar: boolean=false; }
export class Permissions {
  async read(): Promise<PermissionState> {
    const s=new PermissionState(); const info=await bundleManager.getBundleInfoForSelf(bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
    s.camera=await abilityAccessCtrl.createAtManager().checkAccessToken(info.appInfo.accessTokenId,'ohos.permission.CAMERA')===abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
    s.notifications=await notificationManager.isNotificationEnabled();const manager=abilityAccessCtrl.createAtManager();s.calendar=await manager.checkAccessToken(info.appInfo.accessTokenId,'ohos.permission.READ_CALENDAR')===abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED&&await manager.checkAccessToken(info.appInfo.accessTokenId,'ohos.permission.WRITE_CALENDAR')===abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;return s;
  }
  async camera(context: common.UIAbilityContext): Promise<void> {
    const result=await this.requestCamera(context);
    if(result.authResults[0]!==0) { throw new Error('相机权限未允许，可以使用相册或文件录入'); }
  }
  async manageCamera(context: common.UIAbilityContext, granted: boolean): Promise<void> {
    if (!granted) {
      const result = await this.requestCamera(context);
      if (result.dialogShownResults?.[0]) {
        return;
      }
    }
    await this.settings(context);
  }
  private requestCamera(context: common.UIAbilityContext): Promise<PermissionRequestResult> {
    return abilityAccessCtrl.createAtManager().requestPermissionsFromUser(context, ['ohos.permission.CAMERA']);
  }
  async notifications(context: common.UIAbilityContext): Promise<boolean> { await notificationManager.requestEnableNotification(context); return await notificationManager.isNotificationEnabled(); }
  async notificationSettings(context: common.UIAbilityContext): Promise<void> {
    if(deviceInfo.sdkApiVersion>=26){
      await notificationManager.openNotificationSettingsWithResult(context);
    }else{
      await this.settings(context);
    }
  }
  async settings(context: common.UIAbilityContext): Promise<void> {
    await context.startAbility({
      bundleName:'com.huawei.hmos.settings',
      abilityName:'com.huawei.hmos.settings.MainAbility',
      uri:'application_info_entry',
      parameters:{settingsParamBundleName:context.abilityInfo.bundleName}
    });
  }
}
