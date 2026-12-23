import { OcrLine, SourceRecord, TaskRecord } from './Models';

export class TaskSearchHit {
  task: TaskRecord;
  sourceId: string;
  excerpt: string;
  score: number;
  constructor(task: TaskRecord, sourceId: string, excerpt: string, score: number) {
    this.task=task;
    this.sourceId=sourceId;
    this.excerpt=excerpt;
    this.score=score;
  }
}

class SearchableSource {
  source: SourceRecord;
  text: string;
  constructor(source: SourceRecord) {
    this.source=source;
    this.text=searchText(source.lines.map((line:OcrLine)=>line.text).join('\n'));
  }
}

function searchText(value: string): string {
  return value.normalize('NFKC').toLowerCase()
    .replace(/([\u4e00-\u9fff])[^\S\r\n]+(?=[\u4e00-\u9fff])/g,'$1');
}

export function findTasks(tasks: TaskRecord[], sources: SourceRecord[], query: string): TaskSearchHit[] {
  const terms=Array.from(new Set(searchText(query).trim().split(/\s+/).filter((term:string)=>!!term)));
  if(!terms.length){return [];}
  const originals=new Map<string,SearchableSource>();
  const hits: TaskSearchHit[]=[];
  for(const source of sources){originals.set(source.id,new SearchableSource(source));}
  for(const task of tasks){
    if(task.status==='已删除'){continue;}
    const title=searchText(task.title);
    const fields=searchText([task.title,task.context,task.location,task.destination,task.notes].join('\n'));
    const missing=terms.filter((term:string)=>!fields.includes(term));
    if(!missing.length){
      hits.push(new TaskSearchHit(task,'','',terms.every((term:string)=>title.includes(term))?3:2));
      continue;
    }
    for(const id of task.sourceIds){
      const original=originals.get(id);
      if(!original||(original.source.ownerId||'guest')!==(task.ownerId||'guest')||
        !missing.every((term:string)=>original.text.includes(term))){continue;}
      const match=original.source.lines.find((line:OcrLine)=>missing.some((term:string)=>searchText(line.text).includes(term)));
      const excerpt=(match?.text||'').trim();
      hits.push(new TaskSearchHit(task,id,excerpt,1));
      break;
    }
  }
  return hits.sort((a:TaskSearchHit,b:TaskSearchHit)=>b.score-a.score||b.task.updatedAt-a.task.updatedAt);
}
