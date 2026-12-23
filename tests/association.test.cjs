const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const ts=require(path.join(process.env.DEVECO_HOME,'tools/hvigor/hvigor/node_modules/typescript'));
require.extensions['.ts']=(m,f)=>m._compile(ts.transpileModule(fs.readFileSync(f,'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2020}}).outputText,f);
const M=require('../entry/src/main/ets/domain/Models.ts'),A=require('../entry/src/main/ets/domain/Association.ts');
const {reviewScreenshot}=require('../entry/src/main/ets/domain/ScreenshotReview.ts');
const {screenshotCandidates}=require('../entry/src/main/ets/domain/ScreenshotCandidates.ts');
const {mergeUpdate,eventAt}=require('../entry/src/main/ets/domain/Timeline.ts');
let count=0;function test(name,fn){fn();count++;console.log('PASS '+name)}
function task(id,title='课程作业',date='2026-12-10'){const t=new M.TaskRecord();t.id=id;t.title=title;t.type='作业';t.deadline=date+' 23:59';return t}
test('同名不同周的作业不会被当成同一件事',()=>{assert.equal(A.rankMatches(task('new'),[task('other','课程作业','2026-12-17')]).length,0)});
test('不同课程的同名事项保持独立',()=>{const a=task('a'),b=task('b');a.context='数据库';b.context='操作系统';assert.equal(A.rankMatches(a,[b]).length,0)});
test('不同车次不能只凭相近标题关联',()=>{const a=task('a','G970 出行'),b=task('b','G971 出行');a.type=b.type='出行';assert.equal(A.rankMatches(a,[b]).length,0)});
test('相同日期不同举行时间视作不同场次',()=>{const a=task('a','学术讲座'),b=task('b','学术讲座');a.type=b.type='活动';a.startTime='09:00';b.startTime='19:00';assert.equal(A.rankMatches(a,[b]).length,0)});
test('明确延期语义允许候选并展示日期差异',()=>{const a=task('a','课程作业延期通知','2026-12-17'),b=task('b');const m=A.rankMatches(a,[b]);assert.equal(m.length,1);assert.equal(m[0].level,'存在差异');assert(m[0].conflicts.some(x=>x.includes('日期不同')));assert.equal(b.deadline,'2026-12-10 23:59')});
test('课程日期一致的候选排在缺少依据的同名项之前',()=>{const a=task('a'),b=task('b'),c=task('c');a.context=b.context='数据库';c.deadline='';assert.equal(A.rankMatches(a,[c,b])[0].task.id,'b')});
test('同一来源已关联项优先标记而非重复附加',()=>{const a=task('a'),b=task('b');const s=new M.SourceRecord();s.id='image';b.sourceIds=['image'];const m=A.rankMatches(a,[b],s);assert.equal(m[0].level,'已关联');assert(m[0].alreadyLinked);assert.equal(b.sourceIds.length,1)});
test('删除事项排除且重复记录去重',()=>{const a=task('a'),b=task('b'),c=task('c');c.status='已删除';assert.equal(A.rankMatches(a,[b,b,c]).length,1)});
test('地点变化保留差异提示',()=>{const a=task('a'),b=task('b');a.location='一号楼';b.location='二号楼';assert(A.rankMatches(a,[b])[0].conflicts.includes('地点不同'))});
test('低信息通用标题不产生仅凭名称的关联',()=>{const a=task('a','会议'),b=task('b','会议');a.deadline=b.deadline='';assert.equal(A.rankMatches(a,[b]).length,0)});
test('同分候选按更新时间及ID稳定排序',()=>{const a=task('a'),b=task('b'),c=task('c');b.updatedAt=c.updatedAt=100;assert.deepEqual(A.rankMatches(a,[c,b]).map(x=>x.task.id),['b','c'])});
test('标签去重、去空并限制数量与长度',()=>{assert.deepEqual(A.normalizeTags('课程，课程, 作业 、 ,'),['课程','作业']);assert.equal(A.normalizeTags('1,2,3,4,5,6,7').length,6);assert.equal(A.normalizeTags('长'.repeat(30))[0].length,16)});
test('来源搜索覆盖标签、备注和OCR原文',()=>{const s=new M.SourceRecord();s.name='截图';s.tags=['数据库'];s.note='老师通知';s.lines=[new M.OcrLine('l','提交作业')];for(const q of ['数据库','老师','提交'])assert(A.sourceMatches(s,q));assert(!A.sourceMatches(s,'不存在'))});
test('5000条事项排序结果有界且输入保持不变',()=>{const items=Array.from({length:5000},(_,i)=>task('t'+i,'课程第'+i+'周作业'));const incoming=task('new','课程第1024周作业');const start=performance.now();const result=A.rankMatches(incoming,items);const ms=performance.now()-start;assert.equal(result[0].task.id,'t1024');assert(result.length<=8);assert.equal(items[1024].sourceIds.length,0);console.log('BENCH association_5000_ms='+ms.toFixed(2))});

function screenshot(id, ...lines) {
  return Object.assign(new M.SourceRecord(),{
    id, mode:'offline', createdAt:new Date(2026,11,20,12).getTime(),
    lines:lines.map((line,index)=>new M.OcrLine('line'+index,line))
  });
}
const frequentTitle='提交复杂度分析实验';
const old=Object.assign(task('saved',frequentTitle,'2027-02-08'),{
  context:'算法基础',sourceIds:['full'],notes:'周末和组员核对手写提纲',reminderId:54,reminderMinutes:45
});
const full=screenshot('full','作业待办（1）',frequentTitle,'课程：算法基础 截止时间：2027-02-08 23:59','提交复杂度分析实验的最终说明与实验结论');
const crop=screenshot('crop',frequentTitle,'课程：算法基础 截止时间：2027-02-08 23:59');
test('裁剪和重截图片可定位原作业，同名同时间的另一门课保留',()=>{
  const incoming=Object.assign(task('incoming',frequentTitle,'2027-02-08'),{context:'算法基础'});
  assert.equal(reviewScreenshot(incoming,crop,[old],[full],true)[0].task.id,'saved');
  incoming.title='提交复杂度分祈实验';
  assert.equal(reviewScreenshot(incoming,crop,[old],[full],true)[0].reason,'原图文字高度重合');
  incoming.context='操作系统';
  assert.deepEqual(reviewScreenshot(incoming,crop,[old],[full],true),[]);
});
test('延期只采纳新截止，原备注和提醒设置保留，同课不同作业周排除',()=>{
  const notice=screenshot('notice','作业待办 (1)',frequentTitle+'延期通知',
    '课程: 算法基础” 原截止时间: 2027-02-08 23:59','截止时间延至 2027-02-10 21:30');
  const [draft]=screenshotCandidates(notice.lines,notice.createdAt).tasks;
  assert.equal(draft.context,'算法基础');
  const differentWeek=Object.assign(M.cloneTask(old),{id:'other',deadline:'2027-02-15 23:59'});
  const links=reviewScreenshot(draft,notice,[old,differentWeek],[full],true);
  assert.deepEqual(links.map(link=>link.task.id),['saved']);
  assert.deepEqual(links[0].change.keys,['deadline']);
  const updated=mergeUpdate(old,links[0].change.fields,links[0].change.keys);
  assert.equal(updated.deadline,'2027-02-10 21:30');
  assert.equal(updated.notes,old.notes);
  assert.equal(updated.reminderMinutes,45);
  assert.equal(eventAt(updated)-updated.reminderMinutes*60000,new Date(2027,1,10,20,45).getTime());
});
test('地点变更可单独确认，不把旧地名或通知正文写入原备注',()=>{
  const existing=Object.assign(new M.TaskRecord(),{id:'talk',title:'设计评审会议',type:'会议',date:'2027-02-09',startTime:'14:00',location:'一号楼201',notes:'携带草稿'});
  const incoming=Object.assign(M.cloneTask(existing),{id:'',title:'设计评审会议变更通知'});
  const notice=screenshot('room',incoming.title,'会议地点由一号楼201改为二号楼305。时间不变');
  const [link]=reviewScreenshot(incoming,notice,[existing],[],true);
  assert.deepEqual(link.change.keys,['location']);
  assert.equal(link.change.fields.location,'二号楼305');
  assert.equal(mergeUpdate(existing,link.change.fields,link.change.keys).notes,'携带草稿');
  assert.equal(reviewScreenshot(incoming,notice,[existing],[],false).length,0);
});
console.log(count+' association tests passed.');
