import { taskPresentation,coreTitle,upcomingExam } from '../domain/TaskPresentation';
import { screenshotCandidates } from '../domain/ScreenshotCandidates';
import { reviewScreenshot, ScreenshotLink } from '../domain/ScreenshotReview';
import { findTasks, TaskSearchHit } from '../domain/TaskSearch';
import { SharedImageRequest } from '../platform/SharedImage';
import { resetLocalData } from '../domain/PrivacyReset';
import { fileIo } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { LifestylePanel } from '../ui/LifestylePanel';
import { CampusPanel } from '../ui/CampusPanel';
import { CampusSession } from '../ui/CampusSession';
import { acceptsDemoLogin, DEMO_OWNER, DEMO_USER, refreshDemoCache } from '../domain/CampusDemo';
import { GardenState,garden,rewardTask,gardenReminderTimes,recordWater } from '../domain/Lifestyle';
import { CampusCache,CampusBatch,CampusPerson,CampusAssignment,CampusExam,TermConfig,reconcileCampusAssignment,cloneCampusCache,mergeCampusBatch,acceptCampusChange,shouldSync,expandCourse,campusSyncItems,campusSyncStatus,recordCampusSyncFailure } from '../domain/CampusSync';
import { CampusWeb } from '../ui/CampusWeb';
import {
  KeyboardAvoidMode, window
}
from '@kit.ArkUI';
import {
  common, ConfigurationConstant
}
from '@kit.AbilityKit';
import {
  BusinessError, deviceInfo
}
from '@kit.BasicServicesKit';
import {
  webview
}
from '@kit.ArkWeb';
import {
  PlannerDock
}
from '../ui/PlannerDock';
import {
  PdfHost
}
from '../ui/PdfHost';
import {
  CameraCapture
}
from '../ui/CameraCapture';
import {
  TaskListData
}
from '../ui/ListData';
import {
  canCommitText
}
from '../domain/TextEntry';
import {
  ThemePalette, ThemeSurface, THEMES, themeById, themeSurface
}
from '../ui/Appearance';
import { AgendaSummary, tasksForDay, agendaSummary, monthCells, shiftMonth, scheduleDay } from '../domain/Agenda';
import { OverviewItem, WorkOverview, workOverview, schedulingConflicts } from '../domain/Planner';
import { canRetryReminder, plannedReminderAt, reminderResult, reminderUnavailable, staleReminderId } from '../domain/ReminderStatus';
import { iconTint } from '../ui/IconTint';
import {
  Repository
}
from '../data/Repository';
import {
  Images
}
from '../platform/Images';
import {
  AppearanceStore
}
from '../platform/AppearanceStore';
import {
  Documents
}
from '../platform/Documents';
import {
  Recognition
}
from '../platform/Recognition';
import {
  Reminders
}
from '../platform/Reminders';
import {
  Permissions, PermissionState
}
from '../platform/Permissions';
import {
  loadModels
}
from '../platform/ModelLoader';
import {
  analyzeAsync
}
from '../platform/Semantics';
import {
  TaskRecord, SourceRecord, OcrLine, HistoryRecord, cloneTask, setField, fieldValue, FIELD_KEYS, FIELD_LABELS, uid
}
from '../domain/Models';
import {
  validateTask
}
from '../domain/Rules';
import {
  rankMatches
}
from '../domain/Association';
import {
  Profile, Preferences, CompanionState, Drink, Fortune, fortune, dayKey, waterTotal, addDrink, completionReward, waterTimes
}
from '../domain/Companion';
import {
  TASK_TYPES, mergeUpdate, updateIntent, Course
}
from '../domain/Timeline';
import {
  SemanticEngine
}
from '../domain/Neural';
import {
  CAMPUS_JW, CAMPUS_LMS, loginPage, CampusSnapshot, CampusReadResult, readCampusSnapshot, mergeCampusCourses, campusTaskText, campusTaskHeading, parseIcs
}
from '../domain/Campus';
@Entry
@Component
struct Index {
  @State ready: boolean=false;
  @State busy: boolean=false;
  @State launch: boolean=true;
  @State launchOpacity: number=1;
  @State launchCover: number=1;
  @State currentTab: number=0;
  @State dockProgress: number=0;
  @State screen: string='home';
  @State @Watch('refreshAgenda') selectedDay: string=dayKey();
  @State calendarMonth: string=dayKey().slice(0,7);
  @State @Watch('refreshAgenda') category: string='全部';
  @State @Watch('refreshAgenda') showUndated: boolean=false;
  @State recordReturn: string='detail';
  @State overview: AgendaSummary=new AgendaSummary();
  @State planner: WorkOverview=new WorkOverview();
  @State plannerFilter: string='未来48小时';
  @State reminderNow: number=Date.now();
  @State reminderSummary: string='';
  @State undatedCount: number=0;
  @State markedDays: string[]=[];
  @State query: string='';
  @State searchHits: TaskSearchHit[]=[];
  @State searchLimit: number=40;
  @State searchLoading: boolean=false;
  @State searchFailed: boolean=false;
  @State @Watch('refreshAgenda') tasks: TaskRecord[]=[];
  @State deleted: TaskRecord[]=[];
  @State courses: Course[]=[];
  @State preferences: Preferences=new Preferences();
  @State profile: Profile=new Profile();
  @State avatarImage: image.PixelMap | undefined = undefined;
  @State companion: GardenState=new GardenState();
  @State campusCache: CampusCache=new CampusCache();
  @State campusSyncing: boolean=false;
  private campusInteractive: boolean=false;
  @State campusScope: string='all';
  private campusRunTerm: string='';
  private campusReported: string[]=[];
  private campusConsentPrompt: boolean=false;
  @State campusPage: string='课表';
  @State campusAuth: boolean=false;
  @State campusLoginChoice: string='school';
  @State demoUsername: string='';
  @State demoPassword: string='';
  @State demoLoginError: string='';
  @State campusRequest: number=0;
  @State campusSyncHint: string='下拉同步课表、作业和考试';
  private campusSequence: number=0;
  private funWrites: Promise<void>=Promise.resolve();
  @State palette: ThemePalette=themeById('cream-brown');
  @State permission: PermissionState=new PermissionState();
  @State daily: Fortune=fortune('guest');
  @State revealed: boolean=false;
  @State petScale: number=1;
  @State message: string='';
  @State sheetOpen: boolean=false;
  @State @Watch('clearOriginalPreview') sheetMode: string='import';
  @State originalPreview: image.PixelMap | undefined=undefined;
  @State originalPreviewError: boolean=false;
  @State sheetHeight: number=420;
  @State baseHeight: number=800;
  @State draft: TaskRecord=new TaskRecord();
  @State active: SourceRecord=new SourceRecord();
  @State original: TaskRecord=new TaskRecord();
  @State transcript: string='';
  @State pending: TaskRecord[]=[];
  @State pendingIndex: number=0;
  @State batchSelected: number[]=[];
  @State batchWarnings: string[]=[];
  @State batchSaved: TaskRecord[]=[];
  @State batchNotice: string='';
  @State screenshotLinks: ScreenshotLink[][]=[];
  @State linkedRows: number[]=[];
  @State screenshotChangeKeys: string[]=[];
  @State linkFromBatch: boolean=false;
  @State warnings: string[]=[];
  @State history: HistoryRecord[]=[];
  @State selectedKeys: string[]=[];
  @State matched: TaskRecord[]=[];
  @State campusUrl: string=CAMPUS_JW;
  @State campusStatus: string='在校方页面登录，打开个人信息、课表或作业页';
  @State campusText: string='';
  @State campusStudent: string='';
  @State campusName: string='';
  @State campusCourses: Course[]=[];
  @State campusSelected: string[]=[];
  @State campusWarnings: string[]=[];
  private campusResult: CampusReadResult=new CampusReadResult();
  private campusSessionOwner: string='';
  private campusReadOwner: string='';
  @State customWater: string='250';
  @StorageLink('systemDark') @Watch('applyChrome') systemDark: boolean=false;
  @StorageLink('foregroundTick') @Watch('resumeServices') foregroundTick: number=0;
  @StorageLink('sharedImage') @Watch('receiveSharedImage') sharedImage: SharedImageRequest=new SharedImageRequest();
  private context: common.UIAbilityContext|null=null;
  private repo: Repository=new Repository();
  private recognition: Recognition=new Recognition();
  private reminders: Reminders=new Reminders();
  private permissions: Permissions=new Permissions();
  private engine: SemanticEngine=new SemanticEngine();
  private images: Images|null=null;
  private documents: Documents|null=null;
  private taskData: TaskListData=new TaskListData();
  private queryTimer: number=-1;
  private searchReturn: string='home';
  private searchSources: SourceRecord[]=[];
  private searchSequence: number=0;
  private originalSequence: number=0;
  private swiper: SwiperController=new SwiperController();
  private dirty: boolean=false;
  private confirmOpen: boolean=false;
  private dateTimer: number=-1;
  private fortuneDay: string=dayKey();
  private owner: string='guest';
  aboutToAppear(): void {
    this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
    this.initialize();
  }
  aboutToDisappear(): void {
    clearInterval(this.dateTimer);
    clearTimeout(this.queryTimer);
  }
  onPageShow(): void {
    if(this.ready) {
      this.refreshPermissions();
      this.refreshPlannerTime();
      this.autoCampus();
      this.autoWaterReminders();
    }
  }
  private resumeServices(): void {
    if(this.ready){this.refreshPermissions();this.refreshPlannerTime();this.autoCampus();this.autoWaterReminders();}
  }
  onBackPress(): boolean {
    if(this.campusAuth){this.cancelCampusSync();return true;}
    if(this.sheetOpen){
      this.closeSheet();
      return true;
    }
    if(this.screen==='search'){
      this.leaveSearch();
      return true;
    }
    if(this.screen!=='home'){
      this.screen='home';
      return true;
    }
    return false;
  }
  private dark(): boolean {
    return this.preferences.mode==='night'||(this.preferences.mode==='system'&&this.systemDark);
  }
  private ink(): string {
    return this.colors().ink;
  }
  private secondary(): string {
    return this.colors().muted;
  }
  private card(): string {
    return this.colors().paper;
  }
  private lineColor(): string {
    return this.colors().line;
  }
  private accent(): string {
    return this.colors().accent;
  }
  private colors(): ThemeSurface {
    return themeSurface(this.palette,this.dark());
  }
  private applyChrome(): void {
    if(!this.context){return;}
    window.getLastWindow(this.context).then((current:window.Window)=>{
      const colors=this.colors();
      current.setWindowBackgroundColor(colors.background);
      return current.setWindowSystemBarProperties({statusBarColor:colors.background,statusBarContentColor:colors.ink,
        navigationBarColor:colors.background,navigationBarContentColor:colors.ink});
    }).catch(()=>{});
  }
  private motif(): Resource {
    if(this.palette.id==='rose-gold'){return $r('app.media.motif_rose');}
    if(this.palette.id==='morandi-blue'){return $r('app.media.motif_blue');}
    if(this.palette.id==='matcha'){return $r('app.media.motif_matcha');}
    if(this.palette.id==='mist-purple'){return $r('app.media.motif_purple');}
    if(this.palette.id==='moon-silver'){return $r('app.media.motif_silver');}
    if(this.palette.id==='apricot'){return $r('app.media.motif_apricot');}
    return $r('app.media.motif_cream');
  }
  private selectedLabel(): string {
    if(this.category==='已提交'){return '已提交作业';}
    if(this.showUndated){return '时间待定';}
    if(this.selectedDay===dayKey()){return '未提交作业与今天安排';}
    return '未提交作业与'+Number(this.selectedDay.slice(5,7))+'月'+Number(this.selectedDay.slice(8))+'日安排';
  }
  private openCalendar(): void {
    this.calendarMonth=this.selectedDay.slice(0,7);
    this.showUndated=false;
    this.screen='schedule';
  }
  private toast(value: string): void {
    this.message=value;
    this.getUIContext().getPromptAction().showToast({
      message:value,duration:3000
    });
  }
  private fail(e: Object): void {
    this.toast((e as BusinessError).message||String(e));
  }
  private async initialize(): Promise<void> {
    try {
      this.context=this.getUIContext().getHostContext() as common.UIAbilityContext;
      this.images=new Images(this.context);
      this.documents=new Documents(this.context);
      this.recognition.setContext(this.context);
      this.reminders.setContext(this.context);
      await this.repo.open(this.context);
      const remembered=await this.repo.deviceValue('activeOwner');
      if(remembered){
        this.owner=remembered;
        this.repo.setOwner(remembered);
      }
      await this.loadAccount();
      try{
        this.engine=await loadModels(this.context);
      }
      catch(e){
        this.fail(e);
      }
      await this.refreshPermissions();
      await this.reload();
      this.ready=true;
      this.receiveSharedImage();
      this.autoCampus();
      this.autoWaterReminders();
      this.getUIContext().animateTo({
        duration:this.preferences.reduceMotion?0:350,curve:Curve.EaseOut
      },()=>{
        this.launchOpacity=1;
      });
      setTimeout(()=>{
        this.getUIContext().animateTo({
          duration:this.preferences.reduceMotion?0:400
        },()=>{
          this.launchCover=0;
        });
        setTimeout(()=>{
          this.launch=false;
        },425);
      },3000);
      this.dateTimer=setInterval(()=>{
        this.autoWaterReminders();
        this.refreshPlannerTime();
        const today=dayKey();
        if(today!==this.fortuneDay){
          this.fortuneDay=today;
          this.daily=fortune(this.owner);
          this.revealed=false;
        }
      },60000);
    }
    catch(e){
      this.launch=false;
      this.fail(e);
    }
  }
  private async loadAccount(): Promise<void> {
    this.avatarImage = undefined;
    const p=await this.repo.readValue('profile'),s=await this.repo.readValue('settings'),f=await this.repo.readValue('fun'),c=await this.repo.readValue('courses');
    this.profile=p?JSON.parse(p) as Profile:new Profile();
    this.profile.ownerId=this.owner;
    if (this.profile.avatarPath && this.images) {
      try {
        this.avatarImage = await this.images.loadPreview(this.profile.avatarPath,256);
      } catch (_) {
        // The saved photo may have been removed. Keep using the text avatar.
      }
    }
    this.preferences=s?JSON.parse(s) as Preferences:new Preferences();
    this.companion=garden(f?JSON.parse(f) as CompanionState:new CompanionState());
    const campus=await this.repo.readValue('campus11');
    this.campusCache=campus?cloneCampusCache(JSON.parse(campus) as CampusCache):new CampusCache();
    this.campusSyncHint=this.owner===DEMO_OWNER?'本地演示 · 虚构数据':'下拉同步课表、作业和考试';
    this.courses=c?JSON.parse(c) as Course[]:[];
    if(!s && this.owner==='guest' && this.context){
      const legacy=await new AppearanceStore().open(this.context);
      this.preferences.themeId=legacy.themeId;
      this.preferences.clearGlass=legacy.clearGlass;
      this.preferences.reduceMotion=legacy.reduceMotion;
    }
    this.palette=themeById(this.preferences.themeId);
    this.daily=fortune(this.owner);
    this.revealed=(await this.repo.readValue('fortune'))===dayKey();
    this.applyMode();
    this.applyChrome();
  }
  private async reload(): Promise<void> {
    const all=await this.repo.tasks(true);
    this.tasks=all.filter((t:TaskRecord)=>t.status!=='已删除');
    this.deleted=all.filter((t:TaskRecord)=>t.status==='已删除');
    if(this.screen==='search'){await this.loadSearchSources();}
    if(this.screen==='work-overview'){await this.refreshWorkOverview();}
  }
  private refreshPlannerTime(): void {
    if(this.screen==='reminders'){this.reminderNow=Date.now();}
    if(this.screen==='work-overview'){this.refreshWorkOverview();}
  }
  private async refreshWorkOverview(): Promise<void> {
    const owner=this.owner;
    const campus=this.campusCache.owner===owner?this.campusCache:new CampusCache();
    try{
      const sources=campus.assignments.length||campus.exams.length?await this.repo.sources():[];
      if(owner===this.owner&&this.screen==='work-overview'){
        this.planner=workOverview(this.tasks,campus,sources,Date.now());
      }
    }catch(e){
      if(owner===this.owner&&this.screen==='work-overview'){
        this.planner=workOverview(this.tasks,new CampusCache(),[],Date.now());
        this.fail(e);
      }
    }
  }
  private openWorkOverview(): void {
    this.planner=new WorkOverview();
    this.plannerFilter='未来48小时';
    this.screen='work-overview';
    this.refreshWorkOverview();
  }
  private plannerItems(): OverviewItem[] {
    switch(this.plannerFilter){
      case '未来48小时': return this.planner.soon;
      case '逾期未交': return this.planner.overdue;
      case '已完成': return this.planner.completed;
      case '近期考试': return this.planner.exams;
      default: return this.planner.other;
    }
  }
  private async refreshPermissions(): Promise<void> {
    try{
      this.permission=await this.permissions.read();
    }
    catch(e){
      this.fail(e);
    }
  }
  private async openPermissionSettings(camera: boolean = false): Promise<void> {
    if (!this.context) {
      return;
    }
    try {
      if (camera) {
        await this.permissions.manageCamera(this.context, this.permission.camera);
        await this.refreshPermissions();
      } else {
        await this.permissions.settings(this.context);
      }
    } catch (_) {
      this.toast('无法跳转，请打开系统设置 → 应用和元服务 → 截图成事 → 权限');
    }
  }
  private async openNotificationSettings(): Promise<void> {
    if(!this.context){return;}
    try{
      await this.permissions.notificationSettings(this.context);
    }catch(_){
      await this.openPermissionSettings();
    }finally{
      await this.refreshPermissions();
    }
  }
  private applyMode(): void {
    if(this.context){
      this.context.getApplicationContext().setColorMode(this.preferences.mode==='system'?ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET:this.preferences.mode==='night'?ConfigurationConstant.ColorMode.COLOR_MODE_DARK:ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
    }
  }
  private async saveSettings(): Promise<void> {
    this.getUIContext().animateTo({duration:this.preferences.reduceMotion?0:650,curve:Curve.EaseInOut},()=>{this.palette=themeById(this.preferences.themeId);});
    this.applyChrome();
    try{
      await this.repo.writeValue('settings',JSON.stringify(this.preferences));
    }
    catch(e){
      this.fail(e);
    }
  }
  private changeMode(mode: string): void {
    const p=JSON.parse(JSON.stringify(this.preferences)) as Preferences;
    p.mode=mode;
    this.getUIContext().animateTo({duration:this.preferences.reduceMotion?0:650,curve:Curve.EaseInOut},()=>{this.preferences=p;});
    this.applyMode();
    this.saveSettings();
  }
  private async saveFun(): Promise<void> {
    const owner=this.owner,value=JSON.stringify(this.companion);
    this.funWrites=this.funWrites.catch(()=>{}).then(async()=>{if(owner!==this.owner){throw new Error('账号已切换，本次操作未写入其他账号');}await this.repo.writeValue('fun',value);});
    await this.funWrites;
  }
  private async commitGarden(next: GardenState): Promise<void> {
    if(this.busy){return;}const before=this.companion,owner=this.owner;
    this.companion=next;
    try{await this.saveFun();}catch(e){if(owner===this.owner&&this.companion===next){this.companion=before;}this.fail(e);}
  }
  private selectTab(index: number): void {
    this.swiper.changeIndex(index,!this.preferences.reduceMotion);
  }
  private days(): string[] {
    const d=new Date(this.selectedDay+'T12:00:00');
    d.setDate(d.getDate()-(d.getDay()+6)%7);
    const out:string[]=[];
    for(let i=0;
    i<7;
    i++){
      out.push(dayKey(d.getTime()));
      d.setDate(d.getDate()+1);
    }
    return out;
  }
  private pickDate(): void {
    DatePickerDialog.show({
      selected:new Date(this.selectedDay+'T12:00:00'),onDateAccept:(date:Date)=>{
        this.selectedDay=dayKey(date.getTime());
      }
    });
  }
  private moveWeek(delta: number): void {
    const d=new Date(this.selectedDay+'T12:00:00');
    d.setDate(d.getDate()+delta*7);
    this.selectedDay=dayKey(d.getTime());
  }
  private refreshAgenda(): void {
    this.taskData.replace(this.dayTasks());
    this.overview=agendaSummary(this.tasks,this.selectedDay,this.showUndated);
    this.undatedCount=tasksForDay(this.tasks,this.selectedDay,'','全部',true).length;
    this.markedDays=Array.from(new Set(this.tasks.filter((task:TaskRecord)=>task.status!=='已取消'&&task.status!=='已删除')
      .map((task:TaskRecord)=>scheduleDay(task)).filter((date:string)=>!!date)));
  }
  private openSearch(): void {
    this.searchReturn=this.screen;
    this.query='';
    this.searchHits=[];
    this.searchLimit=40;
    this.screen='search';
    this.loadSearchSources();
  }
  private leaveSearch(): void {
    this.searchSequence++;
    clearTimeout(this.queryTimer);
    this.searchSources=[];
    this.searchHits=[];
    this.query='';
    this.screen=this.searchReturn;
  }
  private async loadSearchSources(): Promise<void> {
    const sequence=++this.searchSequence,owner=this.owner;
    this.searchSources=[];
    this.searchLoading=true;
    this.searchFailed=false;
    try {
      const sources=await this.repo.sources();
      if(sequence!==this.searchSequence||owner!==this.owner){return;}
      this.searchSources=sources;
    } catch (_) {
      if(sequence===this.searchSequence&&owner===this.owner){this.searchFailed=true;}
    } finally {
      if(sequence===this.searchSequence&&owner===this.owner){
        this.searchLoading=false;
        this.refreshSearch();
      }
    }
  }
  private refreshSearch(): void {
    clearTimeout(this.queryTimer);
    if(this.screen==='search'){
      this.searchHits=findTasks(this.tasks,this.searchSources,this.query);
    }
  }
  private search(value:string): void {
    this.query=value;
    this.searchLimit=40;
    clearTimeout(this.queryTimer);
    if(!value.trim()){this.searchHits=[];return;}
    this.queryTimer=setTimeout(()=>{this.refreshSearch();},160);
  }
  private dayTasks(): TaskRecord[] {
    if(this.category==='已提交'){return this.tasks.filter((t:TaskRecord)=>t.type==='作业'&&t.status==='已完成').slice().sort((a:TaskRecord,b:TaskRecord)=>b.updatedAt-a.updatedAt);}
    return tasksForDay(this.tasks,this.selectedDay,'',this.category,this.showUndated);
  }
  private openSheet(mode: string,full: boolean=false): void {
    this.sheetMode=mode;
    this.sheetHeight=Math.round(this.baseHeight*(mode==='import'?0.62:full?0.92:0.56));
    this.sheetOpen=true;
  }
  private closeSheet(): void {
    if(this.busy){
      this.toast('正在处理，请稍候');
      return;
    }
    if(this.sheetMode==='batchEdit'||(this.sheetMode==='original'&&this.recordReturn==='batch')){
      this.sheetMode='batch';
      return;
    }
    if(this.sheetMode==='merge'&&this.screenshotChangeKeys.length){
      this.screenshotChangeKeys=[];
      this.sheetMode='screenshot-links';
      return;
    }
    if(this.sheetMode==='screenshot-links'&&this.linkFromBatch){
      this.sheetMode='batch';
      return;
    }
    if(!this.dirty){
      this.sheetOpen=false;
      return;
    }
    if(this.confirmOpen){
      return;
    }
    this.confirmOpen=true;
    this.getUIContext().getPromptAction().showDialog({
      title:'放弃未保存的修改？',message:'已保存的日程不受影响。',buttons:[{
        text:'继续编辑',color:this.accent()
      },{
        text:'放弃',color:'#A74F47'
      }]
    }).then((r)=>{
      if(r.index===1){
        this.discardSheet();
      }
    }).finally(()=>{
      this.confirmOpen=false;
    });
  }
  private async discardSheet(): Promise<void> {
    if(this.sheetMode==='profile'||this.sheetMode==='water'){
      await this.loadAccount();
    }
    this.dirty=false;
    this.sheetOpen=false;
  }
  private edit(t: TaskRecord): void {
    this.screenshotChangeKeys=[];
    this.draft=cloneTask(t);
    this.active=new SourceRecord();
    this.original=new TaskRecord();
    this.warnings=[];
    this.pending=[];
    this.history=[];
    this.transcript='';
    this.dirty=false;
    this.recordReturn='edit';
    this.openSheet('edit',true);
  }
  private viewTask(t: TaskRecord): void {
    this.screenshotChangeKeys=[];
    this.draft=cloneTask(t);
    this.active=new SourceRecord();
    this.original=new TaskRecord();
    this.transcript='';
    this.pending=[];
    this.history=[];
    this.warnings=[];
    this.dirty=false;
    this.recordReturn='detail';
    this.openSheet('detail',true);
  }
  private requestDelete(t: TaskRecord): void {
    if(this.busy){return;}
    this.getUIContext().getPromptAction().showDialog({
      title:'将日程移入回收站？',message:t.title,buttons:[{text:'保留',color:this.accent()},{text:'移入回收站',color:this.dark()?'#EEAB9A':'#A34B40'}]
    }).then((result)=>{if(result.index===1){this.status(t,'已删除');}}).catch((e:Error)=>this.fail(e));
  }
  private newSchedule(): void {
    this.edit(new TaskRecord());
    this.draft.date=this.selectedDay;
    this.draft.reminderMinutes=this.preferences.reminderMinutes;
  }
  private update(key: string,value: string): void {
    if(fieldValue(this.draft,key)===value){return;}
    const t=cloneTask(this.draft);
    setField(t,key,value);
    this.draft=t;
    this.dirty=true;
  }
  private receiveSharedImage(): void {
    if(!this.ready){return;}
    if(this.sharedImage.error){
      const message=this.sharedImage.error;
      this.sharedImage=new SharedImageRequest();
      this.toast(message);
      return;
    }
    if(!this.sharedImage.uri){return;}
    if(this.busy||this.dirty||this.sheetOpen||this.campusAuth||this.screen==='camera'){
      this.toast('截图已接收，完成当前操作后可在录入页打开');
      return;
    }
    this.importSharedImage();
  }
  private async importSharedImage(): Promise<void> {
    if(this.busy||this.dirty||this.campusAuth||!this.sharedImage.uri){return;}
    const uri=this.sharedImage.uri;
    this.sharedImage=new SharedImageRequest();
    if(this.screen==='search'){this.leaveSearch();}
    this.selectTab(0);
    await this.consume(uri,'share');
  }
  private async importFrom(kind: string): Promise<void> {
    if(this.busy||!this.images||!this.documents){
      return;
    }
    if(kind==='camera'){
      if(!this.context){
        return;
      }
      try{
        await this.permissions.camera(this.context);
        this.sheetOpen=false;
        this.screen='camera';
      }
      catch(e){
        this.fail(e);
      }
      return;
    }
    this.busy=true;
    try{
      const uri=kind==='album'?await this.images.choose():await this.documents.choose();
      if(uri){
        await this.consume(uri,kind);
      }
    }
    catch(e){
      this.fail(e);
    }
    finally{
      this.busy=false;
      await this.refreshPermissions();
    }
  }
  private async consume(uri: string, kind: string='camera'): Promise<void> {
    if(!this.images||!this.documents){
      return;
    }
    this.busy=true;
    this.sheetOpen=false;
    this.screen='home';
    this.message='正在读取文件';
    try{
      let source=kind==='file'?await this.documents.read(uri):await this.images.importUri(uri);
      const old=await this.repo.byHash(source.hash);
      if(old){
        this.images.remove(source);
        source=old;
        const linked=this.tasks.filter((t:TaskRecord)=>t.sourceIds.includes(old.id));
        if(linked.length){
          this.matched=linked;
          this.dirty=false;
          this.openSheet('duplicates',true);
          this.toast('这份文件已经录入，请打开已有日程');
          return;
        }
        if(this.deleted.some((t:TaskRecord)=>t.sourceIds.includes(old.id))){
          this.screen='recycle';
          this.toast('这份文件对应的日程在回收站');
          return;
        }
      }
      if(source.ocrState!=='recognized'){
        await this.recognition.run(source,(stage:string)=>{
          this.message=stage;
        });
      }
      await this.repo.putSource(source);
      this.active=source;
      this.transcript=source.lines.map((l:OcrLine)=>l.text).join('\n');
      if(this.transcript.includes('BEGIN:VCALENDAR')){
        this.courses=parseIcs(this.transcript);
        await this.repo.writeValue('courses',JSON.stringify(this.courses));
        this.screen='courses';
        this.toast('已导入 '+this.courses.length+' 节课');
      }
      else{
        await this.analyze();
        if(source.error){
          this.warnings=[source.error,...this.warnings];
        }
      }
    }
    catch(e){
      this.fail(e);
    }
    finally{
      this.busy=false;
    }
  }
  private async analyze(campusHeading: string=''): Promise<void> {
    this.busy=true;
    try{
      if(!this.active.id && this.documents && this.transcript.trim()){
        const source=await this.documents.fromText(this.transcript);
        const old=await this.repo.byHash(source.hash);
        if(old && this.images){
          this.images.remove(source);
          this.active=old;
          const linked=this.tasks.filter((t:TaskRecord)=>t.sourceIds.includes(old.id));
          if(linked.length){
            this.matched=linked;
            this.dirty=false;
            this.openSheet('duplicates',true);
            return;
          }
        }
        else{
          this.active=source;
          await this.repo.putSource(source);
        }
      }
      const sourceText=this.active.lines.map((line:OcrLine)=>line.text).join('\n');
      const fromImage=this.active.mode==='system'||this.active.mode==='offline';
      const screenshotLines=sourceText===this.transcript?this.active.lines
        :this.transcript.split('\n').map((value:string,index:number)=>new OcrLine('text_'+index,value));
      const screenshot=fromImage&&!campusHeading?screenshotCandidates(screenshotLines,this.active.createdAt):null;
      const r=screenshot??await analyzeAsync(this.engine,this.transcript);
      if(campusHeading && r.tasks.length===1){r.tasks[0].title=campusHeading;}
      this.pending=screenshot?r.tasks:r.tasks.map((t:TaskRecord)=>taskPresentation(t,r.tasks.length===1?this.transcript:t.notes||t.title));
      this.pendingIndex=0;
      this.warnings=r.warnings;
      this.original=new TaskRecord();
      this.batchSelected=[];
      this.batchSaved=[];
      this.batchNotice='';
      this.screenshotLinks=[];
      this.linkedRows=[];
      this.screenshotChangeKeys=[];
      if(!this.pending.length){
        this.draft=new TaskRecord();
        this.matched=[];
        this.openSheet('text',true);
        this.toast('没有读到可整理的事项，请核对原文');
        return;
      }
      if(fromImage&&!campusHeading&&this.active.id){
        const originals=await this.repo.sources();
        const evidence=originals.find((source:SourceRecord)=>source.id===this.active.id)||this.active;
        const reviewSource=new SourceRecord();
        reviewSource.id=evidence.id;
        reviewSource.ownerId=evidence.ownerId;
        reviewSource.createdAt=evidence.createdAt;
        reviewSource.lines=screenshotLines;
        this.screenshotLinks=this.pending.map((task:TaskRecord)=>reviewScreenshot(task,reviewSource,this.tasks,originals,this.pending.length===1));
      }
      if(fromImage&&!campusHeading&&this.pending.length>1){
        this.pending=this.pending.map((task:TaskRecord)=>{
          const next=cloneTask(task);
          next.reminderMinutes=this.preferences.reminderMinutes;
          return next;
        });
        this.batchSelected=this.pending.map((_task:TaskRecord,index:number)=>index)
          .filter((index:number)=>!this.screenshotLinks[index]?.length);
        this.batchWarnings=r.warnings;
        this.matched=[];
        this.dirty=true;
        this.openSheet('batch',true);
        return;
      }
      this.draft=cloneTask(this.pending[0]);
      this.draft.reminderMinutes=this.preferences.reminderMinutes;
      if(this.screenshotLinks[0]?.length){
        this.matched=[];
        this.linkFromBatch=false;
        this.dirty=true;
        this.openSheet('screenshot-links',true);
        return;
      }
      const evidence=new SourceRecord();
      evidence.id=this.active.id;
      evidence.lines=this.transcript.split('\n').map((v:string,i:number)=>new OcrLine('input_'+i,v));
      this.matched=rankMatches(this.draft,this.tasks,evidence).filter((m)=>!m.alreadyLinked).slice(0,3).map((m)=>m.task);
      this.dirty=true;
      this.openSheet('edit',true);
    }
    catch(e){
      this.fail(e);
    }
    finally{
      this.busy=false;
    }
  }
  private chooseUpdate(t: TaskRecord): void {
    this.screenshotChangeKeys=[];
    this.original=cloneTask(t);
    const fromImage=['offline','system'].includes(this.active.mode);
    this.selectedKeys=FIELD_KEYS.filter((k:string)=>!!fieldValue(this.draft,k)&&fieldValue(this.draft,k)!==fieldValue(t,k)&&
      k!=='context'&&k!=='status'&&(!fromImage||k!=='notes'));
    if(updateIntent(this.transcript)==='取消'){
      this.draft.status='已取消';
      this.selectedKeys.push('status');
    }
    this.openSheet('merge',true);
  }
  private openScreenshotLinks(index: number): void {
    this.pendingIndex=index;
    this.linkFromBatch=true;
    this.openSheet('screenshot-links',true);
  }
  private newFromScreenshot(): void {
    this.original=new TaskRecord();
    this.screenshotChangeKeys=[];
    this.draft=cloneTask(this.pending[this.pendingIndex]);
    this.draft.reminderMinutes=this.preferences.reminderMinutes;
    this.matched=[];
    this.sheetMode='edit';
  }
  private reviewScreenshotChange(link: ScreenshotLink): void {
    this.original=cloneTask(link.task);
    this.draft=cloneTask(link.change.fields);
    this.screenshotChangeKeys=[...link.change.keys];
    this.selectedKeys=[...link.change.keys];
    this.openSheet('merge',true);
  }
  private async attachScreenshot(link: ScreenshotLink): Promise<void> {
    if(this.busy||!this.active.id){return;}
    this.busy=true;
    this.message='正在关联截图';
    try{
      const saved=await this.repo.attachSource(link.task,this.active.id);
      await this.reload();
      if(this.linkFromBatch){
        this.linkedRows=[...this.linkedRows,this.pendingIndex];
        this.batchSelected=this.batchSelected.filter((index:number)=>index!==this.pendingIndex);
        this.sheetMode='batch';
      }else{
        this.viewTask(saved);
      }
      this.toast('已关联原图');
    }catch(e){
      this.fail(e);
    }finally{
      this.busy=false;
    }
  }
  private preparedTask(task: TaskRecord): TaskRecord {
    const next=cloneTask(task);
    next.title=next.title.trim();
    if(next.type==='作业'){next.location='';next.destination='';}
    return next;
  }
  private selectBatchItem(index: number, checked: boolean): void {
    if(this.busy||this.linkedRows.includes(index)||this.batchSelected.includes(index)===checked){return;}
    this.batchSelected=checked?[...this.batchSelected,index]:this.batchSelected.filter((value:number)=>value!==index);
    this.batchNotice='';
  }
  private editBatchItem(index: number): void {
    if(this.busy){return;}
    this.pendingIndex=index;
    this.draft=cloneTask(this.pending[index]);
    this.warnings=[];
    this.sheetMode='batchEdit';
  }
  private applyBatchItem(): void {
    const next=this.preparedTask(this.draft);
    this.warnings=validateTask(next);
    if(this.warnings.length){return;}
    this.pending=this.pending.map((item:TaskRecord,index:number)=>index===this.pendingIndex?next:item);
    this.screenshotLinks=this.screenshotLinks.map((links:ScreenshotLink[],index:number)=>
      index===this.pendingIndex?[]:links);
    this.batchNotice='';
    this.sheetMode='batch';
  }
  private async saveBatch(): Promise<void> {
    if(this.busy||!this.batchSelected.length){return;}
    const selected: TaskRecord[]=[];
    const conflicts: string[]=[];
    for(let i=0;i<this.pending.length;i++){
      if(!this.batchSelected.includes(i)){continue;}
      const next=this.preparedTask(this.pending[i]);
      const errors=validateTask(next);
      if(errors.length){
        this.editBatchItem(i);
        this.warnings=errors;
        return;
      }
      for(const other of schedulingConflicts(next,[...this.tasks,...selected],this.courses,this.campusCache)){
        conflicts.push(next.title+' ↔ '+this.conflictLabel(other));
      }
      selected.push(next);
    }
    this.busy=true;
    this.message='正在保存所选事项';
    try{
      if(conflicts.length){
        const answer=await this.getUIContext().getPromptAction().showDialog({
          title:'所选事项有时间重叠',message:conflicts.slice(0,5).join('\n')+(conflicts.length>5?'\n另有 '+(conflicts.length-5)+' 处重叠':''),
          buttons:[{text:'返回核对',color:this.accent()},{text:'仍然保存',color:this.accent()}]
        });
        if(answer.index!==1){return;}
      }
      this.batchSaved=await this.repo.saveImportBatch(selected,this.active);
      this.dirty=false;
      this.sheetMode='batchSaved';
      this.batchNotice='';
      const date=this.batchSaved[0].deadline.slice(0,10)||this.batchSaved[0].date;
      if(date.length===10){this.selectedDay=date;}
      this.batchSaved=await this.syncBatchReminders(this.batchSaved,false);
      await this.reload();
    }
    catch(e){
      this.fail(e);
    }
    finally{
      this.busy=false;
    }
  }
  private async undoBatch(): Promise<void> {
    if(this.busy||!this.batchSaved.length){return;}
    this.busy=true;
    this.message='正在撤销本次导入';
    try{
      const removed=await this.repo.undoImportBatch(this.batchSaved);
      this.batchSaved=[];
      this.batchNotice='已撤销 '+removed.length+' 条，事项可在回收站恢复';
      this.dirty=true;
      this.sheetMode='batch';
      await this.syncBatchReminders(removed,true);
      await this.reload();
    }
    catch(e){
      this.fail(e);
    }
    finally{
      this.busy=false;
    }
  }
  private async syncBatchReminders(tasks: TaskRecord[], undo: boolean): Promise<TaskRecord[]> {
    const updated: TaskRecord[]=[];
    let failures=0;
    for(const task of tasks){
      try{
        const result=task.reminderId===-1&&(undo||!this.preferences.notifications)?task:await this.syncReminder(task);
        updated.push(result);
        if(/失败/.test(result.reminderState)){failures++;}
      }
      catch(_){
        updated.push(task);
        failures++;
      }
    }
    if(failures){
      this.batchNotice+=(this.batchNotice?'。':'')+failures+' 条系统提醒'+(undo?'取消':'登记')+'异常，请检查提醒状态';
    }
    return updated;
  }
  private async saveDraft(confirmed: boolean=false): Promise<void> {
    if(this.busy||!this.context||(this.screenshotChangeKeys.length>0&&!this.selectedKeys.length)){
      return;
    }
    let t=this.preparedTask(this.original.id?mergeUpdate(this.original,this.draft,this.selectedKeys):this.draft);
    const errors=validateTask(t);
    if(errors.length){
      this.warnings=errors;
      return;
    }
    const conflicts=schedulingConflicts(t,this.tasks,this.courses,this.campusCache);
    if(conflicts.length&&!confirmed){
      const r=await this.getUIContext().getPromptAction().showDialog({
        title:'时间重叠',message:conflicts.slice(0,5).map((v:TaskRecord)=>this.conflictLabel(v)).join('\n')+
          (conflicts.length>5?'\n另有 '+(conflicts.length-5)+' 处重叠':''),buttons:[{
          text:'继续编辑',color:this.accent()
        },{
          text:'仍然保存',color:this.accent()
        }]
      });
      if(r.index===1){
        this.saveDraft(true);
      }
      return;
    }
    this.busy=true;
    try{
      const action=this.screenshotChangeKeys.length?'按截图通知变更':this.original.id?'按通知'+updateIntent(this.transcript):t.id?'编辑日程':'新建日程';
      t=await this.repo.saveTask(t,action,this.active.id?this.active:null);
      if(!this.screenshotChangeKeys.length||this.selectedKeys.some((key:string)=>['date','startTime','endTime','deadline','location'].includes(key))){
        t=await this.syncReminder(t);
      }
      const date=t.deadline.slice(0,10)||t.date;
      if(date.length===10){this.selectedDay=date;}
      this.companion=rewardTask(this.companion,t);
      await this.saveFun();
      await this.reload();
      if(this.pendingIndex+1<this.pending.length){
        this.pendingIndex++;
        this.draft=cloneTask(this.pending[this.pendingIndex]);
        this.original=new TaskRecord();
        this.matched=[];
        this.warnings=[];
        this.toast('已保存，继续下一条');
      }
      else{
        this.dirty=false;
        this.sheetOpen=false;
        this.screenshotChangeKeys=[];
        this.toast('已保存');
      }
    }
    catch(e){
      this.fail(e);
    }
    finally{
      this.busy=false;
    }
  }
  private conflictLabel(task: TaskRecord): string {
    return task.type+' · '+task.title+'\n'+task.date+' '+task.startTime+(task.endTime?'–'+task.endTime:'')+
      (task.location?' · '+task.location:'');
  }
  private async syncReminder(t: TaskRecord): Promise<TaskRecord> {
    if(!this.context){
      return t;
    }
    const old=t.reminderId,at=plannedReminderAt(t,this.preferences.reminderMinutes);
    const stale=staleReminderId(t);
    if(stale!==-1&&stale!==old){
      try{
        await this.reminders.cancel(stale);
      }catch(_){
        return t;
      }
    }
    const reason=reminderUnavailable(t,this.preferences.notifications,this.preferences.reminderMinutes,Date.now());
    let next=cloneTask(t);
    next.reminderId=-1;
    next.reminderAt=0;
    if(reason){
      try{
        await this.reminders.cancel(old);
        next.reminderState=this.preferences.notifications&&t.status==='待办'?reason:'未设置';
      }
      catch(e){
        next.reminderId=old;
        next.reminderAt=t.reminderAt;
        next.reminderState='取消失败：'+(e as Error).message;
      }
      return await this.repo.saveTask(next,'更新系统提醒状态');
    }
    let id=-1;
    try{
      id=await this.reminders.publish(t,at,this.context);
      next.reminderId=id;
      next.reminderAt=at;
      next.reminderState=id<=-2?'已登记至系统日历':'已登记';
      next=await this.repo.saveTask(next,'登记系统提醒');
    }
    catch(e){
      if(id!==-1){
        try{
          await this.reminders.cancel(id);
        }
        catch(_){
        }
      }
      next=cloneTask(t);
      next.reminderState='登记失败：'+(e as Error).message;
      next=await this.repo.saveTask(next,'提醒登记失败');
      this.toast(next.reminderState);
      return next;
    }
    if(old!==-1&&old!==id){
      try{
        await this.reminders.cancel(old);
      }
      catch(e){
        next.reminderState='新提醒已登记，旧提醒取消失败：'+old;
        next=await this.repo.saveTask(next,'旧提醒取消失败');
        this.toast('请检查系统旧提醒 '+old);
      }
    }
    return next;
  }
  private async status(t: TaskRecord,value: string): Promise<void> {
    if(this.busy){
      return;
    }
    this.busy=true;
    try{
      const n=cloneTask(t);
      n.status=value;
      if(n.type==='作业'){n.submissionState=value==='已完成'?'local-submitted':'local-pending';}
      const saved=await this.syncReminder(await this.repo.saveTask(n,value));
      this.companion=rewardTask(this.companion,saved);
      await this.saveFun();
      await this.reload();
      this.dirty=false;
      this.sheetOpen=false;
      this.toast(value==='已删除'?'已移入回收站':'已更新');
    }
    catch(e){
      this.fail(e);
    }
    finally{
      this.busy=false;
    }
  }
  private async showHistory(): Promise<void> {
    try{
      this.recordReturn=this.sheetMode==='detail'?'detail':'edit';
      this.history=(await this.repo.history(this.draft.id)).filter((h:HistoryRecord)=>!['更新系统提醒状态','登记系统提醒','提醒登记失败','旧提醒取消失败'].includes(h.action));
      this.sheetHeight=Math.round(this.baseHeight*0.92);
      this.sheetMode='history';
    }
    catch(e){
      this.fail(e);
    }
  }
  private async restore(h: HistoryRecord): Promise<void> {
    if(this.busy){
      return;
    }
    this.busy=true;
    try{
      const t=this.tasks.find((v:TaskRecord)=>v.id===h.taskId)||this.deleted.find((v:TaskRecord)=>v.id===h.taskId);
      if(!t){
        return;
      }
      const saved=await this.repo.restore(t,h.id);
      this.draft=await this.syncReminder(saved);
      await this.reload();
      this.sheetMode='edit';
      this.dirty=false;
      this.toast('已恢复，恢复操作也保留在历史中');
    }
    catch(e){
      this.fail(e);
    }
    finally{
      this.busy=false;
    }
  }
  private async recover(t: TaskRecord): Promise<void> {
    if(this.busy){
      return;
    }
    this.busy=true;
    try{
      await this.syncReminder(await this.repo.recover(t));
      await this.reload();
      this.toast('已恢复');
    }
    catch(e){
      this.fail(e);
    }
    finally{
      this.busy=false;
    }
  }
  private async draw(): Promise<void> {
    if(this.revealed){
      return;
    }
    this.getUIContext().animateTo({
      duration:this.preferences.reduceMotion?0:180,curve:Curve.EaseOut
    },()=>{
      this.revealed=true;
    });
    await this.repo.writeValue('fortune',dayKey());
  }
  private async drink(ml: number): Promise<void> {
    if(this.busy){
      return;
    }
    this.busy=true;
    try{
      this.companion=recordWater(this.companion,ml,Date.now());
      await this.saveFun();
      this.toast('已记录 '+ml+' mL');
    }
    catch(e){
      this.fail(e);
    }
    finally{
      this.busy=false;
    }
  }
  private async removeDrink(id: string): Promise<void> {
    this.companion.drinks=this.companion.drinks.filter((d:Drink)=>d.id!==id);
    this.companion=JSON.parse(JSON.stringify(this.companion)) as GardenState;
    await this.saveFun();
  }
  private async stroke(): Promise<void> {
    const key=dayKey();
    if(!this.companion.strokes.includes(key)){
      this.companion.strokes.push(key);
      await this.saveFun();
    }
    this.getUIContext().animateTo({
      duration:130
    },()=>{
      this.petScale=1.06;
    });
    setTimeout(()=>{
      this.getUIContext().animateTo({
        duration:220,curve:Curve.EaseOut
      },()=>{
        this.petScale=1;
      });
    },150);
  }
  private pastDay(days: number): string {
    const d=new Date();
    d.setDate(d.getDate()-days);
    return dayKey(d.getTime());
  }
  private autoWaterReminders(): void {
    if(!this.ready||this.busy||this.campusSyncing||!this.context||!this.companion.waterReminder||!this.permission.notifications){return;}
    const now=Date.now();if(this.companion.waterScheduledUntil>now+4*3600000||now-this.companion.waterRenewAttempt<3600000){return;}
    this.waterReminders(true);
  }
  private async waterReminders(silent: boolean=false): Promise<void> {
    if(!this.context||this.busy){
      return;
    }
    this.busy=true;
    try{
      await this.funWrites;this.companion.waterRenewAttempt=Date.now();
      const times=gardenReminderTimes(this.companion,Date.now());
      for(const id of this.companion.waterReminderIds){
        await this.reminders.cancel(id);
      }
      this.companion.waterReminderIds=[];this.companion.waterScheduledUntil=0;
      for(const at of times){
        const t=new TaskRecord();
        t.title='喝点水，休息一下';
        t.location='记录今天的饮水量';
        this.companion.waterReminderIds.push(await this.reminders.publish(t,at,this.context));this.companion.waterScheduledUntil=at;
      }
      await this.saveFun();
      if(!silent){this.toast('已登记 '+this.companion.waterReminderIds.length+' 条喝水提醒，打开应用会自动续订');}
    }
    catch(e){
      await this.saveFun();
      this.fail(e);
    }
    finally{
      this.busy=false;
      await this.refreshPermissions();
    }
  }
  private async notificationToggle(value: boolean): Promise<void> {
    if(!this.context||this.busy){
      return;
    }
    this.busy=true;
    try{
      if(value&&!await this.permissions.notifications(this.context)){
        throw new Error('系统通知尚未允许');
      }
      this.preferences.notifications=value;
      this.preferences=JSON.parse(JSON.stringify(this.preferences)) as Preferences;
      await this.saveSettings();
      for(const t of this.tasks.filter((v:TaskRecord)=>v.status==='待办')){
        await this.syncReminder(t);
      }
      this.reminderNow=Date.now();
      await this.reload();
    }
    catch(e){
      this.fail(e);
    }
    finally{
      this.busy=false;
      await this.refreshPermissions();
    }
  }
  private openReminders(): void {
    this.reminderSummary='';
    this.reminderNow=Date.now();
    this.screen='reminders';
    this.refreshPermissions();
  }
  private reminderRows(): TaskRecord[] {
    return [...this.tasks,...this.deleted].filter(t=>t.status==='待办'||/取消失败/.test(t.reminderState))
      .sort((a,b)=>Number(/失败/.test(b.reminderState))-Number(/失败/.test(a.reminderState))||
        (plannedReminderAt(a,this.preferences.reminderMinutes)||Infinity)-(plannedReminderAt(b,this.preferences.reminderMinutes)||Infinity));
  }
  private canRetry(t: TaskRecord): boolean {
    return canRetryReminder(t,this.preferences.notifications,this.permission.notifications,
      this.preferences.reminderMinutes,this.reminderNow);
  }
  private async retryReminders(id: string=''): Promise<void> {
    if(this.busy||!this.context){return;}
    this.busy=true;
    this.message='正在重试提醒';
    try{
      this.reminderNow=Date.now();
      await this.refreshPermissions();
      const retry=this.reminderRows().filter(t=>(!id||t.id===id)&&this.canRetry(t));
      if(!retry.length){
        this.reminderSummary='当前没有可重试的提醒';
        return;
      }
      let succeeded=0;
      for(const task of retry){
        try{
          const saved=await this.syncReminder(task);
          if(!/失败/.test(saved.reminderState)){succeeded++;}
        }catch(e){
          this.fail(e);
        }
      }
      this.reminderSummary='成功 '+succeeded+' 条'+(succeeded<retry.length?' · '+(retry.length-succeeded)+' 条仍需处理':'');
      await this.reload();
    }catch(e){
      this.fail(e);
    }finally{
      this.busy=false;
      this.reminderNow=Date.now();
      await this.refreshPermissions();
    }
  }
  private async logout(): Promise<void> {
    if(this.busy){
      return;
    }
    this.cancelCampusSync();
    this.busy=true;
    try{
      for(const t of this.tasks){
        await this.reminders.cancel(t.reminderId);
      }
      for(const id of this.companion.waterReminderIds){
        await this.reminders.cancel(id);
      }
      const test=await this.repo.readValue('testReminder');
      if(test){
        await this.reminders.cancel(Number(test));
        await this.repo.writeValue('testReminder','');
      }
      await this.funWrites;
      if(this.owner!==DEMO_OWNER){webview.WebCookieManager.clearAllCookiesSync();}
      this.campusSessionOwner='';
      this.campusStudent='';
      this.campusText='';
      this.campusCourses=[];
      this.owner='guest';
      this.repo.setOwner('guest');
      await this.repo.setDeviceValue('activeOwner','guest');
      await this.loadAccount();
      await this.reload();
      this.screen='home';
      this.toast('已退出，原账号数据保留并隔离');
    }
    catch(e){
      this.fail(e);
    }
    finally{
      this.busy=false;
    }
  }
  private async clearLocalData(): Promise<void> {
    if(this.busy||this.confirmOpen) {return;}
    this.confirmOpen=true;
    try {
      const answer=await this.getUIContext().getPromptAction().showDialog({
        title:'清除全部本机个人数据？',
        message:'不可撤销。将清除本应用所有本机账号的日程、回收站、导入副本、校园缓存、登录状态、个人资料、饮水与养成记录，并清理本应用登记的提醒。不会删除学校服务器记录、相册原图或导出副本。完成后应用将关闭，重新打开为全新状态。',
        buttons:[{text:'保留数据',color:this.accent()},{text:'清除并退出',color:'#A34B40'}]
      });
      if(answer.index!==1||this.busy||!this.context) {return;}
      this.busy=true;
      clearTimeout(this.queryTimer);
      await resetLocalData({
        stopWork:async()=>{this.cancelCampusSync();this.sheetOpen=false;await this.funWrites;},
        clearReminders:async()=>{await this.reminders.clearForReset(await this.repo.hasCalendarReminders());},
        clearWeb:async()=>{webview.WebCookieManager.clearAllCookiesSync();webview.WebStorage.deleteAllData();},
        clearApplication:async()=>{if(!this.context){throw new Error('应用尚未初始化');}await this.context.getApplicationContext().clearUpApplicationData();}
      });
    } catch(e) {this.fail(new Error('清理未完成：'+(e as Error).message+'。部分提醒可能已取消，请重试；不会提示清理成功。'));}
    finally {this.busy=false;this.confirmOpen=false;}
  }
  private async reparseOriginal(): Promise<void> {
    const previous=cloneTask(this.draft);await this.analyze();
    if(previous.id){this.original=previous;this.selectedKeys=FIELD_KEYS.filter((k:string)=>k!=='status'&&k!=='context'&&fieldValue(this.draft,k)!==fieldValue(previous,k)&&!!fieldValue(this.draft,k));if(this.warnings.some((w:string)=>w.includes('候选截止'))){this.selectedKeys.push('startTime','endTime');}this.sheetMode='merge';}
  }
  private clearOriginalPreview(): void {
    if(this.sheetMode!=='original'||!this.sheetOpen){
      this.originalSequence++;
      this.originalPreview=undefined;
      this.originalPreviewError=false;
    }
  }
  private async showOriginal(sourceId: string=''): Promise<void> {
    const sequence=++this.originalSequence;
    this.originalPreview=undefined;
    this.originalPreviewError=false;
    try{
      this.recordReturn=this.sheetMode==='detail'?'detail':this.sheetMode==='batch'?'batch':'edit';
      this.sheetHeight=Math.round(this.baseHeight*0.92);
      if((sourceId||!this.active.id)&&this.draft.sourceIds.length){
        const linkedId=sourceId||this.draft.sourceIds[0];
        const source=(await this.repo.sources()).find((s:SourceRecord)=>s.id===linkedId&&this.draft.sourceIds.includes(s.id));
        if(sequence!==this.originalSequence||!this.sheetOpen){return;}
        if(source){
          this.active=source;
          this.transcript=source.lines.map((l:OcrLine)=>l.text).join('\n');
        }
      }
      this.sheetMode='original';
      if(this.images&&this.active.path&&['offline','system'].includes(this.active.mode)){
        try{
          const preview=await this.images.loadPreview(this.active.path,1600);
          if(sequence===this.originalSequence&&this.sheetMode==='original'&&this.sheetOpen){
            this.originalPreview=preview;
          }else{
            await preview.release();
          }
        }catch(_){
          if(sequence===this.originalSequence){this.originalPreviewError=true;}
        }
      }
    }
    catch(e){
      this.fail(e);
    }
  }
  private async testReminder(): Promise<void> {
    if(!this.context||this.busy){
      return;
    }
    this.busy=true;
    try{
      const task=new TaskRecord();
      task.title='后台提醒测试';
      task.notes='这是一条你手动发送的测试提醒';
      const at=Math.ceil((Date.now()+65000)/60000)*60000;
      const id=await this.reminders.publish(task,at,this.context);
      await this.repo.writeValue('testReminder',String(id));
      this.toast('已登记 '+new Date(at).toLocaleTimeString()+' 的测试提醒，可回桌面等待');
    }
    catch(e){
      this.fail(e);
    }
    finally{
      this.busy=false;
    }
  }
  private async chooseAvatar(): Promise<void> {
    if(!this.images||this.busy){
      return;
    }
    this.busy=true;
    try{
      const uri=await this.images.choose();
      if(uri){
        let source=await this.images.importUri(uri);
        let avatarImage: image.PixelMap;
        try {
          avatarImage = await this.images.loadPreview(source.path,256);
        } catch (error) {
          this.images.remove(source);
          throw new Error((error as Error).message);
        }
        const old=await this.repo.byHash(source.hash);
        if(old&&fileIo.accessSync(old.path)){
          this.images.remove(source);
          source=old;
        }
        else{
          try {
            if(old) {
              old.path=source.path;
              await this.repo.putSource(old);
              source=old;
            } else {
              await this.repo.putSource(source);
            }
          } catch(e) {
            this.images.remove(source);
            throw new Error((e as Error).message);
          }
        }
        const next=JSON.parse(JSON.stringify(this.profile)) as Profile;
        next.avatarPath=source.path;
        this.profile=next;
        this.avatarImage=avatarImage;
        this.dirty=true;
      }
    }
    catch(e){
      this.fail(e);
    }
    finally{
      this.busy=false;
    }
  }
  private openCampus(_url: string): void {this.screen='courses';}
  private autoCampus(): void {if(this.owner.startsWith('xjtu:')&&this.ready&&!this.busy&&!this.dirty&&!this.campusSyncing&&this.preferences.campusConsent&&shouldSync(this.campusCache,this.owner)){this.startCampusSync(false);}}
  private openCampusLogin(): void {
    if(this.busy||this.campusSyncing||this.dirty){return;}
    this.campusLoginChoice=this.owner===DEMO_OWNER?'demo':'school';
    this.demoUsername='';
    this.demoPassword='';
    this.demoLoginError='';
    this.openSheet('campus-login',true);
  }
  private refreshCampus(scope: string='all'): void {
    if(this.owner===DEMO_OWNER){
      this.loadDemoCampus(scope);
    }else if(this.owner==='guest'){
      this.openCampusLogin();
    }else{
      this.startCampusSync(true,scope);
    }
  }
  private async loginDemoCampus(): Promise<void> {
    if(this.busy||this.campusSyncing){return;}
    if(!acceptsDemoLogin(this.demoUsername,this.demoPassword)){
      this.demoLoginError='演示账号或密码有误';
      return;
    }
    this.demoUsername='';
    this.demoPassword='';
    this.demoLoginError='';
    await this.loadDemoCampus();
    if(this.owner===DEMO_OWNER&&this.campusCache.owner===DEMO_OWNER){this.sheetOpen=false;}
  }
  private async loadDemoCampus(scope: string='all'): Promise<void> {
    if(this.busy||this.campusSyncing){return;}
    this.busy=true;
    this.campusSyncing=true;
    this.campusScope=scope;
    try{
      if(this.owner!==DEMO_OWNER){
        for(const id of this.companion.waterReminderIds){await this.reminders.cancel(id);}
        for(const task of this.tasks){await this.reminders.cancel(task.reminderId);}
        await this.funWrites;
        this.repo.setOwner(DEMO_OWNER);
        this.owner=DEMO_OWNER;
        await this.repo.setDeviceValue('activeOwner',DEMO_OWNER);
        await this.loadAccount();
        await this.reload();
      }
      const next=refreshDemoCache(this.campusCache,scope);
      this.profile.name='演示用户';
      this.profile.school='演示学校';
      this.profile.studentId=DEMO_USER;
      await this.repo.writeValue('profile',JSON.stringify(this.profile));
      await this.repo.writeValue('campus11',JSON.stringify(next));
      this.campusCache=next;
      this.campusSyncHint='演示资料已就绪 · 虚构数据';
    }catch(error){
      this.campusSyncHint='演示资料载入失败，请重试';
      this.fail(error);
    }finally{
      this.campusSyncing=false;
      this.busy=false;
    }
  }
  private async startCampusSync(interactive: boolean=true,scope: string='all'): Promise<void> {
    if(this.busy||this.campusSyncing||this.dirty||this.campusConsentPrompt){return;}
    campusSyncItems(scope);
    this.campusInteractive=interactive;
    if(!this.preferences.campusConsent||this.owner===DEMO_OWNER){
      const owner=this.owner;
      this.campusConsentPrompt=true;
      try{
        const consent=await this.getUIContext().getPromptAction().showDialog({
          title:'连接校园账号',
          message:'截图成事由个人开发者独立提供。校园认证由西安交通大学提供。经你授权后，本应用读取本人课表、作业、考试和资料并保存在本机。',
          buttons:[{text:'暂不连接',color:this.accent()},{text:'同意并连接',color:this.accent()}]
        });
        if(consent.index!==1||owner!==this.owner||this.busy||this.dirty){return;}
        this.preferences.campusConsent=true;
        if(this.owner!==DEMO_OWNER){await this.saveSettings();}
      }finally{
        this.campusConsentPrompt=false;
      }
    }
    this.campusScope=scope;
    this.campusRunTerm=this.campusCache.term;
    this.campusReported=[];
    this.campusSyncing=true;
    this.campusSyncHint='正在连接校园数据';
    this.campusAuth=interactive&&scope==='all';
    this.campusRequest=++this.campusSequence;
  }
  private cancelCampusSync(): void {
    this.campusSequence++;
    this.campusRequest=0;
    this.campusAuth=false;
    this.campusSyncing=false;
    this.campusSyncHint='已停止同步，上次缓存仍可查看';
  }
  private async finishCampusSync(request: number,error: string=''): Promise<void> {
    if(request<=0||this.campusRequest!==request){return;}
    const owner=this.owner;
    const keys=campusSyncItems(this.campusScope);
    const missing=keys.filter(k=>!this.campusReported.includes(k));
    try{
      const next=recordCampusSyncFailure(this.campusCache,owner,this.campusRunTerm,missing,error||'校方未返回本项结果，请重试');
      if(owner!=='guest'){await this.repo.writeValue('campus11',JSON.stringify(next));}
      if(this.campusRequest!==request||this.owner!==owner){return;}
      this.campusCache=next;
      const failed=keys.filter(k=>!!campusSyncStatus(next,k,this.campusRunTerm).error).length;
      this.campusSyncHint=failed===keys.length?'本次同步未完成，可查看各项原因':
        failed?'同步结束，部分项目可重试':error||'本次同步完成';
    }catch(e){
      if(this.campusRequest===request){this.campusSyncHint='同步状态保存失败，请重试';this.fail(e);}
    }finally{
      if(this.campusRequest===request){this.campusRequest=0;this.campusAuth=false;this.campusSyncing=false;}
    }
  }
  private async receiveCampusBatch(batch: CampusBatch): Promise<boolean> {
    const request=this.campusRequest;
    if(request<=0||batch.requestId!==request||!this.preferences.campusConsent){return false;}
    if(this.busy||this.dirty){
      await this.finishCampusSync(request,'当前有事项正在处理，请完成后重试');
      return false;
    }
    this.busy=true;
    try{
      if(!batch.person.studentId){throw new Error(batch.error||'未取得可核对的账号资料');}
      const nextOwner='xjtu:'+batch.person.studentId;
      if(this.owner!==nextOwner){
        if(batch.site!=='jw'||this.campusScope!=='all'||!this.campusInteractive){
          throw new Error('校园会话账号与当前空间不一致，请重新连接');
        }
        for(const id of this.companion.waterReminderIds){await this.reminders.cancel(id);}
        for(const task of this.tasks){await this.reminders.cancel(task.reminderId);}
        await this.funWrites;
        if(this.campusRequest!==request){return false;}
        this.repo.setOwner(nextOwner);
        this.owner=nextOwner;
        await this.repo.setDeviceValue('activeOwner',nextOwner);
        await this.loadAccount();
        await this.reload();
        this.preferences.campusConsent=true;
        await this.saveSettings();
      }
      if(this.campusRequest!==request||!this.preferences.campusConsent){return false;}
      const allowed=campusSyncItems(this.campusScope);
      const full=this.campusScope==='all';
      batch.parts=batch.parts.filter(p=>allowed.includes(p.key)||full&&(p.key==='profile'||p.key==='terms'));
      if(!full){
        batch.person=new CampusPerson();
        batch.terms=[];
        batch.currentTerm='';
        batch.termStart='';
      }
      const next=mergeCampusBatch(this.campusCache,batch,this.owner);
      await this.repo.writeValue('campus11',JSON.stringify(next));
      if(this.campusRequest!==request){return false;}
      this.campusCache=next;
      this.campusRunTerm=batch.term||next.term||this.campusRunTerm;
      for(const part of batch.parts.filter(p=>allowed.includes(p.key))){
        if(!this.campusReported.includes(part.key)){this.campusReported.push(part.key);}
      }
      if(full){
        this.profile.ownerId=this.owner;
        this.profile.studentId=batch.person.studentId;
        if(batch.person.name){this.profile.name=batch.person.name;}
        if(batch.person.className){this.profile.className=batch.person.className;}
        if(batch.person.gender){this.profile.gender=batch.person.gender;}
        await this.repo.writeValue('profile',JSON.stringify(this.profile));
      }
      const assignmentSucceeded=batch.parts.some(p=>p.key==='assignments'&&p.complete)&&
        !campusSyncStatus(next,'assignments',this.campusRunTerm).error;
      if(assignmentSucceeded){
        for(const assignment of batch.assignments){
          if(this.campusRequest!==request){return false;}
          const source=await this.repo.byHash('campus11:assignment:'+assignment.id);
          const old=source?this.tasks.find(t=>t.sourceIds.includes(source.id)):undefined;
          if(!old||old.status==='已删除'||old.status==='已取消'){continue;}
          const update=reconcileCampusAssignment(old,assignment);
          if(JSON.stringify(update)!==JSON.stringify(old)){
            const action=update.status===old.status?'补充校方作业字段':update.status==='已完成'?'校方确认已提交':'校方提交已撤回';
            await this.syncReminder(await this.repo.saveTask(update,action));
          }
        }
      }
      await this.reload();
      return this.campusRequest===request;
    }catch(e){
      await this.finishCampusSync(request,(e as Error).message);
      return false;
    }finally{
      this.busy=false;
    }
  }
  private async acceptCampus(id: string): Promise<void> {
    if(this.busy||this.campusSyncing){return;}
    try{
      const next=acceptCampusChange(this.campusCache,id);
      await this.repo.writeValue('campus11',JSON.stringify(next));
      this.campusCache=next;
    }catch(e){this.fail(e);}
  }
  private async configureCampus(config: TermConfig): Promise<void> {
    if(this.busy||this.campusSyncing){return;}
    const next=cloneCampusCache(this.campusCache);
    next.configs=next.configs.filter(c=>c.term!==config.term).concat([config]);
    await this.repo.writeValue('campus11',JSON.stringify(next));
    this.campusCache=next;
  }
  private async selectCampusTerm(term: string): Promise<void> {
    if(this.busy||this.campusSyncing){this.toast('请等待本次同步完成');return;}
    this.busy=true;
    try{
      const next=cloneCampusCache(this.campusCache);
      next.term=term;
      await this.repo.writeValue('campus11',JSON.stringify(next));
      this.campusCache=next;
    }catch(e){
      this.fail(e);
      return;
    }finally{
      this.busy=false;
    }
    this.refreshCampus();
  }
  private async importCampusRecord(kind: string,id: string): Promise<void> {
    if(this.busy||this.owner==='guest'){return;}
    try{
      if(kind==='course'){
        const row=this.campusCache.courses.find(c=>c.id===id);if(!row){throw new Error('课程已不存在');}
        const config=this.campusCache.configs.find(c=>c.term===row.term);if(!config){throw new Error('请先在学期设置中核对第一周日期与节次时刻');}
        const expanded=expandCourse(row,config);
        const different=expanded.filter(c=>{const old=this.courses.find(v=>v.id===c.id);return !!old&&(old.name!==c.name||old.date!==c.date||old.start!==c.start||old.end!==c.end||old.location!==c.location||old.teacher!==c.teacher);});
        let update=false;
        if(different.length){const answer=await this.getUIContext().getPromptAction().showDialog({title:'核对已导入课程',message:different.length+'条已保存课程与本次安排不同。是否采用校方最新值？',buttons:[{text:'保留本地修改',color:this.accent()},{text:'更新这些课程',color:this.accent()}]});update=answer.index===1;}
        const base=update?this.courses.filter(c=>!different.some(v=>v.id===c.id)):this.courses;
        const incoming=expanded.filter(c=>!base.some(v=>v.id===c.id));const merged=mergeCampusCourses(base,incoming);
        const added=Math.max(0,merged.length-this.courses.length);await this.repo.writeValue('courses',JSON.stringify(merged));this.courses=merged;this.toast('新增'+added+'次课程'+(update?'，更新'+different.length+'次':'，重复记录已跳过'));return;
      }
      const t=new TaskRecord();t.reminderMinutes=this.preferences.reminderMinutes;
      if(kind==='assignment'){const a=this.campusCache.assignments.find(v=>v.id===id);if(!a){return;}t.title=coreTitle(a.title);t.type='作业';t.context=a.course;t.deadline=a.deadline;t.notes=a.description;t.publishedAt=a.publishedAt||'';t.startDate=a.startDate||'';}
      else{const e=this.campusCache.exams.find(v=>v.id===id);if(!e){return;}if(!upcomingExam(e.date,e.start,e.end)){throw new Error('这场考试已结束，不再导入');}t.title=e.name;t.type='考试';t.date=e.date;t.startTime=e.start;t.endTime=e.end;t.location=e.location;t.notes=(e.type||'考试')+(e.seat?' · 座位号 '+e.seat:'');}
      const hash='campus11:'+kind+':'+id;const previous=await this.repo.byHash(hash);
      const source=previous?JSON.parse(JSON.stringify(previous)) as SourceRecord:new SourceRecord();source.id=source.id||uid('campus');source.hash=hash;source.name=(this.owner===DEMO_OWNER?'演示数据 · ':'校园同步 · ')+t.title;source.mode='campus';source.ocrState='done';source.createdAt=source.createdAt||Date.now();source.lines=[new OcrLine('campus-text',[t.title,t.context,t.date,t.startTime,t.endTime,t.deadline,t.location,t.notes].filter(v=>!!v).join('\n'))];
      this.active=source;this.transcript=source.lines[0].text;this.draft=t;this.original=new TaskRecord();this.pending=[];this.pendingIndex=0;this.warnings=[];this.matched=[];
      const existing=this.tasks.find(v=>v.sourceIds.includes(source.id));if(existing){this.chooseUpdate(existing);}else{this.openSheet('edit',true);}
    }catch(e){this.fail(e);}
  }
  @Builder
  campusHub() {
    CampusPanel({page:this.campusPage,cache:this.campusCache,palette:this.palette,dark:this.dark(),syncing:this.campusSyncing,status:this.campusSyncHint,
      scope:this.campusScope,connected:this.owner!=='guest',onRetry:(scope:string)=>{this.refreshCampus(scope);},
      demo:this.owner===DEMO_OWNER,onSync:()=>{this.refreshCampus();},onBack:()=>{this.screen='home';},onTerm:(term:string)=>{this.selectCampusTerm(term);},
      onAccept:(id:string)=>{this.acceptCampus(id);},onImport:(kind:string,id:string)=>{this.importCampusRecord(kind,id);},onConfig:(config:TermConfig)=>{this.configureCampus(config);},onLocal:()=>{this.screen='local-courses';}})
  }
  private receiveCampus(snapshot: CampusSnapshot): void {
    try {
      if (!this.preferences.campusConsent) { throw new Error('请先允许读取校园页面'); }
      const result=readCampusSnapshot(snapshot);
      this.campusResult=result;
      this.campusText=result.page.text;
      this.campusStudent=result.page.authenticated?result.page.studentId:'';
      this.campusName=result.page.name;
      this.campusCourses=result.courses;
      this.campusSelected=result.courses.map((course:Course)=>course.id);
      this.campusWarnings=result.warnings;
      this.campusReadOwner=this.owner;
      this.campusStatus=result.page.authenticated?'已读取账号资料，请核对后确认':'已读取当前页。首次使用请先打开显示学号的个人信息页确认账号';
      this.openSheet('campus',true);
    } catch(e) { this.fail(e); }
  }
  private async importCampusCourses(): Promise<void> {
    if(this.busy){return;}
    this.busy=true;
    try {
      if(!this.preferences.campusConsent || this.owner==='guest' || this.owner!==this.campusSessionOwner || this.owner!==this.campusReadOwner){
        throw new Error('请先读取个人信息页并确认当前校园账号，再读取课表');
      }
      if(this.campusStudent && this.owner!=='xjtu:'+this.campusStudent){throw new Error('当前网页账号与本地空间不同，请先确认切换账号');}
      const selected=this.campusCourses.filter((course:Course)=>this.campusSelected.includes(course.id));
      if(!selected.length){throw new Error('请至少选择一条课程');}
      const merged=mergeCampusCourses(this.courses,selected);
      const added=merged.length-this.courses.length;
      await this.repo.writeValue('courses',JSON.stringify(merged));
      this.courses=merged;
      this.sheetOpen=false;
      this.screen='courses';
      this.selectedDay=selected[0].date;
      this.toast('已添加 '+added+' 节课，跳过 '+(selected.length-added)+' 条重复记录');
    } catch(e){this.fail(e);}
    finally{this.busy=false;}
  }
  private async confirmCampus(): Promise<void> {
    if(!this.campusStudent||this.busy){
      return;
    }
    this.busy=true;
    try{
      for(const t of this.tasks){
        await this.reminders.cancel(t.reminderId);
      }
      for(const id of this.companion.waterReminderIds){
        await this.reminders.cancel(id);
      }
      const test=await this.repo.readValue('testReminder');
      if(test){
        await this.reminders.cancel(Number(test));
        await this.repo.writeValue('testReminder','');
      }
      this.owner='xjtu:'+this.campusStudent;
      this.repo.setOwner(this.owner);
      await this.repo.setDeviceValue('activeOwner',this.owner);
      await this.loadAccount();
      this.profile.studentId=this.campusStudent;
      this.profile.name=this.campusName||this.profile.name;
      this.profile.className=this.campusResult.className||this.profile.className;
      this.profile.gender=this.campusResult.gender||this.profile.gender;
      this.campusSessionOwner=this.owner;
      this.campusReadOwner=this.owner;
      this.profile.ownerId=this.owner;
      this.preferences.campusConsent=true;
      await this.repo.writeValue('profile',JSON.stringify(this.profile));
      await this.saveSettings();
      await this.reload();
      this.sheetOpen=false;
      this.toast('已切换到账号对应的本地空间');
    }
    catch(e){
      this.fail(e);
    }
    finally{
      this.busy=false;
    }
  }
  private campusImport(): void {
    if(!this.preferences.campusConsent){this.toast('请先允许读取校园页面');return;}
    if(this.campusReadOwner!==this.owner){this.toast('账号已切换，请重新读取网页');return;}
    this.transcript=campusTaskText(this.campusText);
    this.active=new SourceRecord();
    this.screen='home';
    this.analyze(campusTaskHeading(this.campusText));
  }
  @Styles surface() {
    .width('100%').padding(16).borderRadius(18).backgroundColor(this.card()).border({
      width:0.7,color:this.lineColor()
    })
  }
  @Builder
  smallButton(label: string,action: ()=>void) {
    Button(label).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.ink()).backgroundColor(this.colors().soft).borderRadius(14).constraintSize({minHeight:44}).padding({left:14,right:14,top:10,bottom:10}).onClick(action)
  }
  @Builder
  liveButton(label: ()=>string,action: ()=>void) {
    Button(label()).fontSize(14).fontWeight(FontWeight.Medium).fontColor(this.ink()).backgroundColor(this.colors().soft).borderRadius(14)
      .constraintSize({minHeight:44}).padding({left:14,right:14,top:10,bottom:10}).onClick(action)
  }
  @Builder
  pageTitle(title: string) {
    Row(){
      Button('‹ 返回').fontColor(this.accent()).backgroundColor(Color.Transparent).padding(0).onClick(()=>{
        this.screen='home';
      });
      Blank();
      Text(title).fontSize(17).fontWeight(FontWeight.Medium).fontColor(this.ink());
      Blank();
    }.height(48).width('100%')
  }
  @Builder
  dateStrip() {
    Row({space:2}) {
      Button('‹').width(24).height(52).padding(0).backgroundColor(Color.Transparent).fontColor(this.accent()).fontSize(24)
        .onClick(()=>{this.moveWeek(-1);this.showUndated=false;}).accessibilityText('上一周');
      ForEach(this.days(),(date:string,index:number)=>{
        Column({space:6}) {
          Text(['一','二','三','四','五','六','日'][index]).fontSize(11)
            .fontColor(date===this.selectedDay&&!this.showUndated?this.colors().onAccent:this.secondary());
          Text(String(Number(date.slice(8)))).fontSize(16).fontWeight(FontWeight.Medium)
            .fontColor(date===this.selectedDay&&!this.showUndated?this.colors().onAccent:this.ink());
          Row().width(3).height(3).borderRadius(2)
            .backgroundColor(date===dayKey()?(date===this.selectedDay&&!this.showUndated?this.colors().onAccent:this.accent()):Color.Transparent);
        }.layoutWeight(1).height(64).justifyContent(FlexAlign.Center).borderRadius(18)
          .backgroundColor(date===this.selectedDay&&!this.showUndated?this.accent():Color.Transparent)
          .onClick(()=>{this.showUndated=false;this.selectedDay=date;}).id('day-'+index).accessibilityText(date);
      },(date:string)=>date);
      Button('›').width(24).height(52).padding(0).backgroundColor(Color.Transparent).fontColor(this.accent()).fontSize(24)
        .onClick(()=>{this.moveWeek(1);this.showUndated=false;}).accessibilityText('下一周');
    }.width('100%')
  }
  @Builder
  taskRow(t: TaskRecord) {
    Row({space:8}) {
      Button() {
        Text(t.status==='已完成'?'✓':'').fontColor(t.status==='已完成'?this.colors().onAccent:this.accent()).fontSize(13)
          .width(23).height(23).textAlign(TextAlign.Center).borderRadius(12)
          .backgroundColor(t.status==='已完成'?this.accent():Color.Transparent).border({width:1,color:this.secondary()});
      }.width(40).height(48).padding(0).backgroundColor(Color.Transparent)
        .enabled(!this.busy&&t.status!=='已取消').onClick(()=>{this.status(t,t.status==='已完成'?'待办':'已完成');})
        .accessibilityText((t.type==='作业'?(t.status==='已完成'?'标记未提交 ':'标记已提交 '):(t.status==='已完成'?'标记未完成 ':'标记完成 '))+t.title);
      Column({space:6}) {
        Text(coreTitle(t.title)).fontSize(15).fontWeight(FontWeight.Medium).fontColor(t.status==='已完成'||t.status==='已取消'?this.secondary():this.ink())
          .decoration({type:t.status==='已完成'?TextDecorationType.LineThrough:TextDecorationType.None}).maxLines(2).width('100%');
        Text([t.deadline&&t.type==='作业'?t.deadline+(new Date(t.deadline.replace(' ','T')+':00').getTime()<Date.now()?' · 已逾期':' 截止'):(t.startTime?t.startTime+(t.endTime?'–'+t.endTime:''):'时间待定'),t.location]
          .filter((value:string)=>!!value).join(' · ')).fontSize(12).fontColor(this.secondary()).maxLines(2).width('100%');
        if(t.status==='已取消'){Text('已取消').fontSize(11).fontColor(this.secondary());}
      }.layoutWeight(1).alignItems(HorizontalAlign.Start).padding({top:14,bottom:14}).onClick(()=>{this.viewTask(t);});
      Text(t.type||'其他').fontSize(11).fontColor(this.ink()).backgroundColor(this.colors().soft).borderRadius(12)
        .padding({left:8,right:8,top:5,bottom:5}).onClick(()=>{this.viewTask(t);});
    }.width('100%').constraintSize({minHeight:80}).border({width:{bottom:0.5},color:this.lineColor()}).id('task-'+t.id)
  }
  @Builder
  fortuneCard() {
    Column({space:16}) {
      Row() {
        Text('今日签').fontSize(18).fontWeight(FontWeight.Medium).fontColor(this.ink());
        Blank();
        Text('仅供娱乐').fontSize(12).fontColor(this.secondary());
      }.width('100%');
      if(!this.revealed){
        Text('给今天一点小灵感').fontSize(15).fontColor(this.secondary()).width('100%');
        this.smallButton('抽一枚签',()=>{this.draw();});
      }else{
        Text(this.daily.mood).fontSize(17).fontColor(this.secondary()).width('100%');
        Text(this.daily.level).fontSize(34).fontWeight(FontWeight.Medium).fontColor(this.accent()).width('100%');
        Text('宜  '+this.daily.good.join('、')).fontSize(14).lineHeight(24).fontColor(this.ink()).width('100%');
        Text('忌  '+this.daily.avoid.join('、')).fontSize(14).lineHeight(24).fontColor(this.secondary()).width('100%');
        Text('今日配色  '+this.daily.color).fontSize(13).fontColor(this.accent()).width('100%');
        Text(this.daily.hour).fontSize(13).fontColor(this.secondary()).width('100%');
        Text(this.daily.message).fontSize(15).lineHeight(25).fontColor(this.ink()).width('100%');
        Text('校园趣签 · 每日更新，内容仅供娱乐，不代表传统黄历查询。').fontSize(11).fontColor(this.secondary());
      }
    }.surface()
  }
  @Builder
  shortcut(label: string,icon: Resource,action: ()=>void) {
    Row({space:6}) {
      Image(icon).width(18).height(18).colorFilter(iconTint(this.accent()));
      Text(label).fontSize(13).fontColor(this.ink());
    }.layoutWeight(1).height(48).justifyContent(FlexAlign.Center).borderRadius(14).backgroundColor(this.card())
      .border({width:0.7,color:this.lineColor()}).onClick(action).accessibilityText(label)
  }
  @Builder
  overviewStat(value: ()=>number,label: string) {
    Column({space:5}) {
      Text(String(value())).fontSize(26).fontWeight(FontWeight.Medium).fontColor(this.ink());
      Text(label).fontSize(12).fontColor(this.secondary());
    }.layoutWeight(1)
  }
  @Builder
  overviewCard() {
    Column({space:16}) {
      Row() {
        Text(this.showUndated?'待定日程':this.selectedDay===dayKey()?'待办概览':Number(this.selectedDay.slice(5,7))+'月'+Number(this.selectedDay.slice(8))+'日概览')
          .fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.ink());
        Blank();
        Button(this.revealed?'今日签 · '+this.daily.level:'抽一枚今日签').fontSize(11).height(34).padding({left:10,right:10})
          .fontColor(this.accent()).backgroundColor(this.colors().soft).borderRadius(17).onClick(()=>{this.openSheet('fortune');}).id('open-fortune');
      }.width('100%');
      Row() {
        this.overviewStat(()=>this.overview.total,'日程');
        this.overviewStat(()=>this.overview.done,'已完成');
        this.overviewStat(()=>this.overview.pending,'待完成');
      }.width('100%');
    }.surface()
  }
  @Builder
  categoryFilter() {
    Scroll() {
      Row({space:7}) {
        ForEach(['全部',...TASK_TYPES,'已提交'],(type:string)=>{
          Button(type).height(36).fontSize(12).fontColor(this.category===type?this.colors().onAccent:this.secondary())
            .backgroundColor(this.category===type?this.accent():this.colors().soft).padding({left:13,right:13}).borderRadius(18)
            .onClick(()=>{this.category=type;}).accessibilityText('筛选 '+type);
        });
      }
    }.width('100%').scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off)
  }
  @Builder
  agendaItems() {
    ListItemGroup() {
      if(this.dayTasks().length){
        LazyForEach(this.taskData,(task:TaskRecord)=>{
          ListItem(){this.taskRow(task);}
        },(task:TaskRecord)=>task.id+'-'+task.revision);
      }else{
        ListItem() {
          Column({space:8}) {
            Image(this.motif()).width(64).height(44).colorFilter(iconTint(this.accent())).opacity(0.35);
            Text(this.category!=='全部'?'没有符合条件的日程':this.showUndated?'暂时没有待定日程':'这一天还没有安排')
              .fontSize(14).fontColor(this.secondary());
          }.width('100%').padding({top:30,bottom:30});
        }
      }
    }.width('100%').padding({left:12,right:12}).borderRadius(18).backgroundColor(this.card()).border({width:0.7,color:this.lineColor()})
  }
  @Builder
  addScheduleButton() {
    Button('+ 添加日程').width('100%').height(48).fontSize(15).fontWeight(FontWeight.Medium)
      .backgroundColor(this.accent()).fontColor(this.colors().onAccent).borderRadius(24).enabled(!this.busy)
      .onClick(()=>{this.newSchedule();}).id('add-schedule')
  }
  @Builder
  importOption(title: string,subtitle: string,run: ()=>void) {
    Row(){Column({space:5}){Text(title).fontSize(17).fontColor(this.ink());Text(subtitle).fontSize(12).fontColor(this.secondary());}.alignItems(HorizontalAlign.Start).layoutWeight(1);Text('›').fontSize(24).fontColor(this.accent());}.width('100%').height(65).border({width:{bottom:0.5},color:this.lineColor()}).onClick(run)
  }
  @Builder
  toolbox() {
    Scroll(){Column({space:20}){
      Text('工具箱').fontSize(28).fontWeight(FontWeight.Bold).fontColor(this.ink()).width('100%');
      Text('本地课表可直接使用。在线同步需本人授权，并在校方页面认证。').fontSize(14).fontColor(this.secondary()).width('100%');
      ForEach(['课表','作业','考试'],(name:string)=>{this.importOption(name,name==='课表'?'按周查看课程与地点':name==='作业'?'思源学堂作业与截止日期':'仅显示尚未结束的考试',()=>{this.campusPage=name;this.screen='courses';});});
      this.importOption('连接 / 同步校园账号',this.owner===DEMO_OWNER?'当前为演示账号 · 虚构数据':'支持校方认证和本地演示登录',()=>{this.openCampusLogin();});
      Text(this.campusSyncHint).fontSize(12).fontColor(this.secondary()).width('100%');
      this.importOption('本地课表','查看已导入的课程',()=>{this.screen='local-courses';});
    }.padding(22).width('100%')}.width('100%').height('100%')
  }
  @Builder
  home() {
    List({space:14}) {
      ListItem() {
        Column({space:14}) {
          Row() {
            Column({space:6}) {
              Text(new Date().toLocaleDateString('zh-CN',{month:'long',day:'numeric',weekday:'long'})).fontSize(12).fontColor(this.secondary());
              Text('我的日程').fontSize(28).fontWeight(FontWeight.Bold).fontColor(this.ink());
            }.alignItems(HorizontalAlign.Start).layoutWeight(1);
            Image(this.motif()).width(76).height(64).colorFilter(iconTint(this.accent())).opacity(0.6).draggable(false).accessibilityLevel('no');
          }.width('100%').padding({top:6,bottom:2});
          this.overviewCard();
          Row({space:8}) {
            this.shortcut('日历',$r('app.media.ui_calendar'),()=>{this.openCalendar();});
            this.shortcut('录入',$r('app.media.ui_scan'),()=>{this.dirty=false;this.openSheet('import');});
            Button('搜索日程').fontSize(13).fontColor(this.ink()).backgroundColor(this.card()).height(48)
              .borderRadius(14).border({width:0.7,color:this.lineColor()}).layoutWeight(1)
              .onClick(()=>{this.openSearch();}).id('open-global-search');
          }.width('100%');
          Row({space:8}){
            Button('作业总览').fontSize(13).fontColor(this.ink()).backgroundColor(this.colors().soft)
              .height(40).layoutWeight(1).onClick(()=>{this.openWorkOverview();}).id('open-work-overview');
            Button('提醒管理').fontSize(13).fontColor(this.ink()).backgroundColor(this.colors().soft)
              .height(40).layoutWeight(1).onClick(()=>{this.openReminders();}).id('open-reminder-center');
          }.width('100%');
          this.dateStrip();
          Row() {
            Text(this.selectedLabel()).fontSize(17).fontWeight(FontWeight.Medium).fontColor(this.ink()).layoutWeight(1);
            Button('↩ 回到今天').fontSize(14).height(42).fontColor(this.colors().onAccent).backgroundColor(this.accent()).padding({left:10,right:10})
              .onClick(()=>{this.category='全部';this.showUndated=false;this.selectedDay=dayKey();});
            if(this.undatedCount){
              Button('待定 '+this.undatedCount).fontSize(12).height(34).fontColor(this.accent()).backgroundColor(this.showUndated?this.colors().soft:Color.Transparent)
                .padding({left:10,right:10}).onClick(()=>{this.showUndated=!this.showUndated;});
            }
          }.width('100%');
          this.categoryFilter();
        }.width('100%').alignItems(HorizontalAlign.Start);
      }
      this.agendaItems();
      ListItem(){this.addScheduleButton();}
      ListItem(){Text(this.busy?this.message:'').fontSize(12).fontColor(this.secondary()).width('100%').height(20);}
    }.width('100%').height('100%').padding({left:18,right:18,top:16,bottom:8})
      .scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring).id('page-tasks')
  }
  @Builder
  workOverviewPage() {
    Column({space:12}){
      this.pageTitle('作业总览');
      Scroll(){
        Row({space:6}){
          ForEach(['未来48小时','逾期未交','已完成','近期考试','其他作业'],(name:string)=>{
            Button(name).height(40).fontSize(13)
              .backgroundColor(this.plannerFilter===name?this.accent():this.colors().soft)
              .fontColor(this.plannerFilter===name?this.colors().onAccent:this.ink())
              .onClick(()=>{this.plannerFilter=name;}).id('planner-filter-'+name);
          });
        }.padding({right:4})
      }.width('100%').scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off);
      if(this.plannerFilter==='近期考试'){
        Text('未来 7 天').fontSize(13).fontColor(this.secondary()).width('100%');
      }
      if(!this.plannerItems().length){
        Text('暂无'+this.plannerFilter.replace('未来48小时','48 小时内截止的作业'))
          .fontSize(15).fontColor(this.secondary()).width('100%').padding(16);
      }
      List({space:8}){
        ForEach(this.plannerItems(),(item:OverviewItem)=>{
          ListItem(){
            Column({space:7}){
              Text(item.task.title).fontSize(17).fontColor(this.ink()).width('100%');
              Text(this.searchSummary(item.task)).fontSize(13).fontColor(this.secondary()).width('100%');
              if(item.campusId){Text('查看校园记录').fontSize(12).fontColor(this.accent()).width('100%');}
            }.surface().onClick(()=>{
              if(item.campusId){
                this.campusPage=item.task.type==='考试'?'考试':'作业';
                this.screen='courses';
              }else{
                this.viewTask(item.task);
              }
            });
          }
        },(item:OverviewItem)=>item.task.id||item.task.type+':'+item.campusId);
      }.width('100%').layoutWeight(1).scrollBar(BarState.Auto);
    }.width('100%').height('100%').padding({left:18,right:18,bottom:16}).id('page-work-overview')
  }
  @Builder
  reminderCenter() {
    Column({space:12}){
      this.pageTitle('提醒管理');
      Column({space:7}){
        Text(this.permission.notifications?'系统通知已允许':'系统通知已关闭')
          .fontSize(16).fontColor(this.ink()).width('100%').id('reminder-permission-state');
        if(!this.permission.notifications){
          this.smallButton('打开通知设置',()=>{this.openNotificationSettings();});
        }
        if(!this.preferences.notifications){
          this.smallButton('开启日程提醒',()=>{this.notificationToggle(true);});
        }
        if(this.reminderRows().some(t=>this.canRetry(t))){
          Button('重试待处理提醒').fontColor(this.colors().onAccent).backgroundColor(this.accent())
            .enabled(!this.busy).onClick(()=>{this.retryReminders();}).id('retry-pending-reminders');
        }
        if(this.reminderSummary){
          Text(this.reminderSummary).fontSize(13).fontColor(this.secondary()).width('100%');
        }
      }.surface();
      if(!this.reminderRows().length){
        Text('暂无待办事项').fontSize(15).fontColor(this.secondary()).width('100%').padding(16);
      }
      List({space:8}){
        ForEach(this.reminderRows(),(task:TaskRecord)=>{
          ListItem(){
            Column({space:7}){
              Text(task.title).fontSize(16).fontColor(this.ink()).width('100%');
              Text(reminderResult(task,this.preferences.notifications,this.permission.notifications,
                this.preferences.reminderMinutes,this.reminderNow)).fontSize(13).fontColor(this.secondary()).width('100%');
              if(task.reminderId!==-1&&task.reminderAt>0){
                Text('登记时间 · '+new Date(task.reminderAt).toLocaleString()).fontSize(12)
                  .fontColor(this.secondary()).width('100%');
              }
              if(this.canRetry(task)){
                Button('重试').height(36).fontColor(this.accent()).backgroundColor(this.colors().soft)
                  .enabled(!this.busy).onClick(()=>{this.retryReminders(task.id);}).id('retry-reminder-'+task.id);
              }
            }.surface();
          }
        },(task:TaskRecord)=>task.id+'-'+task.revision);
      }.width('100%').layoutWeight(1).scrollBar(BarState.Auto);
    }.width('100%').height('100%').padding({left:18,right:18,bottom:16}).id('page-reminder-center')
  }
  @Builder
  monthCalendar() {
    Column({space:12}) {
      Button('↩ 回到今天').height(42).width('100%').fontColor(this.colors().onAccent).backgroundColor(this.accent()).onClick(()=>{this.selectedDay=dayKey();this.calendarMonth=dayKey().slice(0,7);this.showUndated=false;});
      Row() {
        Button('‹').width(36).height(40).padding(0).fontSize(24).fontColor(this.accent()).backgroundColor(this.colors().soft)
          .onClick(()=>{this.calendarMonth=shiftMonth(this.calendarMonth,-1);}).accessibilityText('上个月');
        Text(this.calendarMonth.slice(0,4)+'年'+Number(this.calendarMonth.slice(5))+'月').fontSize(17).fontWeight(FontWeight.Medium)
          .fontColor(this.ink()).layoutWeight(1).textAlign(TextAlign.Center);
        Button('›').width(36).height(40).padding(0).fontSize(24).fontColor(this.accent()).backgroundColor(this.colors().soft)
          .onClick(()=>{this.calendarMonth=shiftMonth(this.calendarMonth,1);}).accessibilityText('下个月');
      }.width('100%');
      Row() {
        ForEach(['一','二','三','四','五','六','日'],(label:string)=>{
          Text(label).fontSize(12).fontColor(this.secondary()).layoutWeight(1).textAlign(TextAlign.Center);
        });
      }.width('100%');
      Grid() {
        ForEach(monthCells(this.calendarMonth),(date:string,index:number)=>{
          GridItem() {
            if(date){
              Column({space:4}) {
                Text(String(Number(date.slice(8)))).fontSize(14).fontWeight(date===dayKey()?FontWeight.Bold:FontWeight.Normal)
                  .fontColor(date===this.selectedDay?this.colors().onAccent:this.ink());
                Row().width(4).height(4).borderRadius(2).backgroundColor(this.markedDays.includes(date)?(date===this.selectedDay?this.colors().onAccent:this.accent()):Color.Transparent);
              }.width('100%').height(42).borderRadius(16).justifyContent(FlexAlign.Center).backgroundColor(date===this.selectedDay?this.accent():Color.Transparent)
                .onClick(()=>{this.showUndated=false;this.selectedDay=date;}).id('month-day-'+date).accessibilityText(date);
            }
          }
        },(date:string,index:number)=>date||'blank-'+index);
      }.columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr').rowsGap(3).width('100%')
        .height(monthCells(this.calendarMonth).length/7*45).scrollBar(BarState.Off);
    }.surface()
  }
  @Builder
  schedule() {
    List({space:14}) {
      ListItem() {
        Column({space:14}) {
          this.pageTitle('日历');
          this.monthCalendar();
          Button('搜索所有日期').fontSize(14).fontColor(this.ink()).backgroundColor(this.card())
            .width('100%').height(44).onClick(()=>{this.openSearch();}).id('calendar-global-search');
          Row() {
            Text(this.selectedLabel()).fontSize(17).fontWeight(FontWeight.Medium).fontColor(this.ink()).layoutWeight(1);
            Button('今天').fontSize(12).fontColor(this.accent()).backgroundColor(this.colors().soft).height(36)
              .onClick(()=>{this.category='全部';this.showUndated=false;this.selectedDay=dayKey();this.calendarMonth=this.selectedDay.slice(0,7);});
          }.width('100%');
          this.categoryFilter();
        }.width('100%');
      }
      this.agendaItems();
      ListItem(){this.addScheduleButton();}
      ListItem(){this.liveButton(()=>'回收站 · '+this.deleted.length,()=>{this.screen='recycle';});}.padding({bottom:24});
    }.width('100%').height('100%').padding({left:18,right:18}).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring).id('page-calendar')
  }
  @Builder
  searchPage() {
    Column({space:12}){
      Row({space:12}){
        Button('‹ 返回').fontColor(this.accent()).backgroundColor(Color.Transparent).padding(0).height(48)
          .onClick(()=>{this.leaveSearch();}).id('search-back');
        Text('搜索日程').fontSize(20).fontWeight(FontWeight.Medium).fontColor(this.ink()).layoutWeight(1);
      }.width('100%');
      Search({value:this.query,placeholder:'标题、课程、地点或识别原文'}).enablePreviewText(true)
        .onChange((value:string,preview?:PreviewText)=>{if(canCommitText(preview?.value)){this.search(value);}})
        .onSubmit(()=>{this.refreshSearch();}).fontColor(this.ink()).placeholderColor(this.secondary())
        .backgroundColor(this.card()).width('100%').height(48).id('global-search-input');
      if(this.query.trim()){
        if(this.searchFailed){
          Row({space:8}){
            Text('暂时无法搜索原文').fontColor(this.secondary()).fontSize(13).layoutWeight(1);
            this.smallButton('重试',()=>{this.loadSearchSources();});
          }.width('100%');
        }
        Text(this.searchLoading?'正在读取原文…':this.searchHits.length?'找到 '+this.searchHits.length+' 条日程':'没有找到匹配的日程')
          .fontSize(13).fontColor(this.secondary()).width('100%').id('global-search-count');
        List({space:8}){
          ForEach(this.searchHits.slice(0,this.searchLimit),(hit:TaskSearchHit)=>{
            ListItem(){
              Column({space:6}){
                Column({space:4}){
                  Text(hit.task.title).fontSize(16).fontWeight(FontWeight.Medium).fontColor(this.ink()).width('100%');
                  Text(this.searchSummary(hit.task)).fontSize(12).fontColor(this.secondary()).width('100%');
                }.width('100%').onClick(()=>{this.viewTask(hit.task);}).id('search-detail-'+hit.task.id);
                if(hit.sourceId){
                  Text('识别原文 · '+hit.excerpt).fontSize(13).fontColor(this.secondary()).maxLines(2)
                    .textOverflow({overflow:TextOverflow.Ellipsis}).width('100%');
                }
                if(hit.task.sourceIds.length){
                  Button('查看原文').fontSize(13).fontColor(this.accent()).backgroundColor(Color.Transparent).height(40)
                    .onClick(()=>{this.viewTask(hit.task);this.showOriginal(hit.sourceId);}).id('search-source-'+hit.task.id);
                }
              }.padding(12).width('100%').alignItems(HorizontalAlign.Start).borderRadius(16).backgroundColor(this.card());
            }
          },(hit:TaskSearchHit)=>hit.task.id+'-'+hit.task.revision+'-'+hit.sourceId+'-'+hit.excerpt);
          if(this.searchHits.length>this.searchLimit){
            ListItem(){this.smallButton('显示更多',()=>{this.searchLimit+=40;});}
          }
        }.width('100%').layoutWeight(1).scrollBar(BarState.Auto);
      }
    }.width('100%').height('100%').padding({left:18,right:18,bottom:12}).alignItems(HorizontalAlign.Start).id('page-global-search')
  }
  private searchSummary(task: TaskRecord): string {
    const when=task.type==='作业'?task.deadline:[task.date,task.startTime].filter((part:string)=>!!part).join(' ');
    return [task.type,task.context,when||'时间待定',task.location,task.status].filter((part:string)=>!!part).join(' · ');
  }
  @Builder
  coursePage() {
    Scroll(){
      Column({
        space:18
      }){
        this.pageTitle('课表');
        this.dateStrip();
        if(!this.courses.length){
          Text('尚未同步课表').fontSize(23).fontColor(this.ink());
          Text('可在校园服务中读取含具体日期的课表并预览保存，也可导入学校导出的 ICS 文件。周次课表需先展开为具体日期。').fontSize(14).lineHeight(23).fontColor(this.secondary());
        }
        ForEach(this.courses.filter((c:Course)=>c.date===this.selectedDay),(c:Course)=>{
          Column({
            space:8
          }){
            Text(c.name).fontSize(18).fontColor(this.ink());
            Text(c.start+'–'+c.end+'  '+c.location).fontSize(14).fontColor(this.secondary());
            if(c.note){Text(c.note).fontSize(12).fontColor(this.secondary());}
          }.surface();
        });
        this.smallButton('打开校方教务系统',()=>{
          this.openCampus(CAMPUS_JW);
        });
        this.smallButton('导入课表文件',()=>{
          this.importFrom('file');
        });
      }.width('100%').padding({
        left:24,right:24,bottom:40
      }).alignItems(HorizontalAlign.Start)
    }.height('100%').width('100%')
  }
  @Builder
  fun() {
    LifestylePanel({state:this.companion,palette:this.palette,dark:this.dark(),reduceMotion:this.preferences.reduceMotion,
      onChange:(next:GardenState)=>{this.commitGarden(next);},onSettings:()=>{this.dirty=false;this.openSheet('water',true);}})
  }
  @Builder
  settingLabel(title: ()=>string,description: ()=>string) {
    Column({
      space:5
    }){
      Text(title()).fontSize(15).fontColor(this.ink());
      if(description()){
        Text(description()).fontSize(11).fontColor(this.secondary()).lineHeight(17);
      }
    }.alignItems(HorizontalAlign.Start).layoutWeight(1)
  }
  @Builder
  profileAvatar(id: string) {
    if(this.avatarImage){
      Image(this.avatarImage).width(52).height(52).objectFit(ImageFit.Cover).borderRadius(26)
        .id(id);
    } else {
      Text(this.profile.avatar||'叶').fontSize(25).fontColor(this.accent()).width(52).height(52)
        .textAlign(TextAlign.Center).backgroundColor(this.colors().soft).borderRadius(26);
    }
  }
  @Builder
  settings() {
    Scroll(){
      Column({
        space:18
      }){
        Text('设置').fontSize(28).fontWeight(FontWeight.Bold).fontColor(this.ink()).width('100%');
        Column({
          space:16
        }){
          Row({
            space:14
          }){
            this.profileAvatar('profile-photo-summary');
            this.settingLabel(()=>{
              return this.profile.name||'访客';
            },()=>{
              return this.owner==='guest'?'本地使用，无需登录':this.profile.studentId;
            });
          }.width('100%');
          this.liveButton(()=>'查看校园课表',()=>{
            this.openCampus(CAMPUS_JW);
          });
          this.smallButton('完善个人资料',()=>{
            this.dirty=false;
            this.openSheet('profile',true);
          });
        }.surface();
        Column({
          space:16
        }){
          Text('外观').fontSize(18).fontColor(this.ink()).width('100%');
          this.themePicker();
          Row(){
            this.settingLabel(()=>{
              return '深浅模式';
            },()=>{
              return (this.preferences.mode==='system'?'跟随系统 · ':this.dark()?'夜间 · ':'白天 · ')+this.palette.name;
            });
            Stack({
              alignContent:Alignment.Start
            }){
              Row().width(32).height(32).borderRadius(16).backgroundColor(this.card()).translate({
                x:this.dark()?37:3
              }).animation({
                duration:this.preferences.reduceMotion?0:220,curve:Curve.EaseInOut
              });
              Row(){
                Image($r('app.media.ui_sun')).width(17).height(17).margin({
                  left:10,right:17
                });
                Image($r('app.media.ui_moon')).width(17).height(17);
              }.width(72).height(38);
            }.width(72).height(38).borderRadius(20).backgroundColor(this.lineColor()).onClick(()=>{
              this.changeMode(this.dark()?'day':'night');
            }).id('mode-toggle');
          }.width('100%');
          this.smallButton('跟随系统',()=>{
            this.changeMode('system');
          });
          Row(){
            this.settingLabel(()=>{
              return '减少动态效果';
            },()=>{
              return '缩短抽签、抽屉与切换动画';
            });
            Toggle({
              type:ToggleType.Switch,isOn:this.preferences.reduceMotion
            }).selectedColor(this.accent()).onChange((v:boolean)=>{
              this.preferences.reduceMotion=v;
              this.saveSettings();
            });
          }.width('100%');
          Row(){
            this.settingLabel(()=>{
              return '降低透明度';
            },()=>{
              return '底部导航使用实色背景';
            });
            Toggle({
              type:ToggleType.Switch,isOn:this.preferences.clearGlass
            }).selectedColor(this.accent()).onChange((v:boolean)=>{
              this.preferences.clearGlass=v;
              this.saveSettings();
            });
          }.width('100%');
        }.surface();
        Column({
          space:16
        }){
          Text('提醒').fontSize(18).fontColor(this.ink()).width('100%');
          Row(){
            this.settingLabel(()=>{
              return '日程通知';
            },()=>{
              return this.permission.notifications?'系统通知已允许':'系统通知尚未允许';
            });
            Toggle({
              type:ToggleType.Switch,isOn:this.preferences.notifications
            }).selectedColor(this.accent()).enabled(!this.busy).onChange((v:boolean)=>{
              this.notificationToggle(v);
            });
          }.width('100%');
          Row(){
            this.settingLabel(()=>{
              return '默认提前时间';
            },()=>{
              return '小时，每条日程也可单独调整';
            });
            TextInput({
              text:String(this.preferences.reminderMinutes/60)
            }).type(InputType.Number).width(78).fontColor(this.ink()).backgroundColor(Color.Transparent).onChange((v:string)=>{
              const n=Number(v);
              if(Number.isFinite(n)&&n>=0&&n<=720){
                this.preferences.reminderMinutes=Math.round(n*60);
              }
            }).onBlur(()=>{
              this.saveSettings();
            });
          }.width('100%');
          Text('已过的提前时间不会补发。系统未接受时会保留失败原因，可重新登记。').fontSize(11).fontColor(this.secondary());
          this.smallButton('重新登记日程提醒',()=>{
            this.notificationToggle(this.preferences.notifications);
          });
          this.smallButton('查看提醒状态',()=>{this.openReminders();});
          this.smallButton('发送后台测试提醒',()=>{
            this.testReminder();
          });
        }.surface();
        Column({
          space:16
        }){
          Text('权限与校园数据').fontSize(18).fontColor(this.ink()).width('100%');
          Row(){
            this.settingLabel(()=>{
              return '同步本人校园信息';
            },()=>{
              return '点击读取时才访问正文，不保存密码';
            });
            Toggle({
              type:ToggleType.Switch,isOn:this.preferences.campusConsent
            }).selectedColor(this.accent()).onChange((v:boolean)=>{
              this.preferences.campusConsent=v;if(!v){this.cancelCampusSync();}
              this.saveSettings();
            });
          }.width('100%');
          Row(){
            this.settingLabel(()=>{
              return '相机';
            },()=>{
              return this.permission.camera?'系统已允许':'使用时请求系统授权';
            });
            this.smallButton('管理',()=>{
              this.openPermissionSettings(true);
            });
          }.width('100%');
          Row(){
            this.settingLabel(()=>{
              return '日历提醒';
            },()=>{
              return this.permission.calendar?'系统已允许':'登记后台提醒时请求系统授权';
            });
          }.width('100%');
          Text('相册和文件由系统选择器逐项授权，无需开放整个存储空间。').fontSize(11).fontColor(this.secondary());
          this.smallButton('清除全部本机个人数据',()=>{this.clearLocalData();});
          this.smallButton('隐私政策',()=>{
            this.context?.startAbility({action:'ohos.want.action.viewData',entities:['entity.system.browsable'],uri:'https://yangbosong-code.github.io/jietuchengshi-privacy/'}).catch((e:Error)=>this.fail(e));
          });
          this.smallButton('打开系统权限设置',()=>{
            this.openPermissionSettings();
          });
          this.smallButton('学习平台 · 课表 / 作业',()=>{
            this.openCampus(CAMPUS_LMS);
          });
        }.surface();
        this.liveButton(()=>'回收站 · '+this.deleted.length,()=>{
          this.screen='recycle';
        });
        if(this.owner!=='guest'){
          this.smallButton('退出登录',()=>{
            this.logout();
          });
        }
        Text('截图成事 0.12.9 · 数据保存在本机').fontSize(11).fontColor(this.secondary()).width('100%').lineHeight(19);
      }.padding({
        left:18,right:18,top:22,bottom:28
      }).width('100%')
    }.width('100%').height('100%').scrollBar(BarState.Off).id('page-settings')
  }
  @Builder
  themePicker() {
    Grid() {
      ForEach(THEMES,(theme:ThemePalette)=>{
        GridItem() {
          Column({space:6}) {
            Stack({alignContent:Alignment.Center}) {
              Row().width('100%').height(32).borderRadius(10).backgroundColor(themeSurface(theme,this.dark()).background);
              Row().width(30).height(20).borderRadius(6).backgroundColor(themeSurface(theme,this.dark()).paper)
                .border({width:0.7,color:themeSurface(theme,this.dark()).line});
              if(this.preferences.themeId===theme.id){
                Text('✓').fontSize(13).fontColor(themeSurface(theme,this.dark()).accent);
              }
            }.width('100%');
            Text(theme.name).fontSize(12).fontColor(this.preferences.themeId===theme.id?this.accent():this.secondary()).maxLines(1);
          }.width('100%').padding(6).borderRadius(12).border({width:1,color:this.preferences.themeId===theme.id?this.accent():Color.Transparent})
            .onClick(()=>{this.preferences.themeId=theme.id;this.saveSettings();}).id('theme-'+theme.id).accessibilityText(theme.name);
        }
      },(theme:ThemePalette)=>theme.id);
    }.columnsTemplate('1fr 1fr 1fr').columnsGap(6).rowsGap(6).height(220).width('100%').scrollBar(BarState.Off)
  }
  @Builder
  detailField(label: string,value: ()=>string) {
    Row({space:14}) {
      Text(label).fontSize(13).fontColor(this.secondary()).width(56);
      Text(value()||'未设置').fontSize(14).fontColor(this.ink()).layoutWeight(1).lineHeight(22);
    }.width('100%').alignItems(VerticalAlign.Top).padding({top:8,bottom:8})
  }
  @Builder
  taskDetail() {
    Column({space:16}) {
      Row() {
        Text('日程详情').fontSize(20).fontWeight(FontWeight.Medium).fontColor(this.ink()).layoutWeight(1);
        Button('关闭').height(38).fontSize(13).fontColor(this.secondary()).backgroundColor(Color.Transparent).onClick(()=>{this.closeSheet();});
      }.width('100%');
      Row({space:8}) {
        Text(this.draft.type||'其他').fontSize(12).fontColor(this.ink()).backgroundColor(this.colors().soft).borderRadius(12).padding({left:10,right:10,top:5,bottom:5});
        Text(this.draft.status).fontSize(12).fontColor(this.secondary());
      }.width('100%');
      Text(this.draft.title).fontSize(24).fontWeight(FontWeight.Medium).fontColor(this.ink()).width('100%').lineHeight(32);
      Column() {
        if(this.draft.type==='作业'){
          if(this.draft.publishedAt){this.detailField('发布',()=>this.draft.publishedAt);}
          if(this.draft.startDate){this.detailField('开始',()=>this.draft.startDate);}
        }else{this.detailField('日期',()=>this.draft.date);this.detailField('时间',()=>this.draft.startTime?this.draft.startTime+(this.draft.endTime?'–'+this.draft.endTime:''):'');}
        if(this.draft.deadline){this.detailField('截止',()=>this.draft.deadline);}
        if(this.draft.type!=='作业'){this.detailField(this.draft.type==='出行'?'出发地':'地点',()=>this.draft.location);if(this.draft.type==='出行'){this.detailField('目的地',()=>this.draft.destination);}}
        this.detailField('提醒',()=>this.draft.reminderState==='未设置'?'未开启':this.draft.reminderState);
        if(this.draft.notes){this.detailField(this.draft.type==='作业'?'作业内容':'备注',()=>this.draft.notes);}
      }.surface();
      Button(this.draft.type==='作业'?(this.draft.status==='已完成'?'恢复为未提交':'✓ 标记为已提交'):this.draft.status==='已完成'?'标记为未完成':this.draft.status==='已取消'?'恢复为待办':'✓ 标记为已完成')
        .width('100%').height(48).backgroundColor(this.accent()).fontColor(this.colors().onAccent).fontSize(15).borderRadius(24).enabled(!this.busy)
        .onClick(()=>{this.status(this.draft,this.draft.status==='待办'?'已完成':'待办');}).id('detail-complete');
      Row({space:10}) {
        Button('编辑日程').layoutWeight(1).height(44).fontColor(this.ink()).backgroundColor(this.colors().soft).borderRadius(22)
          .onClick(()=>{this.sheetMode='edit';this.sheetHeight=Math.round(this.baseHeight*0.92);}).id('detail-edit');
        Button('移入回收站').layoutWeight(1).height(44).fontColor(this.secondary()).backgroundColor(this.card()).borderRadius(22)
          .border({width:0.7,color:this.lineColor()}).enabled(!this.busy).onClick(()=>{this.requestDelete(this.draft);}).id('detail-delete');
      }.width('100%');
      Row({space:10}) {
        if(this.draft.sourceIds.length){this.smallButton('导入原文',()=>{this.showOriginal();});}
        this.smallButton('变更记录',()=>{this.showHistory();});
      }.width('100%');
    }.width('100%').alignItems(HorizontalAlign.Start)
  }
  @Builder
  field(label: string,key: string,placeholder: string='') {
    Column({
      space:7
    }){
      Text(label).fontSize(12).fontColor(this.secondary()).width('100%');
      if(key==='notes'){TextArea({text:fieldValue(this.draft,key),placeholder:placeholder}).fontSize(15).fontColor(this.ink()).backgroundColor(this.card()).borderRadius(12).height(145).enablePreviewText(true).onChange((v:string,p?:PreviewText)=>{if(canCommitText(p?.value)){this.update(key,v);}}).id('field-notes');}else{
      TextInput({
        text:fieldValue(this.draft,key),placeholder:placeholder
      }).fontSize(15).fontColor(this.ink()).placeholderColor(this.secondary()).backgroundColor(this.card()).borderRadius(12).height(46).enablePreviewText(true).onChange((v:string,p?:PreviewText)=>{
        if(canCommitText(p?.value)){
          this.update(key,v);
        }
      }).onFocus(()=>{
        this.sheetHeight=Math.round(this.baseHeight*0.92);
      }).id('field-'+key);
      }
    }.width('100%')
  }
  @Builder
  batchReview() {
    Column({space:12}){
      Row({space:8}){
        Text('核对识别结果').fontSize(22).fontWeight(FontWeight.Medium).fontColor(this.ink()).layoutWeight(1);
        Button('保存 '+this.batchSelected.length+' 条').fontColor(this.colors().onAccent).backgroundColor(this.accent())
          .borderRadius(20).enabled(!this.busy&&this.batchSelected.length>0).onClick(()=>{this.saveBatch();}).id('batch-save');
      }.width('100%');
      Row({space:8}){
        Text('已选 '+this.batchSelected.length+' / '+this.pending.length+' 条').fontSize(13).fontColor(this.secondary()).layoutWeight(1);
        Button(this.batchSelected.length===this.pending.length-this.linkedRows.length?'取消全选':'全选').height(36).fontSize(13)
          .fontColor(this.accent()).backgroundColor(Color.Transparent).enabled(!this.busy).onClick(()=>{
            const available=this.pending.map((_task:TaskRecord,index:number)=>index).filter((index:number)=>!this.linkedRows.includes(index));
            this.batchSelected=this.batchSelected.length===available.length?[]:available;
          }).id('batch-toggle-all');
      }.width('100%');
      if(this.batchNotice){Text(this.batchNotice).fontSize(13).fontColor(this.ink()).width('100%').id('batch-notice');}
      ForEach(this.pending,(task:TaskRecord,index:number)=>{
        Row({space:8}){
          Checkbox({name:String(index),group:'batch'}).select(this.batchSelected.includes(index)).selectedColor(this.accent())
            .accessibilityText('选择 '+(task.title||'待补标题')).enabled(!this.busy&&!this.linkedRows.includes(index)).onChange((value:boolean)=>{
              this.selectBatchItem(index,value);
            }).id('batch-select-'+index);
          Column({space:4}){
            Text(task.title||'待补标题').fontSize(15).fontWeight(FontWeight.Medium).fontColor(this.ink())
              .maxLines(2).textOverflow({overflow:TextOverflow.Ellipsis}).width('100%');
            Text(this.batchSummary(task)).fontSize(12).fontColor(this.secondary()).width('100%');
            if(this.linkedRows.includes(index)){
              Text('已关联已有日程').fontSize(12).fontColor(this.accent()).width('100%');
            }else if(this.screenshotLinks[index]?.length){
              Button('核对疑似重复').height(32).fontSize(12).fontColor(this.accent()).backgroundColor(Color.Transparent)
                .padding(0).enabled(!this.busy).onClick(()=>{this.openScreenshotLinks(index);}).id('batch-related-'+index);
            }
          }.alignItems(HorizontalAlign.Start).layoutWeight(1);
          Button('修改').height(36).fontSize(13).fontColor(this.accent()).backgroundColor(Color.Transparent)
            .enabled(!this.busy&&!this.linkedRows.includes(index)).onClick(()=>{this.editBatchItem(index);}).id('batch-edit-'+index);
        }.width('100%').padding(8).borderRadius(16).backgroundColor(this.card());
      },(task:TaskRecord,index:number)=>index+'-'+task.title+'-'+this.batchSummary(task));
      ForEach(this.batchWarnings,(warning:string)=>{
        Text(warning).fontSize(12).fontColor('#AC6A50').width('100%');
      });
      this.smallButton('查看截图与原文',()=>{this.showOriginal();});
    }.width('100%').alignItems(HorizontalAlign.Start).padding({bottom:24})
  }
  private batchSummary(task: TaskRecord): string {
    if(task.type==='作业'){
      return [task.type,task.context,task.deadline?'截止 '+task.deadline:'截止待核对'].filter((part:string)=>!!part).join(' · ');
    }
    const time=task.startTime+(task.endTime?'–'+task.endTime:'');
    return [task.type,task.date||'日期待核对',time,task.location].filter((part:string)=>!!part).join(' · ');
  }
  @Builder
  editor() {
    Column({
      space:15
    }){
      Row(){
        Text(this.sheetMode==='batchEdit'?'修改第 '+(this.pendingIndex+1)+' 条':this.original.id?'更新日程':this.draft.id?'编辑日程':'新日程'+(this.pending.length>1?' '+(this.pendingIndex+1)+'/'+this.pending.length:'')).fontSize(23).fontWeight(FontWeight.Medium).fontColor(this.ink());
        Blank();
        Button(this.sheetMode==='batchEdit'?'应用修改':'保存').fontColor(this.colors().onAccent).backgroundColor(this.accent()).borderRadius(20).enabled(!this.busy).onClick(()=>{
          if(this.sheetMode==='batchEdit'){this.applyBatchItem();}else{this.saveDraft();}
        }).id('save-task');
      }.width('100%');
      if(this.sheetMode==='batchEdit'){
        this.smallButton('返回核对',()=>{this.sheetMode='batch';});
      }
      ForEach(this.warnings,(w:string)=>{
        Text(w).fontSize(12).fontColor('#AC6A50').width('100%');
      });
      this.field('任务','title','需要做什么');
      Scroll(){
        Row({
          space:7
        }){
          ForEach(TASK_TYPES,(type:string)=>{
            Button(type).height(36).fontSize(12).fontColor(this.draft.type===type?this.ink():this.secondary()).backgroundColor(this.draft.type===type?this.colors().soft:Color.Transparent).onClick(()=>{
              this.update('type',type);
            });
          });
        }
      }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%');
      if(this.draft.type==='作业'){
        this.field('所属课程（可不填）','context','课程名称');
        this.field('发布日期（可不填）','publishedAt','YYYY-MM-DD');
        this.field('开始日期（可不填）','startDate','YYYY-MM-DD');
        this.field('截止日期与时间','deadline','YYYY-MM-DD HH:mm');
        this.field('作业内容','notes','需要提交哪些内容');
      }else{
        this.field('日期','date','YYYY-MM-DD');
        Row({space:12}){Column(){this.field('开始','startTime','HH:mm');}.layoutWeight(1);Column(){this.field('结束','endTime','HH:mm');}.layoutWeight(1);}.width('100%');
        this.field(this.draft.type==='出行'?'出发地点':'地点','location','在哪里');
        if(this.draft.type==='出行'){this.field('到达地点','destination','目的地或到达站');}
        this.field('备注','notes','补充说明');
      }
      Row(){
        this.settingLabel(()=>{
          return '提前提醒';
        },()=>{
          return '分钟；0 表示到点提醒';
        });
        TextInput({
          text:String(this.draft.reminderMinutes===undefined?this.preferences.reminderMinutes:this.draft.reminderMinutes)
        }).type(InputType.Number).fontColor(this.ink()).backgroundColor(this.card()).width(90).onChange((v:string)=>{
          const n=Number(v);
          if(Number.isFinite(n)&&n>=0&&n<=43200&&Math.round(n)!==this.draft.reminderMinutes){
            this.draft.reminderMinutes=Math.round(n);
            this.dirty=true;
          }
        });
      }.width('100%');
      if(this.draft.reminderState!=='未设置'){
        Text(this.draft.reminderState).fontSize(11).fontColor(this.secondary()).width('100%');
      }
      if(this.sheetMode!=='batchEdit'&&this.transcript&&!this.draft.id){
        this.smallButton('查看 / 修正原文',()=>{
          this.sheetMode='text';
        });
        if(this.matched.length){
          Text('可能与现有日程有关').fontSize(13).fontColor(this.secondary()).width('100%');
          ForEach(this.matched,(t:TaskRecord)=>{
            this.smallButton('更新「'+t.title+'」',()=>{
              this.chooseUpdate(t);
            });
          });
        }
      }
      if(this.sheetMode!=='batchEdit'&&(this.active.id||this.draft.sourceIds.length)){
        this.smallButton('查看导入原文',()=>{
          this.showOriginal();
        });
      }
      if(this.draft.id){
        Row({
          space:8
        }){
          this.smallButton('变更记录',()=>{
            this.showHistory();
          });
          this.smallButton('取消日程',()=>{
            this.status(this.draft,'已取消');
          });
          this.smallButton('删除',()=>{
            this.requestDelete(this.draft);
          });
        }.width('100%');
      }
    }.width('100%').padding({
      bottom:32
    })
  }
  @Builder
  profileField(label: string,value: string,change: (v:string)=>void) {
    Column({
      space:6
    }){
      Text(label).fontSize(12).fontColor(this.secondary()).width('100%');
      TextInput({
        text:value
      }).fontColor(this.ink()).backgroundColor(this.card()).enablePreviewText(true).onChange((v:string,p?:PreviewText)=>{
        if(canCommitText(p?.value)){
          this.dirty=true;
          change(v);
        }
      });
    }.width('100%')
  }
  @Builder
  sheet() {
    Scroll(){
      Column({
        space:18
      }){
        if(this.sheetMode==='import'){
          Text('录入日程').fontSize(24).fontColor(this.ink()).width('100%');
          if(this.sharedImage.uri){
            this.importOption('打开分享的截图','识别图片中的日程',()=>{this.importSharedImage();});
          }
          this.importOption('拍照','打开相机拍摄',()=>{this.importFrom('camera');});
          this.importOption('从相册选择','一次选择一张图片',()=>{this.importFrom('album');});
          this.importOption('文件读入','图片 / PDF / Word / 文本',()=>{this.importFrom('file');});
          this.importOption('手动添加','自行填写核心任务',()=>{this.newSchedule();});
          this.importOption('从思源学堂导入','查看已同步作业，核对后添加',()=>{this.sheetOpen=false;this.campusPage='作业';this.screen='courses';});
        }
        else if(this.sheetMode==='detail'){
          this.taskDetail();
        }
        else if(this.sheetMode==='fortune'){
          this.fortuneCard();
        }
        else if(this.sheetMode==='edit'||this.sheetMode==='batchEdit'){
          this.editor();
        }
        else if(this.sheetMode==='batch'){
          this.batchReview();
        }
        else if(this.sheetMode==='batchSaved'){
          Text('已保存 '+this.batchSaved.length+' 条事项').fontSize(24).fontWeight(FontWeight.Medium).fontColor(this.ink()).width('100%').id('batch-result');
          if(this.batchNotice){Text(this.batchNotice).fontSize(13).fontColor(this.secondary()).width('100%');}
          Button('完成').width('100%').backgroundColor(this.accent()).fontColor(this.colors().onAccent).enabled(!this.busy)
            .onClick(()=>{this.closeSheet();}).id('batch-done');
          Button('撤销本次导入').width('100%').backgroundColor(this.card()).fontColor(this.accent()).enabled(!this.busy)
            .onClick(()=>{this.undoBatch();}).id('batch-undo');
        }
        else if(this.sheetMode==='text'){
          Text('通知原文').fontSize(23).fontColor(this.ink()).width('100%');
          TextArea({
            text:this.transcript,placeholder:'粘贴或输入通知文字。多条通知用空行分开。'
          }).height(260).fontColor(this.ink()).backgroundColor(this.card()).enablePreviewText(true).onChange((v:string,p?:PreviewText)=>{
            if(canCommitText(p?.value)){
              this.transcript=v;
              this.dirty=true;
            }
          });
          this.smallButton('整理日程',()=>{
            this.analyze();
          });
          Text('自动整理时间、地点和类型，保存前可以修改。').fontSize(12).fontColor(this.secondary());
        }
        else if(this.sheetMode==='merge'){
          Text('确认变更').fontSize(23).fontColor(this.ink()).width('100%');
          ForEach(this.warnings,(warning:string)=>{Text(warning).fontSize(12).fontColor('#AC6A50').width('100%');});
          Text(this.original.title).fontSize(15).fontColor(this.secondary()).width('100%');
          ForEach(this.screenshotChangeKeys.length?this.screenshotChangeKeys:FIELD_KEYS.filter((k:string)=>fieldValue(this.draft,k)!==fieldValue(this.original,k)&&(!!fieldValue(this.draft,k)||this.selectedKeys.includes(k))),(key:string)=>{
            Row({
              space:10
            }){
              Checkbox({
                name:key,group:'merge'
              }).select(this.selectedKeys.includes(key)).selectedColor(this.accent()).onChange((v:boolean)=>{
                this.selectedKeys=v?[...this.selectedKeys,key]:this.selectedKeys.filter((k:string)=>k!==key);
              });
              Column({
                space:6
              }){
                Text(FIELD_LABELS[FIELD_KEYS.indexOf(key)]).fontSize(12).fontColor(this.secondary());
                Text((fieldValue(this.original,key)||'空')+' → '+(fieldValue(this.draft,key)||'空')).fontSize(14).fontColor(this.ink()).id('notice-diff-'+key);
              }.layoutWeight(1).alignItems(HorizontalAlign.Start);
            }.width('100%');
          });
          if(this.screenshotChangeKeys.length){
            Button('确认更新').backgroundColor(this.accent()).fontColor(this.colors().onAccent)
              .enabled(this.selectedKeys.length>0&&!this.busy).onClick(()=>{this.saveDraft();}).id('confirm-notice-update');
          }else{
            this.smallButton('确认更新',()=>{this.saveDraft();});
          }
          this.smallButton('返回编辑',()=>{
            this.original=new TaskRecord();
            const screenshot=this.screenshotChangeKeys.length>0;
            this.screenshotChangeKeys=[];
            this.sheetMode=screenshot?'screenshot-links':'edit';
          });
        }
        else if(this.sheetMode==='screenshot-links'){
          Text('核对已有日程').fontSize(23).fontColor(this.ink()).width('100%').id('screenshot-link-title');
          Text(this.pending[this.pendingIndex]?.title||'截图日程').fontSize(15).fontColor(this.secondary()).width('100%');
          ForEach(this.screenshotLinks[this.pendingIndex]||[],(link:ScreenshotLink)=>{
            Column({space:8}){
              Text(link.task.title).fontSize(17).fontWeight(FontWeight.Medium).fontColor(this.ink()).width('100%');
              Text(this.searchSummary(link.task)).fontSize(13).fontColor(this.secondary()).width('100%');
              Text(link.reason).fontSize(12).fontColor(this.secondary()).width('100%');
              Button(link.change.keys.length?'核对变更':'关联这张图').backgroundColor(this.accent()).fontColor(this.colors().onAccent)
                .enabled(!this.busy).onClick(()=>{
                  if(link.change.keys.length){this.reviewScreenshotChange(link);}
                  else{this.attachScreenshot(link);}
                }).id('review-screenshot-'+link.task.id);
            }.surface();
          },(link:ScreenshotLink)=>link.task.id);
          if(this.linkFromBatch){
            this.smallButton('返回核对列表',()=>{this.sheetMode='batch';});
          }else{
            this.smallButton('继续新建',()=>{this.newFromScreenshot();});
          }
        }
        else if(this.sheetMode==='duplicates'){
          Text('已经录入的日程').fontSize(23).fontColor(this.ink());
          ForEach(this.matched,(t:TaskRecord)=>{
            this.smallButton(t.title,()=>{
              this.edit(t);
            });
          });
        }
        else if(this.sheetMode==='original'){
          Text('导入原文').fontSize(23).fontColor(this.ink());
          if(this.originalPreview){
            Image(this.originalPreview).width('100%')
              .height(Math.min(400,Math.max(96,340*this.active.height/Math.max(1,this.active.width))))
              .objectFit(ImageFit.Contain).id('imported-source-image');
          }else if(this.active.path&&['offline','system'].includes(this.active.mode)){
            Text(this.originalPreviewError?'原图无法打开':'正在打开原图…').fontSize(13).fontColor(this.secondary());
          }
          Text(this.transcript||'没有读取到文字').fontSize(14).lineHeight(23).fontColor(this.ink());
          if(this.recordReturn!=='batch'){this.smallButton('重新整理原文',()=>{this.reparseOriginal();});}
          this.liveButton(()=>this.recordReturn==='detail'?'返回详情':this.recordReturn==='batch'?'返回核对':'返回编辑',()=>{
            this.sheetMode=this.recordReturn;
          });
        }
        else if(this.sheetMode==='history'){
          Text('变更记录').fontSize(23).fontColor(this.ink()).width('100%');
          ForEach(this.history,(h:HistoryRecord)=>{
            Column({
              space:8
            }){
              Text(h.action).fontSize(16).fontColor(this.ink());
              Text(new Date(h.at).toLocaleString()).fontSize(11).fontColor(this.secondary());
              Text(h.changes.join('\n')||'记录保存').fontSize(12).fontColor(this.secondary());
              if(h.before){
                this.smallButton('恢复此操作之前的版本',()=>{
                  this.restore(h);
                });
              }
            }.surface();
          });
          if(!this.history.length){Text('暂无变更记录').fontSize(14).fontColor(this.secondary());}
          this.liveButton(()=>this.recordReturn==='detail'?'返回详情':'返回编辑',()=>{this.sheetMode=this.recordReturn;});
        }
        else if(this.sheetMode==='campus-login'){
          Text('校园登录').fontSize(23).fontColor(this.ink()).width('100%');
          if(this.campusSyncing){
            LoadingProgress().width(32).height(32).color(this.accent());
            Text('正在载入演示资料，完成后自动返回。').fontSize(13).fontColor(this.secondary());
          }else{
            Row({space:10}){
              this.smallButton('校方认证',()=>{this.campusLoginChoice='school';this.demoPassword='';});
              this.smallButton('演示登录',()=>{this.campusLoginChoice='demo';});
            }.width('100%');
            if(this.campusLoginChoice==='demo'){
              Text('本地演示 · 课表、作业和考试均为虚构数据').fontSize(13).fontColor(this.secondary()).width('100%');
              TextInput({text:this.demoUsername,placeholder:'演示账号'})
                .onChange((value:string)=>{this.demoUsername=value;}).id('demo-username');
              TextInput({text:this.demoPassword,placeholder:'演示密码'}).type(InputType.Password)
                .onChange((value:string)=>{this.demoPassword=value;}).id('demo-password');
              if(this.demoLoginError){Text(this.demoLoginError).fontSize(13).fontColor(this.accent()).width('100%');}
              Button('登录演示').onClick(()=>{this.loginDemoCampus();}).id('demo-login-submit');
            }else{
              Text('请在西安交大统一身份认证页面填写本人账号。').fontSize(13).fontColor(this.secondary()).width('100%');
              Button('继续校方认证').onClick(()=>{
                this.sheetOpen=false;
                this.startCampusSync();
              }).id('school-login-submit');
            }
          }
        }
        else if(this.sheetMode==='profile'){
          Text('个人资料').fontSize(23).fontColor(this.ink()).width('100%');
          this.profileField('姓名',this.profile.name,(v:string)=>{
            this.profile.name=v;
            this.dirty=true;
          });
          this.profileField('昵称',this.profile.nickname,(v:string)=>{
            this.profile.nickname=v;
            this.dirty=true;
          });
          this.profileField('学校',this.profile.school,(v:string)=>{
            this.profile.school=v;
            this.dirty=true;
          });
          this.profileField('学号',this.profile.studentId,(v:string)=>{
            this.profile.studentId=v;
            this.dirty=true;
          });
          this.profileField('班级',this.profile.className,(v:string)=>{
            this.profile.className=v;
            this.dirty=true;
          });
          this.profileField('性别',this.profile.gender,(v:string)=>{
            this.profile.gender=v;
            this.dirty=true;
          });
          Row({space:12}){
            this.profileAvatar('profile-photo-preview');
            this.smallButton('从相册选择头像',()=>{this.chooseAvatar();});
          }.width('100%');
          this.profileField('头像文字 / Emoji',this.profile.avatar,(v:string)=>{
            this.profile.avatar=v.slice(0,4);
            this.dirty=true;
          });
          if(this.profile.avatarPath){
            this.smallButton('改用文字头像',()=>{
              const next=JSON.parse(JSON.stringify(this.profile)) as Profile;
              next.avatarPath='';
              this.profile=next;
              this.avatarImage=undefined;
              this.dirty=true;
            });
          }
          Text('编辑资料不会改变登录账号和数据归属。').fontSize(11).fontColor(this.secondary());
          this.smallButton('保存资料',()=>{
            if(this.busy){return;}
            this.busy=true;
            this.repo.writeValue('profile',JSON.stringify(this.profile)).then(()=>{
              this.dirty=false;
              this.sheetOpen=false;
              this.toast('已保存');
            }).catch((e:Error)=>this.fail(e)).finally(()=>{this.busy=false;});
          });
        }
        else if(this.sheetMode==='water'){
          this.waterSheet();
        }
        else if(this.sheetMode==='campus'){
          Text('校园页面').fontSize(23).fontColor(this.ink()).width('100%');
          Text(this.campusStatus).fontSize(13).fontColor(this.secondary());
          if(this.campusStudent){
            Text('学号：'+this.campusStudent+' '+this.campusName).fontSize(15).fontColor(this.ink());
            if(this.campusResult.className){Text('班级：'+this.campusResult.className).fontSize(13).fontColor(this.secondary());}
            if(this.campusResult.gender){Text('性别：'+this.campusResult.gender).fontSize(13).fontColor(this.secondary());}
            this.smallButton('确认账号并切换本地空间',()=>{
              this.confirmCampus();
            });
          }
          ForEach(this.campusWarnings,(warning:string)=>{
            Text(warning).fontSize(12).fontColor(this.secondary()).width('100%');
          });
          if(this.campusCourses.length){
            Text('课表预览 · '+this.campusSelected.length+' / '+this.campusCourses.length).fontSize(17).fontColor(this.ink());
            ForEach(this.campusCourses,(course:Course)=>{
              Row({space:10}){
                Checkbox().select(this.campusSelected.includes(course.id)).onChange((checked:boolean)=>{
                  this.campusSelected=checked?this.campusSelected.concat(course.id):this.campusSelected.filter((id:string)=>id!==course.id);
                });
                Column({space:5}){
                  Text(course.name).fontSize(15).fontColor(this.ink());
                  Text(course.date+' '+course.start+'–'+course.end+' '+course.location).fontSize(12).fontColor(this.secondary());
                }.layoutWeight(1).alignItems(HorizontalAlign.Start);
              }.width('100%');
            },(course:Course)=>course.id);
            this.smallButton('保存所选课程',()=>{this.importCampusCourses();});
          }
          this.smallButton('预览并导入作业 / 日程',()=>{
            this.campusImport();
          });
          Text(this.campusText.slice(0,1500)).fontSize(12).fontColor(this.secondary());
        }
        if(this.sheetMode!=='import'){Button('关闭').fontColor(this.secondary()).backgroundColor(Color.Transparent).onClick(()=>{this.closeSheet();});}
      }.width('100%').alignItems(HorizontalAlign.Start).padding({
        left:24,right:24,top:16,bottom:36
      })
    }.height('100%').width('100%').align(Alignment.TopStart).scrollBar(BarState.Off)
  }
  @Builder
  waterSheet() {
    Text('喝水记录').fontSize(23).fontColor(this.ink()).width('100%');
    Row({
      space:10
    }){
      TextInput({
        text:this.customWater,placeholder:'mL'
      }).type(InputType.Number).fontColor(this.ink()).backgroundColor(this.card()).layoutWeight(1).onChange((v:string)=>{
        this.customWater=v;
      });
      this.smallButton('记录',()=>{
        this.drink(Number(this.customWater));
      });
    }.width('100%');
    this.profileField('每日目标 mL',String(this.companion.goal),(v:string)=>{
      const n=Number(v);
      if(n>=250&&n<=5000){
        this.companion.goal=n;
      }
    });
    this.profileField('常用杯量 mL',String(this.companion.cup),(v:string)=>{
      const n=Number(v);
      if(n>=10&&n<=1000){
        this.companion.cup=n;
      }
    });
    Row(){
      this.settingLabel(()=>{
        return '喝水系统提醒';
      },()=>{
        return '一次登记未来三天内最多12条，打开后可续订';
      });
      Toggle({
        type:ToggleType.Switch,isOn:this.companion.waterReminder
      }).selectedColor(this.accent()).onChange((v:boolean)=>{
        this.companion.waterReminder=v;
        this.dirty=true;
      });
    }.width('100%');
    this.profileField('开始时刻（0–22 点）',String(this.companion.waterStart),(v:string)=>{
      this.companion.waterStart=Number(v);
    });
    this.profileField('结束时刻（1–23 点）',String(this.companion.waterEnd),(v:string)=>{
      this.companion.waterEnd=Number(v);
    });
    this.profileField('间隔（分钟，至少30）',String(this.companion.waterInterval),(v:string)=>{
      this.companion.waterInterval=Number(v);
    });
    this.profileField('免打扰开始（0–23点）',String(this.companion.waterQuietStart),(v:string)=>{this.companion.waterQuietStart=Number(v);});
    this.profileField('免打扰结束（0–23点）',String(this.companion.waterQuietEnd),(v:string)=>{this.companion.waterQuietEnd=Number(v);});
    this.smallButton('保存并更新提醒',()=>{
      if(this.context&&this.companion.waterReminder){this.permissions.notifications(this.context).then((ok:boolean)=>{if(ok){this.waterReminders();}else{this.toast('请在系统设置中允许通知后重试');}});}else{this.waterReminders();}
    });
    Text('今天的记录 · 可撤销').fontSize(14).fontColor(this.secondary());
    ForEach(this.companion.drinks.filter((d:Drink)=>dayKey(d.at)===dayKey()).slice().reverse(),(d:Drink)=>{
      Row(){
        Text(new Date(d.at).toLocaleTimeString()+' '+d.ml+' mL').fontSize(14).fontColor(this.ink());
        Blank();
        Button('撤销').backgroundColor(Color.Transparent).fontColor(this.accent()).onClick(()=>{
          this.removeDrink(d.id);
        });
      }.width('100%');
    },(d:Drink)=>d.id);
  }
  @Builder
  campus() {
    CampusWeb({
      initialUrl:this.campusUrl,dark:this.dark(),palette:this.palette,
      onClose:()=>{this.screen='home';},
      onRead:(snapshot:CampusSnapshot)=>{this.receiveCampus(snapshot);},
      onNavigate:(url:string)=>{
        this.campusStudent='';
        if(loginPage(url)){this.campusSessionOwner='';}
      }
    })
  }
  @Builder
  recycle() {
    Scroll(){
      Column({
        space:16
      }){
        this.pageTitle('回收站');
        if(!this.deleted.length){
          Text('回收站为空').fontSize(20).fontColor(this.secondary());
        }
        ForEach(this.deleted,(t:TaskRecord)=>{
          Row(){
            Text(t.title).fontSize(16).fontColor(this.ink()).layoutWeight(1);
            this.smallButton('恢复',()=>{
              this.recover(t);
            });
          }.surface();
        });
      }.padding(24).width('100%')
    }.height('100%').width('100%')
  }
  build() {
    Stack({
      alignContent:Alignment.Bottom
    }){
      PdfHost();
      if(this.campusRequest>0){
        CampusSession({trigger:this.campusRequest,term:this.campusCache.term,scope:this.campusScope,showing:this.campusAuth,
          onAuth:(request:number,visible:boolean,hint:string)=>{
            if(request!==this.campusRequest){return;}
            if(visible&&!this.campusInteractive){this.finishCampusSync(request,'校园登录已过期，请重新连接');return;}
            this.campusAuth=visible;this.campusSyncHint=hint;
          },
          onBatch:(batch:CampusBatch)=>this.receiveCampusBatch(batch),
          onFinish:(request:number,error:string)=>{this.finishCampusSync(request,error);},onCancel:()=>{this.cancelCampusSync();}})
          .zIndex(this.campusAuth?80:0);
      }
      if(this.ready){
        Stack({alignContent:Alignment.TopStart}){
        if(this.screen==='home'){
          Column(){
            Swiper(this.swiper){
              this.home();
              this.toolbox();
              this.fun();
              this.settings();
            }.index(this.currentTab).cachedCount(2).indicator(false).loop(false).disableSwipe(this.sheetOpen).duration(this.preferences.reduceMotion?0:220).onChange((i:number)=>{
              this.currentTab=i;
              this.dockProgress=i;
            }).onContentDidScroll((_selected:number,index:number,position:number,_length:number)=>{
              this.dockProgress=Math.max(0,Math.min(3,index-position));
            }).width('100%').layoutWeight(1);
            PlannerDock({
              progress:$dockProgress,selected:this.currentTab,palette:this.palette,dark:this.dark(),clearGlass:this.preferences.clearGlass,disabled:this.busy,onSelect:(i:number)=>{
                this.selectTab(i);
              }
            });
          }.width('100%').height('100%');
        }
        else if(this.screen==='schedule'){
          this.schedule();
        }
        else if(this.screen==='work-overview'){
          this.workOverviewPage();
        }
        else if(this.screen==='reminders'){
          this.reminderCenter();
        }
        else if(this.screen==='search'){
          this.searchPage();
        }
        else if(this.screen==='courses'){
          this.campusHub();
        }
        else if(this.screen==='local-courses'){this.coursePage();}
        else if(this.screen==='campus'){
          this.campus();
        }
        else if(this.screen==='recycle'){
          this.recycle();
        }
        else if(this.screen==='camera'){
          CameraCapture({
            onCapture:(path:string)=>{
              this.consume(path);
            },onCancel:()=>{
              this.screen='home';
            }
          });
        }
        }.width('100%').height('100%').backgroundColor(this.colors().background).zIndex(1);
      }
      else{
        Column({
          space:18
        }){
          LoadingProgress().width(32).height(32);
          Text(this.message||'正在打开').fontColor(this.secondary());
        }.width('100%').height('100%').justifyContent(FlexAlign.Center);
      }
      if(this.busy&&!this.sheetOpen){
        Row({
          space:12
        }){
          LoadingProgress().width(22).height(22);
          Text(this.message||'正在处理').fontSize(13).fontColor(this.ink());
        }.padding(16).borderRadius(18).backgroundColor(this.card()).margin({
          bottom:110
        }).hitTestBehavior(HitTestMode.Block);
      }
      if(this.launch){
        Stack(){
          Row().width('100%').height('100%').backgroundColor(this.dark()?'#242522':'#FFFFFF');
          Column({
            space:20
          }){
            Image($r('app.media.screen_mark')).width(68).height(68);
            Text('截图成事').fontSize(25).fontWeight(FontWeight.Medium).fontColor(this.ink());
          }.opacity(this.launchOpacity).width('100%').height('100%').justifyContent(FlexAlign.Center);
        }.opacity(this.launchCover).width('100%').height('100%').hitTestBehavior(HitTestMode.Block);
      }
    }.height('100%').width('100%').backgroundColor(this.colors().background).onAreaChange((_old:Area,area:Area)=>{
      if(!this.sheetOpen){
        this.baseHeight=Number(area.height);
      }
    }).bindSheet($$this.sheetOpen,this.sheet(),{
      detents:this.sheetMode==='import'?[Math.round(this.baseHeight*0.62)]:[Math.round(this.baseHeight*0.56),Math.round(this.baseHeight*0.92)],detentSelection:this.sheetHeight,onDetentsDidChange:(height:number)=>{
        const value=this.getUIContext().px2vp(height);
        this.sheetHeight=[0.24,0.56,0.92].map((f:number)=>Math.round(this.baseHeight*f)).sort((a:number,b:number)=>Math.abs(a-value)-Math.abs(b-value))[0];
      },preferType:SheetType.BOTTOM,dragBar:true,showClose:false,backgroundColor:this.colors().background,maskColor:this.dark()?'#881A1514':'#553C2A20',radius:{
        topLeft:28,topRight:28
      },scrollSizeMode:ScrollSizeMode.CONTINUOUS,keyboardAvoidMode:deviceInfo.sdkApiVersion>=13?SheetKeyboardAvoidMode.TRANSLATE_AND_RESIZE:undefined,onWillDismiss:(action:DismissSheetAction)=>{
        if(!this.busy&&!this.dirty){
          action.dismiss();
        }
        else{
          this.closeSheet();
        }
      },onDisappear:()=>{
        this.dirty=false;
        this.originalSequence++;
        this.originalPreview=undefined;
        this.originalPreviewError=false;
      }
    })
  }
}

