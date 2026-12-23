import { assignmentFields } from './AssignmentFields';
import { OcrLine, TaskRecord } from './Models';
import { SemanticResult } from './Neural';
import { dateText, parseDate, parsingText, times, validDate } from './Rules';

const FULL_DATE = /20\d{2}[年.\/-]\d{1,2}[月.\/-]\d{1,2}日?/;
const COURSE = /(?:课程|科目)\s*[：:]/;
const DEADLINE = /(?:原定?|新)?(?:提交)?(?:截|裁)止(?:日期|时间)?[\s：:；;。-]*/;
const EXAM_TIME = /考试时间[\s：:；;。-]*/;
const EXAM_LOCATION = /(?:考试地点|考场)[\s：:；;。-]*/;
const RELATIVE_DATE = /今天|明天|后天|(?:下周|本周|周|星期)[一二三四五六日天]/;
const TIME_RANGE = /\d{1,2}[:：]\d{2}\s*[-–—~～至]\s*\d{1,2}[:：]\d{2}/;
const NAMED_ASSIGNMENT = /作业|报告|实验|提交|习题|练习|项目|设计|开发|训练|考核|结课/;

function tidy(text: string): string {
  return text.replace(/^[\s|“”"'《：:；;。]+|[\s|“”"'《：:；;。，,]+$/g, '').trim();
}

function writtenDate(text: string, reference: number): string {
  const absolute = text.match(FULL_DATE) || text.match(/\d{1,2}月\d{1,2}日/);
  return absolute ? parseDate(absolute[0], reference) : '';
}

function clocks(text: string): string[] {
  return times(text.replace(new RegExp(FULL_DATE.source, 'g'), '')
    .replace(/(^|[^\d])(\d{1,2})\s*[.]\s*([0-5]\d)(?!\d)/g, '$1$2:$3'));
}

function titleLine(text: string): boolean {
  return /[\u4e00-\u9fffA-Za-z\d]/.test(text)
    && !/^(?:全部|公告|讨论记录|作业待办|待办[（(]|未完成考试|考试安排|期[末未]考试安排|活动类型|考试时间|考试地点|座位号|主讲教师|考生须知|课程\s*[:：]|截止时间|图$|拍照)/.test(text)
    && !FULL_DATE.test(text) && !/^(?:SEM[A-Z]*|ae|it|init|Sib)[\s：:;]*$/i.test(text);
}

function assignmentList(lines: string[], reference: number): SemanticResult | null {
  const header = lines.find((line: string) => /(?:作业)?待办\s*[（(]\s*\d+\s*[)）]/.test(line));
  const meta = lines.filter((line: string) => COURSE.test(line));
  if (!header && meta.filter((line: string) => DEADLINE.test(line)).length < 2) { return null; }
  if (!meta.length) { return null; }
  const result = new SemanticResult();
  let title = '';
  let start = header ? lines.indexOf(header) + 1 : 0;
  for (; start < lines.length; start++) {
    const line = lines[start];
    const course = COURSE.exec(line);
    if (!course) {
      if (titleLine(line)) { title = line; }
      continue;
    }
    const task = new TaskRecord();
    task.type = '作业';
    task.title = line.slice(0, course.index).trim() || title;
    const fields = line.slice(course.index + course[0].length);
    const deadlineLabel = DEADLINE.exec(fields);
    task.context = tidy(deadlineLabel ? fields.slice(0, deadlineLabel.index) : fields);
    const nextLine = lines[start + 1] || '';
    const continuation = DEADLINE.exec(nextLine);
    if (deadlineLabel || continuation?.index === 0) {
      const value = deadlineLabel ? fields.slice(deadlineLabel.index + deadlineLabel[0].length) : nextLine.replace(DEADLINE, '');
      const date = writtenDate(value, reference);
      const time = clocks(value);
      task.deadline = date + (date && time.length ? ' ' + time[0] : '');
    }
    task.notes = [task.title, line].filter((value: string) => value.length > 0).join('\n');
    result.tasks.push(task);
    title = '';
  }
  const count = header?.match(/[（(]\s*(\d+)\s*[)）]/);
  if (count && Number(count[1]) > result.tasks.length) {
    const lastMetadata = lines.lastIndexOf(meta[meta.length - 1]);
    const trailingTitle = lines.slice(lastMetadata + 1).find((line: string) => titleLine(line) && NAMED_ASSIGNMENT.test(line));
    if (trailingTitle) {
      const task = new TaskRecord();
      task.type = '作业';
      task.title = trailingTitle;
      task.notes = trailingTitle;
      result.tasks.push(task);
    }
  }
  if (result.tasks.some((task: TaskRecord) => !task.deadline || !task.context || !task.title)) {
    result.warnings.push('部分作业的标题、课程或截止时间未读全，请对照原图补充。');
  }
  if (count && Number(count[1]) > result.tasks.length) {
    result.warnings.push('截图里的待办数量多于读到的事项，可能有条目没截进来。');
  }
  return result;
}

function cleanExamTitle(text: string): string {
  return text.replace(/\s+20\d{2}\s*[-–—].*$/, '')
    .replace(/^(?:考试|科目|课程)\s*[:：]\s*/, '')
    .replace(/([\u4e00-\u9fff])[Il]{2}(?=-\d)/g, '$1II').trim();
}

function room(text: string): string {
  const match = text.match(/(?:改到|改为|到|在)\s*((?:(?:[\u4e00-\u9fff]{0,8}(?:教学楼|实验楼|实训楼|楼|中心)\s*[A-Za-z]?\d{2,5})|(?:[\u4e00-\u9fff]\d{1,2}[-－]\d{2,5})))\s*(教[室讼])?/);
  return match ? match[1] + (match[2] ? '教室' : '') : '';
}

function examLocation(text: string): string {
  const label = EXAM_LOCATION.exec(text);
  if (label) {
    const remaining = text.slice(label.index + label[0].length).split(/座位号|主讲教师|考生须知/)[0];
    return /待定|待公布/.test(remaining) ? '' : tidy(remaining);
  }
  return room('在' + text.replace(/^\w+[：:]\s*/, ''));
}

function examCards(lines: string[], reference: number): SemanticResult | null {
  const indexes: number[] = [];
  lines.forEach((line: string, index: number) => { if (EXAM_TIME.test(line)) { indexes.push(index); } });
  if (!indexes.length) { return null; }
  const result = new SemanticResult();
  for (let i = 0; i < indexes.length; i++) {
    const index = indexes[i];
    const previous = i === 0 ? 0 : indexes[i - 1] + 1;
    const end = i + 1 < indexes.length ? indexes[i + 1] : lines.length;
    const heading = lines.slice(previous, index).reverse().find((line: string) => titleLine(line) && !examLocation(line));
    const task = new TaskRecord();
    task.type = '考试';
    task.title = cleanExamTitle(heading || '');
    task.date = writtenDate(lines[index], reference);
    const time = clocks(lines[index]);
    task.startTime = time[0] || '';
    task.endTime = time[1] || '';
    for (let j = index + 1; j < end && !task.location; j++) { task.location = examLocation(lines[j]); }
    task.notes = [task.title, lines[index]].filter((value: string) => value.length > 0).join('\n');
    result.tasks.push(task);
  }
  if (result.tasks.some((task: TaskRecord) => !task.title || !task.date || !task.startTime || !task.location || !/[\u4e00-\u9fff]/.test(task.title))) {
    result.warnings.push('部分考试的科目、时间或考场需对照原图核对。');
  }
  return result;
}

function examTable(lines: string[], reference: number): SemanticResult | null {
  const headings = lines.findIndex((line: string) => /课程.*日期.*时间.*地点/.test(line));
  if (headings < 0 || !lines.some((line: string) => /考试安排/.test(line))) { return null; }
  const result = new SemanticResult();
  let mergedDate = '';
  for (const line of lines.slice(headings + 1)) {
    const range = TIME_RANGE.exec(line);
    const date = writtenDate(line, reference);
    if (!range) {
      if (date && line.trim().length === date.length && result.tasks.length) { mergedDate = date; }
      continue;
    }
    const head = line.slice(0, range.index).replace(FULL_DATE, '').trim();
    if (!head) { mergedDate = ''; continue; }
    const task = new TaskRecord();
    task.type = '考试';
    task.title = head;
    task.date = date;
    const time = times(range[0]);
    task.startTime = time[0] || '';
    task.endTime = time[1] || '';
    task.location = tidy(line.slice(range.index + range[0].length));
    const prior = result.tasks[result.tasks.length - 1];
    if (mergedDate && prior && !prior.date && !task.date) {
      prior.date = mergedDate;
      task.date = mergedDate;
      result.warnings.push('考试表中的日期按相邻合并单元格读取，请核对。');
    }
    result.tasks.push(task);
    mergedDate = '';
  }
  return result.tasks.length ? result : null;
}

function mixedNotice(lines: string[], reference: number): SemanticResult | null {
  const homework = lines.findIndex((line: string) => /^作业\s*[:：]/.test(line));
  const exam = lines.findIndex((line: string) => /^考试\s*[:：]/.test(line));
  if (homework < 0 || exam <= homework) { return null; }
  const examinations = examCards(lines.slice(exam), reference);
  if (!examinations) { return null; }
  const task = new TaskRecord();
  task.title = lines[homework].replace(/^作业\s*[:：]\s*/, '').replace(/期未(?=考试|报告|实验|安排)/g, '期末');
  task.type = '作业';
  const course = lines.slice(homework + 1, exam).find((line: string) => COURSE.test(line));
  task.context = course ? tidy(course.replace(COURSE, '')) : '';
  examinations.tasks.unshift(assignmentFields(task, lines.slice(homework, exam).join('\n'), reference));
  return examinations;
}

function eventNotice(lines: string[], reference: number): SemanticResult | null {
  const timeIndex = lines.findIndex((line: string) => /^(?:活动时间|开始时间)\s*[:：]/.test(line));
  if (timeIndex < 0 || !lines.some((line: string) => /活动公告|活动通知|报名截止/.test(line))) { return null; }
  const title = lines.slice(0, timeIndex).reverse().find((line: string) =>
    titleLine(line) && !/^(?:活动公告|活动通知|报名截止)/.test(line));
  const time = clocks(lines[timeIndex]);
  const finish = lines.find((line: string) => /^结束时间\s*[:：]/.test(line));
  const location = lines.find((line: string) => /^活动地点\s*[:：]/.test(line));
  const registration = lines.find((line: string) => /^报名截止/.test(line));
  const task = new TaskRecord();
  task.type = '活动';
  task.title = title || '';
  task.date = writtenDate(lines[timeIndex], reference);
  task.startTime = time[0] || '';
  task.endTime = (finish ? clocks(finish)[0] : time[1]) || '';
  task.location = location ? tidy(location.replace(/^活动地点\s*[:：]\s*/, '')) : '';
  if (registration) {
    const date = writtenDate(registration, reference);
    const clock = clocks(registration)[0];
    task.deadline = date + (date && clock ? ' ' + clock : '');
  }
  task.notes = lines.join('\n');
  const endDate = finish ? writtenDate(finish, reference) : '';
  if (endDate.length === 10 && task.date.length === 10 && endDate > task.date) {
    task.notes += '\n跨日结束：' + endDate + ' ' + task.endTime;
  }
  const result = new SemanticResult();
  result.tasks = [task];
  return result;
}

function chatReference(stamp: string, reference: number): number {
  const absolute = stamp.match(FULL_DATE);
  if (absolute) { return new Date(parseDate(absolute[0], reference) + 'T12:00:00').getTime(); }
  const partial = stamp.match(/(\d{1,2})月(\d{1,2})日/);
  if (!partial) { return 0; }
  const base = new Date(reference);
  const month = Number(partial[1]);
  const day = Number(partial[2]);
  let year = base.getFullYear();
  const gap = month - (base.getMonth() + 1);
  if (gap > 6) { year--; }
  if (gap < -6) { year++; }
  return validDate(year, month, day) ? new Date(year, month - 1, day, 12).getTime() : 0;
}

function chatNotice(lines: string[], reference: number): SemanticResult | null {
  const header = lines.findIndex((line: string) => /讨论记录|群聊通知|群公告/.test(line));
  if (header < 0 && !lines.some((line: string) => /全体成员/.test(line))) { return null; }
  const result = new SemanticResult();
  let body: string[] = [];
  let stamp = 0;
  const flush = (): void => {
    if (!body.length) { return; }
    const quoted = body.join('');
    body = [];
    const change = /(?:现调整为|调整后|现改为|改到|改至)/.exec(quoted);
    const effective = change && /原定|原安排/.test(quoted) ? quoted.slice(change.index) : quoted;
    const location = room(effective);
    const time = clocks(effective);
    const relative = RELATIVE_DATE.exec(effective);
    let date = writtenDate(effective, reference);
    if (!date && relative && stamp) { date = parseDate(relative[0], stamp); }
    if (!date && relative && !stamp) {
      const statedDay = effective.match(/(?:本周|下周|周|星期)[一二三四五六日天]\s*(\d{1,2})号/);
      const provisional = parseDate(relative[0], reference);
      if (statedDay && provisional.endsWith('-' + statedDay[1].padStart(2, '0'))) {
        date = provisional;
        result.warnings.push('“' + statedDay[0] + '”按导入周给出候选日期，请核对消息原始日期。');
      } else {
        result.warnings.push('相对日期缺少消息发送日期，请结合原文填写。');
      }
    }
    if (!(location || date || time.length || relative) || !/开会|会议|彩排|答疑|实验|上课|的课|讲座|参加|改到|改为|考试/.test(effective)) { return; }
    const task = new TaskRecord();
    task.type = '活动';
    task.title = quoted.replace(/^\s*[一再]\s+(?=[\u4e00-\u9fff])/, '').split(/[。！？]/)[0];
    task.date = date;
    task.startTime = time[0] || '';
    task.endTime = time[1] || '';
    task.location = location;
    task.notes = quoted;
    result.tasks.push(task);
  };
  for (const line of lines.slice(header + 1)) {
    if (/[|｜].*\d{1,2}月\d{1,2}日.*\d{1,2}[:：]\d{2}|转发消息/.test(line) || /^\d{1,2}月\d{1,2}日\s+\d{1,2}[:：]\d{2}$/.test(line)) {
      flush();
      stamp = chatReference(line, reference);
    } else {
      body.push(line);
    }
  }
  flush();
  if (!result.tasks.length) { result.warnings = ['没有读到可整理的事项，你可以核对或编辑原文。']; }
  return result;
}

export function screenshotCandidates(lines: OcrLine[], reference: number): SemanticResult | null {
  const text = lines.map((line: OcrLine) => parsingText(line.text).trim()).filter((line: string) => !!line);
  return mixedNotice(text, reference) ?? assignmentList(text, reference) ?? examTable(text, reference)
    ?? examCards(text, reference) ?? chatNotice(text, reference) ?? eventNotice(text, reference);
}
