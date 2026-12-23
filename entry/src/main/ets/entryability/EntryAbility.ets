import { UIAbility, ConfigurationConstant, Configuration, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { sharedImageFromWant } from '../platform/SharedImage';
export default class EntryAbility extends UIAbility {
  private shareSequence: number=0;
  onCreate(want: Want): void { this.receiveShare(want); }
  onNewWant(want: Want): void { this.receiveShare(want); }
  private async receiveShare(want: Want): Promise<void> {
    const sequence=++this.shareSequence;
    const request=await sharedImageFromWant(want,this.context.abilityInfo.bundleName);
    if(request&&sequence===this.shareSequence){AppStorage.setOrCreate('sharedImage',request);}
  }
  onForeground(): void { AppStorage.setOrCreate('foregroundTick',Date.now()); }
  onWindowStageCreate(stage: window.WindowStage): void {
    AppStorage.setOrCreate('systemDark',this.context.config.colorMode===ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
    stage.loadContent('pages/Index');
  }
  onConfigurationUpdate(config: Configuration): void { AppStorage.setOrCreate('systemDark',config.colorMode===ConfigurationConstant.ColorMode.COLOR_MODE_DARK); }
}
