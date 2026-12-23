import { TaskRecord } from './Models';
import { eventAt } from './Timeline';

export function plannedReminderAt(task: TaskRecord, defaultMinutes: number): number {
  const when=eventAt(task);
  const minutes=task.reminderMinutes===undefined?defaultMinutes:task.reminderMinutes;
  return when?when-minutes*60000:0;
}

export function reminderUnavailable(task: TaskRecord, enabled: boolean, defaultMinutes: number, now: number): string {
  if(task.status!=='待办'){return '事项已结束';}
  if(!enabled){return '应用内日程提醒已关闭';}
  if(!eventAt(task)){return '缺少完整日期或时间';}
  if(plannedReminderAt(task,defaultMinutes)<now+10000){return '提醒时间已过';}
  return '';
}

export function staleReminderId(task: TaskRecord): number {
  const match=/旧提醒取消失败：(-?\d+)$/.exec(task.reminderState||'');
  return match?Number(match[1]):-1;
}

export function reminderResult(task: TaskRecord, enabled: boolean, permitted: boolean, defaultMinutes: number, now: number): string {
  const reason=reminderUnavailable(task,enabled,defaultMinutes,now);
  if(/取消失败/.test(task.reminderState)){return task.reminderState;}
  if(reason){return reason;}
  if(!permitted){return '系统通知已关闭';}
  if(/失败/.test(task.reminderState)){return task.reminderState;}
  if(task.reminderId!==-1&&task.reminderAt===plannedReminderAt(task,defaultMinutes)){
    return task.reminderId<=-2?'已登记至系统日历':'已登记';
  }
  return '待登记';
}

export function canRetryReminder(task: TaskRecord, enabled: boolean, permitted: boolean, defaultMinutes: number, now: number): boolean {
  if(/取消失败/.test(task.reminderState)){return true;}
  return permitted&&!reminderUnavailable(task,enabled,defaultMinutes,now)&&
    (/失败/.test(task.reminderState)||task.reminderId===-1||task.reminderAt!==plannedReminderAt(task,defaultMinutes));
}
