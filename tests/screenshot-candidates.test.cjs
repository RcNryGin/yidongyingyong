const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const ts = require(path.join(process.env.DEVECO_HOME, 'tools/hvigor/hvigor/node_modules/typescript'));

require.extensions['.ts'] = (module, file) => module._compile(ts.transpileModule(
  fs.readFileSync(file, 'utf8'), { compilerOptions: { module: ts.ModuleKind.CommonJS } }
).outputText, file);

const { OcrLine, TaskRecord } = require('../entry/src/main/ets/domain/Models.ts');
const { reminderEpoch, validateTask } = require('../entry/src/main/ets/domain/Rules.ts');
const { screenshotCandidates } = require('../entry/src/main/ets/domain/ScreenshotCandidates.ts');
const reference = new Date(2026, 11, 17, 12).getTime();
const parse = (...lines) => screenshotCandidates(lines.map((text, i) => new OcrLine(String(i), text)), reference);

const assignments = parse('作业待办 (4)', '提交实验报告', '课程：物理 | 截止时间：2026.12.20 23.59',
  '提交实验报告', '课程：化学', '截止时间：2027-01-01', '完成结课作业');
assert.deepEqual(assignments.tasks.map(t => [t.title, t.context, t.deadline]), [
  ['提交实验报告', '物理', '2026-12-20 23:59'],
  ['提交实验报告', '化学', '2027-01-01'],
  ['完成结课作业', '', '']
]);
assert(assignments.warnings.some(text => text.includes('待办数量多于')));
assert.equal(reminderEpoch('2027-01-01', ''), 0);
console.log('PASS 作业按行绑定课程与截止，识别跨年和日期单独出现，裁切字段留空');

const exams = parse('未完成考试(2)', '离散数学', '考试时间：2027-01-05 14:30-17:00 主讲教师：示例',
  '考试地点：教学楼 A301 座位号：51', '程序设计II-2 2026-2027 学年结课考试', '考试时间：2027-01-07 08:30-11:00', '考试地点：待定');
assert.deepEqual(exams.tasks.map(t => [t.title, t.date, t.startTime, t.endTime, t.location]), [
  ['离散数学', '2027-01-05', '14:30', '17:00', '教学楼 A301'],
  ['程序设计II-2', '2027-01-07', '08:30', '11:00', '']
]);
console.log('PASS 考试卡片分别读取科目、日期、起止时间和考场');

const table = parse('考试安排','课程       日期       时间        地点', '数据库 09:00-11:00 南楼 101',
  '2027-01-06', '软件工程 14:00-16:00 北楼 302', '编译原理 2027-01-07 10:00-12:00 西楼 205');
assert.deepEqual(table.tasks.map(t => [t.title, t.date, t.location]), [
  ['数据库', '2027-01-06', '南楼 101'], ['软件工程', '2027-01-06', '北楼 302'], ['编译原理', '2027-01-07', '西楼 205']
]);
assert(table.warnings.some(text => text.includes('合并单元格')));
console.log('PASS 考试表格相邻两行共享日期时保留核对提示');

const chat = parse('讨论记录', '小组通知 | 12月17日 16:00', '明天 18:30 在创新楼 206 彩排。',
  '课程群 · 转发消息', '下周三 19:00 到南楼 302 参加小组答疑。');
assert.deepEqual(chat.tasks.map(t => [t.date, t.startTime, t.location]), [
  ['2026-12-18', '18:30', '创新楼 206'], ['', '19:00', '南楼 302']
]);
const relocated = parse('讨论记录','课程异动 | 12月17日 16:20',
  '课程实验原定 2026-12-21 14:00 在实验楼 A203，现调整为 2026-12-23 10:00，地点改为实验楼 A402。');
assert.deepEqual(relocated.tasks.map(t => [t.date, t.startTime, t.location]), [['2026-12-23', '10:00', '实验楼 A402']]);
assert.equal(parse('讨论记录', '收到，谢谢！', '一共显示18条消息。').tasks.length, 0);
console.log('PASS 群通知按消息分组，优先调课新安排，无发送日期时不补相对日期');

const joined = parse('期末安排','作业：提交实验报告','课程：移动开发','截止时间：2027-01-04 22:00',
  '考试：移动开发','考试时间：2027-01-08 09:00-11:00','考试地点：实验楼 305');
assert.deepEqual(joined.tasks.map(t => [t.type, t.title]), [['作业', '提交实验报告'], ['考试', '移动开发']]);
const event = parse('活动公告','设计工作坊','报名截止：2026-12-25 20:00','活动时间：2026-12-27 14:00-16:00','活动地点：创新中心 201').tasks[0];
assert.deepEqual([event.title, event.deadline, event.date, event.startTime], ['设计工作坊', '2026-12-25 20:00', '2026-12-27', '14:00']);
console.log('PASS 同屏作业与考试分开，报名截止与活动时间各自保留');

assert.equal(parse('G1658', '南京南 10:20', '杭州东 12:15'), null);
assert.deepEqual(validateTask(Object.assign(new TaskRecord(), { title: '123213' })), []);
console.log('PASS 遇到车票回退既有识别，纯数字标题可校验通过');

const {timeConflicts}=require('../entry/src/main/ets/domain/Timeline.ts');
const morning=Object.assign(new TaskRecord(),{title:'第一场',date:'2027-01-08',startTime:'09:00',endTime:'11:00'});
const overlap=Object.assign(new TaskRecord(),{title:'第二场',date:morning.date,startTime:'10:00',endTime:'12:00'});
const later=Object.assign(new TaskRecord(),{title:'第三场',date:morning.date,startTime:'11:00',endTime:'12:00'});
assert.deepEqual(timeConflicts(overlap,[morning]),[morning]);
assert.deepEqual(timeConflicts(later,[morning]),[]);
morning.id='existing';
assert.deepEqual(timeConflicts(morning,[morning]),[]);
console.log('PASS 待保存候选也能检测时间重叠，首尾相接与同一已保存事项不误报');
