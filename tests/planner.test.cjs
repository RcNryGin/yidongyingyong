const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const ts=require(path.join(process.env.DEVECO_HOME,'tools/hvigor/hvigor/node_modules/typescript'));
require.extensions['.ts']=(m,f)=>m._compile(ts.transpileModule(fs.readFileSync(f,'utf8'),{
  compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2020}
}).outputText,f);
const {TaskRecord,SourceRecord}=require('../entry/src/main/ets/domain/Models.ts');
const {Course}=require('../entry/src/main/ets/domain/Timeline.ts');
const {CampusCache,CampusAssignment,CampusCourse,CampusExam,TermConfig}=require('../entry/src/main/ets/domain/CampusSync.ts');
const {schedulingConflicts,workOverview}=require('../entry/src/main/ets/domain/Planner.ts');
const {plannedReminderAt,reminderResult,canRetryReminder,staleReminderId}=require('../entry/src/main/ets/domain/ReminderStatus.ts');
const task=data=>Object.assign(new TaskRecord(),data);
const titles=items=>items.map(item=>item.task.title);
const now=new Date(2027,1,8,9).getTime();
const homework=(title,deadline,status='待办')=>task({title,deadline,status,type:'作业'});
const date='2027-02-08';
const local=[
  homework('次日','2027-02-09 09:00'),homework('恰好48小时','2027-02-10 09:00'),
  homework('刚超过48小时','2027-02-10 09:01'),homework('昨日逾期','2027-02-07'),
  homework('今日日期截止',date),homework('无完整日期','02-08'),
  homework('已提交','2027-02-07','已完成'),homework('作废','2027-02-07','已取消'),
  task({title:'进行中考试',type:'考试',date,startTime:'08:00',endTime:'10:00'}),
  task({title:'已结束考试',type:'考试',date,startTime:'07:00',endTime:'08:30'})
];
const cache=new CampusCache();
const result=workOverview(local,cache,[],now);
assert.deepEqual(titles(result.soon),['今日日期截止','次日','恰好48小时']);
assert.deepEqual(titles(result.overdue),['昨日逾期']);
assert.deepEqual(titles(result.completed),['已提交']);
assert.deepEqual(titles(result.other),['刚超过48小时','无完整日期']);
assert.deepEqual(titles(result.exams),['进行中考试']);
console.log('PASS 作业总览按日期、48 小时边界和完成状态归类，考试按结束时间过滤');

local[0].sourceIds=['linked-source'];
cache.assignments.push(
  Object.assign(new CampusAssignment(),{id:'linked',title:'不要重复显示',deadline:'2027-02-09 09:00'}),
  Object.assign(new CampusAssignment(),{id:'unlinked',title:'尚未导入的校园作业',deadline:'2027-02-09 09:00'}),
  Object.assign(new CampusAssignment(),{id:'submitted',title:'校园已交',submissionKnown:true,submitted:true})
);
cache.exams.push(Object.assign(new CampusExam(),{id:'upcoming',name:'即将考试',date:'2027-02-12'}));
const source=Object.assign(new SourceRecord(),{id:'linked-source',hash:'campus11:assignment:linked'});
const combined=workOverview(local,cache,[source],now);
assert(!titles(combined.soon).includes('不要重复显示'));
assert(titles(combined.soon).includes('尚未导入的校园作业'));
assert(titles(combined.completed).includes('校园已交'));
assert.deepEqual(titles(combined.exams),['进行中考试','即将考试']);
console.log('PASS 已同步作业与考试进入总览，已关联事项按本地状态展示');

const meeting=task({title:'会议',type:'会议',date,startTime:'14:00',endTime:'14:30'});
const course=Object.assign(new Course(),{name:'编译原理',date,start:'13:50',end:'14:15'});
const campus=new CampusCache();
campus.configs.push(Object.assign(new TermConfig(),{term:'t',monday:date}));
campus.courses.push(
  Object.assign(new CampusCourse(),{id:'duplicated',name:course.name,date,start:course.start,end:course.end}),
  Object.assign(new CampusCourse(),{id:'recurring',name:'实验课',term:'t',weekday:1,weeks:[1],start:'14:05',end:'14:25'}),
  Object.assign(new CampusCourse(),{id:'bad',name:'节次待核对',term:'t',weekday:1,weeks:[1]})
);
campus.exams.push(
  Object.assign(new CampusExam(),{name:'冲突考试',date,start:'14:20',end:'15:00'}),
  Object.assign(new CampusExam(),{name:'接续考试',date,start:'14:30',end:'15:30'}),
  Object.assign(new CampusExam(),{name:'时间未知',date})
);
assert.deepEqual(schedulingConflicts(meeting,[],[course],campus).map(t=>t.title),['编译原理','实验课','冲突考试']);
assert.deepEqual(schedulingConflicts(task({...meeting,type:'作业'}),[],[course],campus),[]);
console.log('PASS 会议检查本地课表、按周课表和考试，相邻时间和重复课程不误报');

const scheduled=homework('提醒测试','2027-02-09 09:00');
const at=plannedReminderAt(scheduled,300);
assert.equal(at,new Date(2027,1,9,4).getTime());
assert.equal(reminderResult(scheduled,true,false,300,now),'系统通知已关闭');
assert.equal(canRetryReminder(scheduled,true,false,300,now),false);
assert.equal(canRetryReminder(scheduled,true,true,300,now),true);
scheduled.reminderState='登记失败：系统日历权限未允许';
assert.equal(reminderResult(scheduled,true,true,300,now),scheduled.reminderState);
scheduled.reminderId=-22;
scheduled.reminderAt=at;
scheduled.reminderState='已登记至系统日历';
assert.equal(reminderResult(scheduled,true,true,300,now),scheduled.reminderState);
assert.equal(canRetryReminder(scheduled,true,true,300,now),false);
assert.equal(reminderResult(scheduled,true,true,300,at),'提醒时间已过');
scheduled.reminderState='新提醒已登记，旧提醒取消失败：-19';
assert.equal(staleReminderId(scheduled),-19);
assert.equal(canRetryReminder(scheduled,true,true,300,now),true);
console.log('PASS 提醒识别权限关闭、失败原因、已登记和过期，重试跳过成功项');
