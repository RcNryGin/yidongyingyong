import { webview } from '@kit.ArkWeb';
import { campusResourceAllowed } from '../domain/CampusNetwork';
import { campusUrlAllowed,loginPage } from '../domain/Campus';
import { campusApiScript,CAMPUS_JOB_POLL } from '../domain/CampusApiScript';
import { CAMPUS_SYNC_ITEMS, CampusBatch } from '../domain/CampusSync';
import { campusLayoutScript } from '../domain/CampusScripts';
@Component
export struct CampusSession {
  @Prop @Watch('request') trigger: number=0;
  @Prop term: string='';
  @Prop scope: string='all';
  @Prop showing: boolean=false;
  onAuth: (requestId: number,visible: boolean,hint: string)=>void=()=>{};
  onBatch: (batch: CampusBatch)=>Promise<boolean>=async()=>true;
  onFinish: (requestId: number,error: string)=>void=()=>{};
  onCancel: ()=>void=()=>{};
  @State hint: string='正在连接校园数据';
  @State loginVisible: boolean=false;
  private controller: webview.WebviewController=new webview.WebviewController();
  private site: string='jw';
  private active: number=0;
  private activeTerm: string='';
  private activeScope: string='all';
  private timer: number=-1;
  private running: boolean=false;
  private loaded: boolean=false;
  private started: number=0;
  private profileTried: boolean=false;
  private loginTried: boolean=false;
  private loadTimer: number=-1;
  aboutToDisappear(): void {clearTimeout(this.timer);clearTimeout(this.loadTimer);this.active=-1;}
  private startUrl(site: string): string {
    return site==='lms'?'https://lms.xjtu.edu.cn/':'https://jwxt.xjtu.edu.cn/jwapp/sys/homeapp/index.do';
  }
  private finish(error: string): void {
    const request=this.active;
    if(request<=0){return;}
    this.active=0;
    this.running=false;
    clearTimeout(this.timer);
    clearTimeout(this.loadTimer);
    this.onFinish(request,error);
  }
  private request(): void {
    clearTimeout(this.timer);this.active=this.trigger;this.activeScope=this.scope;
    this.site=this.activeScope==='assignments'?'lms':'jw';this.activeTerm=this.term;
    this.running=false;this.profileTried=false;this.loginTried=false;
    this.hint=this.site==='jw'?'正在连接教务系统':'正在连接学习平台';
    this.loginVisible=false;
    if(this.loaded){this.controller.loadUrl(this.startUrl(this.site));}
  }
  private async pageLoaded(): Promise<void> {
    clearTimeout(this.loadTimer);
    this.loaded=true;
    if(this.active<=0){return;}
    const url=this.controller.getUrl();
    if(campusUrlAllowed(url)&&loginPage(url)){
      this.hint='请在校方页面完成认证';
      this.loginVisible=true;
      this.onAuth(this.active,true,this.hint);
      return;
    }
    this.loginVisible=false;
    this.hint=this.site==='jw'?'正在同步教务数据':'正在同步学习平台作业';
    this.timer=setTimeout(()=>this.start(),500);
  }
  private async start(): Promise<void> {
    if(this.running||this.active<=0){return;}
    const expected=this.site==='jw'?'jwxt.xjtu.edu.cn':'lms.xjtu.edu.cn';
    const url=this.controller.getUrl();
    if(!url.startsWith('https://'+expected+'/')||loginPage(url)){
      this.finish('校园页面未进入同步流程，请重新连接');
      return;
    }
    const request=this.active;
    this.running=true;this.started=Date.now();
    try{
      await this.controller.runJavaScript(campusApiScript(this.site,request,this.activeTerm,this.activeScope));
      if(this.active===request){this.poll();}
    }catch(_){
      if(this.active===request){this.finish('校园连接未完成，请重新同步');}
    }
  }
  private async poll(): Promise<void> {
    const active=this.active;
    try {
      if(Date.now()-this.started>85000){throw new Error('同步超时，原有缓存已保留');}
      let raw=await this.controller.runJavaScript(CAMPUS_JOB_POLL);
      let item=JSON.parse(raw) as CampusJob|string;if(typeof item==='string'){item=JSON.parse(item) as CampusJob;}
      const job=item as CampusJob;
      if(active!==this.active){return;}
      if(job.pending||!job.result){this.timer=setTimeout(()=>this.poll(),400);return;}
      const batch=job.result;
      if(batch.requestId!==active||batch.site!==this.site){
        this.finish('校园同步返回与当前请求不一致，请重试');
        return;
      }
      if(batch.authRequired){
        this.running=false;
        if(batch.person.studentId&&batch.parts.some(p=>p.complete&&CAMPUS_SYNC_ITEMS.includes(p.key))){
          if(!await this.onBatch(batch)||this.active!==active){return;}
        }
        if(this.site==='lms'&&batch.profileUrl&&!this.profileTried&&batch.profileUrl.startsWith('https://lms.xjtu.edu.cn/')){this.profileTried=true;this.controller.loadUrl(batch.profileUrl);}
        else if(this.site==='jw'&&!this.loginTried){this.loginTried=true;this.controller.loadUrl(this.startUrl(this.site));}
        else{this.finish(batch.error||'校园登录已过期或身份无法核对，请重新连接');}
        return;
      }
      if(!await this.onBatch(batch)||this.active!==active){this.running=false;return;}
      if(this.site==='jw'&&this.activeScope==='all'&&batch.person.studentId){
        this.activeTerm=batch.term||this.activeTerm;this.site='lms';this.running=false;this.hint='正在同步学习平台作业';
        this.controller.loadUrl(this.startUrl(this.site));
      }else{this.finish(batch.error||'');}
    }catch(e){if(active===this.active){this.finish((e as Error).message||'同步失败，仍可查看缓存');}}
  }
  build() {
    Column({space:0}){
      if(this.showing){Row(){Button('返回应用').fontSize(13).onClick(()=>{this.active=-1;clearTimeout(this.timer);this.onCancel();});Text(this.hint).fontSize(13).layoutWeight(1);}.padding(10).width('100%');}
      Stack({alignContent:Alignment.Center}){
        // Keep the web session mounted so its authenticated requests can finish behind the waiting panel.
        Web({src:this.startUrl(this.scope==='assignments'?'lms':'jw'),controller:this.controller})
        .javaScriptAccess(true).domStorageAccess(true).fileAccess(false).mixedMode(MixedMode.None).metaViewport(true).zoomAccess(true)
        .javaScriptOnDocumentStart([{script:campusLayoutScript(true),scriptRules:['https://*.xjtu.edu.cn']}])
        .onControllerAttached(()=>{this.request();})
        .onPageBegin(()=>{
          this.loginVisible=false;
          this.loaded=false;this.running=false;clearTimeout(this.timer);clearTimeout(this.loadTimer);
          this.loadTimer=setTimeout(()=>{this.finish('校园页面加载超时');},35000);
        })
        .onPageEnd(()=>{this.pageLoaded();})
        .onLoadIntercept(e=>{
          if(!e){return true;}
          const url=e.data.getRequestUrl(), main=e.data.isMainFrame();
          if(!campusResourceAllowed(url,main)){return true;}
          if(main&&!loginPage(url)){this.loginVisible=false;}
          return false;
        })
        .onSslErrorEventReceive(e=>{e?.handler.handleCancel();this.finish('校园网站证书校验失败');})
        .onHttpErrorReceive(e=>{if(e?.request.isMainFrame()&&e.response.getResponseCode()>=400){this.finish('校园页面暂时不可用，请稍后重试');}})
        .onErrorReceive(e=>{if(e?.request.isMainFrame()){this.finish('校园连接失败，请检查网络或学校 VPN');}})
        .accessibilityLevel(this.showing&&this.loginVisible?'auto':'no-hide-descendants')
        .width('100%').height('100%');
        if(!this.showing||!this.loginVisible){
          Column({space:16}){
            if(this.showing){
              LoadingProgress().width(34).height(34).color('#526B60');
              Text(this.hint).fontSize(17).fontColor('#283932').textAlign(TextAlign.Center);
              Text('同步结束后会自动返回').fontSize(13).fontColor('#596963');
            }
          }.width('100%').height('100%').justifyContent(FlexAlign.Center)
            .backgroundColor('#FFFFFF').hitTestBehavior(HitTestMode.Block);
        }
      }.width('100%').layoutWeight(1);
    }.width('100%').height('100%').backgroundColor('#FFFFFF')
  }
}
class CampusJob {pending: boolean=true;requestId: number=0;result: CampusBatch|null=null;}
