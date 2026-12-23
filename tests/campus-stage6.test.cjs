const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),vm=require('node:vm');
const ts=require(path.join(process.env.DEVECO_HOME,'tools/hvigor/hvigor/node_modules/typescript'));
require.extensions['.ts']=(m,f)=>m._compile(ts.transpileModule(fs.readFileSync(f,'utf8'),{
  compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2020}
}).outputText,f);
const S=require('../entry/src/main/ets/domain/CampusSync.ts');
const A=require('../entry/src/main/ets/domain/CampusApiScript.ts');
const owner='xjtu:stage6A',term='2026-2027-1';
const part=(key,complete=true,error='')=>Object.assign(new S.CampusPart(),{key,complete,error});
function batch(parts,data={}){
  return Object.assign(new S.CampusBatch(),{term,parts},data);
}
const assignment=Object.assign(new S.CampusAssignment(),{id:'assignment',term,title:'缓存作业'});
const initial=S.mergeCampusBatch(new S.CampusCache(),batch([part('assignments')],{assignments:[assignment]}),owner,1000);
const partial=S.mergeCampusBatch(initial,batch([part('courses'),part('assignments',false,'平台超时')],{
  courses:[{id:'course',term,name:'新课表'}],assignments:[{id:'unsafe',term,title:'只有一半的返回'}]
}),owner,2000);
assert.equal(partial.courses[0].name,'新课表');
assert.deepEqual(partial.assignments.map(a=>a.title),['缓存作业']);
assert.equal(S.campusSyncStatus(partial,'assignments').lastSuccessAt,1000);
assert.equal(S.campusSyncStatus(partial,'assignments').lastAttemptAt,2000);
assert.equal(S.campusSyncStatus(partial,'assignments').error,'平台超时');
const repaired=S.mergeCampusBatch(partial,batch([part('assignments')],{assignments:[{...assignment,title:'已更新作业'}]}),owner,3000);
assert.deepEqual(repaired.assignments.map(a=>a.title),['已更新作业']);
assert.equal(S.campusSyncStatus(repaired,'assignments').lastSuccessAt,3000);
assert.equal(S.campusSyncStatus(repaired,'assignments').error,'');
assert.deepEqual({...S.campusSyncStatus(repaired,'courses')},{...S.campusSyncStatus(partial,'courses')});
console.log('PASS 课表成功与作业失败分别记账，单项重试只改作业及其同步时间');

const unavailable=S.recordCampusSyncFailure(repaired,owner,term,['exams'],'校园页面加载超时',4000);
assert.equal(S.campusSyncStatus(unavailable,'exams').error,'校园页面加载超时');
assert.equal(S.campusSyncStatus(unavailable,'exams','2026-2027-2').lastAttemptAt,0);
assert.deepEqual(unavailable.assignments,repaired.assignments);
assert.throws(()=>S.recordCampusSyncFailure(repaired,'xjtu:stage6B',term,['exams'],'失败',4000),/账号不匹配/);
const other=batch([part('assignments')],{person:{studentId:'stage6B'},assignments:[assignment]});
assert.throws(()=>S.mergeCampusBatch(repaired,other,owner,4000),/账号不同/);
const legacy=JSON.parse(JSON.stringify(repaired));
delete legacy.syncStatus;
assert.equal(S.campusSyncStatus(S.cloneCampusCache(legacy),'assignments').lastSuccessAt,0);
console.log('PASS 传输失败只记指定学期和项目，拒绝跨账号写入，旧缓存不伪造成功时间');

const invalid=S.mergeCampusBatch(repaired,batch([part('courses'),part('exams')],{
  courses:[{term,name:'缺少标识的课程'}],exams:[{id:'exam',term,name:'独立考试'}]
}),owner,5000);
assert.deepEqual(invalid.courses,repaired.courses);
assert.match(S.campusSyncStatus(invalid,'courses').error,/稳定标识/);
assert.equal(S.campusSyncStatus(invalid,'courses').lastSuccessAt,2000);
assert.equal(S.campusSyncStatus(invalid,'exams').lastSuccessAt,5000);
console.log('PASS 单项记录验证失败时保留旧数据，其他合格项目继续提交');

async function scopedJw(scope){
  const calls=[];
  const sandbox={
    window:{},location:{origin:'https://jwxt.xjtu.edu.cn',hostname:'jwxt.xjtu.edu.cn'},
    URL,URLSearchParams,AbortController,setTimeout,clearTimeout,
    fetch:async(url)=>{
      const endpoint=new URL(url).pathname;
      calls.push(endpoint);
      const body=endpoint.endsWith('currentUser.do')?{userInfo:{XH:'stage6A'}}:endpoint.endsWith('xnxqcx.do')?
        [{XNXQDM:term}]:[];
      return {status:200,ok:true,url,text:async()=>JSON.stringify(body)};
    }
  };
  vm.runInNewContext(A.campusApiScript('jw',7,term,scope),sandbox);
  for(let i=0;i<50&&sandbox.window.__jtCampus11.pending;i++){await new Promise(r=>setTimeout(r,5));}
  assert.equal(sandbox.window.__jtCampus11.pending,false);
  return calls;
}
async function verify(){
  const courses=await scopedJw('courses');
  assert(courses.some(url=>url.endsWith('xskcb.do')));
  assert(!courses.some(url=>url.endsWith('wdksap.do')));
  const exams=await scopedJw('exams');
  assert(exams.some(url=>url.endsWith('wdksap.do')));
  assert(!exams.some(url=>url.endsWith('xskcb.do')));
  assert.throws(()=>A.campusApiScript('jw',7,term,'assignments'),/未知校园数据源/);
  assert.throws(()=>A.campusApiScript('lms',7,term,'exams'),/未知校园数据源/);
  assert.match(A.campusApiScript('lms',7,term,'assignments'),/"assignments"\]\)$/);
  console.log('PASS 单项请求保留身份校验，只访问目标课表、考试或作业数据源');
}
verify().catch(error=>{console.error(error);process.exitCode=1;});
