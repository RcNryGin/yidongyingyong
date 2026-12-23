import { rankMatches, similarity, titleKey } from './Association';
import { cloneTask, fieldValue, OcrLine, setField, SourceRecord, TaskRecord } from './Models';
import { parseDate, parsingText, times } from './Rules';

export class NoticeChange {
  fields: TaskRecord=new TaskRecord();
  keys: string[]=[];
  oldDate: string='';
}
export class ScreenshotLink {
  task: TaskRecord;
  change: NoticeChange;
  reason: string;
  constructor(task: TaskRecord, change: NoticeChange, reason: string) {
    this.task=task;
    this.change=change;
    this.reason=reason;
  }
}

const NEW_TIME=/(?:新截止(?:时间|日期)?[：:]|新(?:时间|日期|安排)[：:]|调整后[：:]|(?:延期|顺延|推迟|提前|调整|更改|变更)(?:至|到|为)|(?:延至|改为|改至|改到))/g;
function readNotice(draft: TaskRecord, text: string, base: number): NoticeChange {
  const change=new NoticeChange();
  const normalized=parsingText(text);
  const original=normalized.match(/(?:原定|原截止(?:时间|日期)?|原考试时间|原时间|原日期)[：:\s]*(20\d{2}[年./-]\d{1,2}[月./-]\d{1,2}日?)/);
  if(original){change.oldDate=parseDate(original[1],base);}
  const markers=new RegExp(NEW_TIME.source, 'g');
  const add=(key:string,value:string):void=>{
    if(value){
      if(!change.keys.includes(key)){change.keys.push(key);}
      setField(change.fields,key,value);
    }
  };
  let match=markers.exec(normalized);
  while(match){
    const index=match.index;
    const prefix=normalized.slice(Math.max(0,index-48),index);
    const tail=normalized.slice(index+match[0].length).trimStart().split(/[。；;\n]|[，,]\s*原/)[0];
    // A marker must be followed by a new value. The heading and the original value are never used as replacements.
    const lookup=tail.replace(/^(?:于|在|至|到)\s*/,'');
    const before=prefix.match(/(?:原定|原截止(?:时间|日期)?|原考试时间|原时间|原日期)([^\n。；;]{0,36})\s*$/);
    if(before){change.oldDate=parseDate(before[1],base)||change.oldDate;}
    const locationLabel=/(?:地点|教室|会场|考场)\s*(?:(?:从|由)[^。；;\n]{1,28})?$/.test(prefix);
    if(locationLabel){
      const location=lookup.split(/[，,、]/)[0].replace(/(?:上课|集合|举行|进行|参加).*$/,'').trim();
      if(location&&!times(location).length&&!/^20\d{2}[-年月/]/.test(location)){add('location',location.slice(0,80));}
    }else{
      const date= /^(?:20\d{2}[-年月/.]|\d{1,2}[月/-])/.test(lookup)?parseDate(lookup,base):'';
      const time=times(lookup);
      if(draft.type==='作业'||/截止|最晚提交/.test(prefix.slice(-30))||match[0].includes('截止')){
        if(date){add('deadline',date+(time.length?' '+time[0]:''));}
      }else{
        add('date',date);
        add('startTime',time[0]||'');
        add('endTime',time[1]||'');
        const location=lookup.match(/(?:地点[：:]?|(?:在|到))\s*([^，,、]+(?:楼|教室|中心|会场)[ A-Za-z0-9-]{0,12})/);
        if(location){add('location',location[1].trim());}
      }
    }
    match=markers.exec(normalized);
  }
  return change;
}

function contentGrams(source: SourceRecord): Set<string> {
  const result=new Set<string>();
  for(const row of source.lines){
    const value=row.text.normalize('NFKC').toLowerCase().replace(/[^\u4e00-\u9fff\da-z]/g,'');
    if(value.length<5||/^(?:未完成考试|考试安排|作业待办|所有课程)$/.test(value)){continue;}
    for(let i=0;i<value.length-2;i++){result.add(value.slice(i,i+3));}
  }
  return result;
}
function overlappingText(incoming: Set<string>, old: Set<string>): boolean {
  const limit=Math.min(incoming.size,old.size);
  if(limit<14){return false;}
  let common=0;
  incoming.forEach((gram:string)=>{if(old.has(gram)){common++;}});
  return common>=14&&common/limit>=0.76;
}
function dateOf(task: TaskRecord): string {
  return task.type==='作业'?task.deadline.split(' ')[0]:task.date;
}
function sameTime(draft: TaskRecord, task: TaskRecord): boolean {
  if(!dateOf(draft)||dateOf(draft)!==dateOf(task)){return false;}
  if(draft.type==='作业'){return draft.deadline===task.deadline;}
  return draft.startTime===task.startTime&&draft.endTime===task.endTime;
}
function relevantChange(change: NoticeChange, task: TaskRecord): NoticeChange {
  const result=new NoticeChange();
  result.fields=cloneTask(change.fields);
  result.keys=change.keys.filter((key:string)=>fieldValue(change.fields,key)!==fieldValue(task,key));
  return result;
}
export function reviewScreenshot(draft: TaskRecord, source: SourceRecord, tasks: TaskRecord[],
  originals: SourceRecord[], allowChange: boolean): ScreenshotLink[] {
  const change=allowChange?readNotice(draft,source.lines.map((line:OcrLine)=>line.text).join('\n'),source.createdAt):new NoticeChange();
  const probe=cloneTask(draft);
  for(const key of change.keys){setField(probe,key,fieldValue(change.fields,key));}
  const imageText=contentGrams(source);
  const relatedSources=new Set<string>();
  for(const original of originals){
    if(original.id!==source.id&&(original.ownerId||'guest')===(source.ownerId||'guest')&&
      ['offline','system'].includes(original.mode)&&overlappingText(imageText,contentGrams(original))){
      relatedSources.add(original.id);
    }
  }
  const links: ScreenshotLink[]=[];
  for(const match of rankMatches(probe,tasks,source)){
    const task=match.task;
    if(match.alreadyLinked||(task.ownerId||'guest')!==(source.ownerId||'guest')){continue;}
    const nearTitle=similarity(titleKey(probe.title),titleKey(task.title));
    if(change.oldDate&&dateOf(task)&&dateOf(task)!==change.oldDate){continue;}
    const updates=relevantChange(change,task);
    if(updates.keys.length&&nearTitle>=0.85){
      links.push(new ScreenshotLink(task,updates,'通知给出了新的安排'));
      continue;
    }
    const shared=task.sourceIds.some((id:string)=>relatedSources.has(id));
    const contextKnown=!!draft.context&&!!task.context;
    const timesMatch=sameTime(draft,task);
    const differentPlace=draft.location&&task.location&&
      draft.location.normalize('NFKC').replace(/\s+/g,'')!==task.location.normalize('NFKC').replace(/\s+/g,'');
    if(differentPlace){continue;}
    if((nearTitle===1&&timesMatch&&(contextKnown||shared))||
      (shared&&((timesMatch&&nearTitle>=0.74)||(nearTitle>=0.9&&(!dateOf(draft)||!dateOf(task)))))){
      links.push(new ScreenshotLink(task,new NoticeChange(),shared?'原图文字高度重合':'标题、课程与时间一致'));
    }
  }
  return links.slice(0,3);
}
