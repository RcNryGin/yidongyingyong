import { CampusCache, CampusExam, expandCourse } from './CampusSync';
import { validDay } from './Agenda';
import { SourceRecord, TaskRecord } from './Models';
import { coreTitle } from './TaskPresentation';
import { Course, eventAt, timeConflicts } from './Timeline';

const HOUR=3600000;

export class OverviewItem {
  task: TaskRecord;
  campusId: string;
  constructor(task: TaskRecord,campusId: string=''){
    this.task=task;
    this.campusId=campusId;
  }
}
export class WorkOverview {
  soon: OverviewItem[]=[];
  overdue: OverviewItem[]=[];
  completed: OverviewItem[]=[];
  exams: OverviewItem[]=[];
  other: OverviewItem[]=[];
}

function examTask(exam: CampusExam): TaskRecord {
  const task=new TaskRecord();
  task.type='考试';
  task.title=exam.name;
  task.date=exam.date;
  task.startTime=exam.start;
  task.endTime=exam.end;
  task.location=exam.location;
  return task;
}

function dateEnd(date: string): number {
  return validDay(date)?new Date(date+'T23:59:59.999').getTime():0;
}

function deadlineAt(task: TaskRecord): number {
  if(!task.deadline.includes(' ')){return dateEnd(task.deadline);}
  return eventAt(task);
}

function examEnd(task: TaskRecord): number {
  const start=eventAt(task);
  if(!start){return dateEnd(task.date);}
  if(task.endTime){
    const end=new Date(task.date+'T'+task.endTime+':00').getTime();
    if(end>=start){return end;}
    if(Number.isFinite(end)&&/跨日|次日/.test(task.notes)){return end+24*HOUR;}
  }
  return start+HOUR;
}

function sameSlot(a: TaskRecord,b: TaskRecord): boolean {
  return a.type===b.type&&a.date===b.date&&a.startTime===b.startTime&&
    a.title.replace(/\s/g,'')===b.title.replace(/\s/g,'');
}

export function workOverview(tasks: TaskRecord[], campus: CampusCache, sources: SourceRecord[], now: number): WorkOverview {
  const overview=new WorkOverview();
  const local=tasks.filter(t=>t.status!=='已删除'&&t.status!=='已取消');
  const items=local.filter(t=>t.type==='作业'||t.type==='考试').map(t=>new OverviewItem(t));
  const linkedIds=new Set<string>();
  const linkedHashes=new Set<string>();
  tasks.forEach(t=>t.sourceIds.forEach(id=>linkedIds.add(id)));
  sources.forEach(s=>{if(linkedIds.has(s.id)){linkedHashes.add(s.hash);}});
  for(const record of campus.assignments){
    if(linkedHashes.has('campus11:assignment:'+record.id)){continue;}
    const task=new TaskRecord();
    task.title=coreTitle(record.title)||record.title;
    task.context=record.course;
    task.deadline=record.deadline;
    task.type='作业';
    task.status=record.submissionKnown&&record.submitted?'已完成':'待办';
    items.push(new OverviewItem(task,record.id));
  }
  for(const exam of campus.exams){
    const task=examTask(exam);
    if(linkedHashes.has('campus11:exam:'+exam.id)||local.some(t=>sameSlot(t,task))){continue;}
    items.push(new OverviewItem(task,exam.id));
  }
  for(const item of items){
    const task=item.task;
    if(task.type==='考试'){
      const start=eventAt(task)||dateEnd(task.date);
      if(task.status==='待办'&&start>0&&start<=now+7*24*HOUR&&examEnd(task)>=now){overview.exams.push(item);}
    }else if(task.status==='已完成'){
      overview.completed.push(item);
    }else if(task.status==='待办'){
      const deadline=deadlineAt(task);
      if(deadline>0&&deadline<now){overview.overdue.push(item);}
      else if(deadline>0&&deadline<=now+48*HOUR){overview.soon.push(item);}
      else{overview.other.push(item);}
    }
  }
  overview.soon.sort((a,b)=>deadlineAt(a.task)-deadlineAt(b.task));
  overview.overdue.sort((a,b)=>deadlineAt(b.task)-deadlineAt(a.task));
  overview.completed.sort((a,b)=>b.task.updatedAt-a.task.updatedAt);
  overview.other.sort((a,b)=>(deadlineAt(a.task)||Infinity)-(deadlineAt(b.task)||Infinity));
  overview.exams.sort((a,b)=>(eventAt(a.task)||dateEnd(a.task.date))-(eventAt(b.task)||dateEnd(b.task.date)));
  return overview;
}

function addCourse(blocks: TaskRecord[],course: Course): void {
  const task=new TaskRecord();
  task.type='课程';
  task.title=course.name;
  task.date=course.date;
  task.startTime=course.start;
  task.endTime=course.end;
  task.location=course.location;
  if(!task.startTime||!task.endTime||task.endTime<=task.startTime||!eventAt(task)){return;}
  if(!blocks.some(t=>sameSlot(t,task))){blocks.push(task);}
}

export function schedulingConflicts(draft: TaskRecord,tasks: TaskRecord[],courses: Course[],campus: CampusCache): TaskRecord[] {
  if(draft.type!=='会议'||!draft.date||!draft.startTime){return timeConflicts(draft,tasks);}
  const occupied=tasks.slice();
  // Nearby dates include a meeting that crosses midnight and a previous evening's exam.
  const day=new Date(draft.date+'T12:00:00').getTime();
  const nearby=(date:string):boolean=>Math.abs(new Date(date+'T12:00:00').getTime()-day)<=25*HOUR;
  courses.filter(c=>nearby(c.date)).forEach(c=>addCourse(occupied,c));
  for(const row of campus.courses){
    if(row.date&&!nearby(row.date)){continue;}
    const config=campus.configs.find(c=>c.term===row.term);
    if(row.date&&row.start&&row.end){
      const course=new Course();
      course.name=row.name;course.date=row.date;course.start=row.start;course.end=row.end;course.location=row.location;
      addCourse(occupied,course);
    }else if(config){
      try{
        expandCourse(row,config).filter(c=>nearby(c.date)).forEach(c=>addCourse(occupied,c));
      }catch(_){
        // Rows without a verified date or clock do not contribute a conflict.
      }
    }
  }
  for(const exam of campus.exams.filter(e=>nearby(e.date))){
    const task=examTask(exam);
    if(task.startTime&&!occupied.some(t=>sameSlot(t,task))){occupied.push(task);}
  }
  return timeConflicts(draft,occupied);
}
