const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const Module = require('node:module');
const ts = require(path.join(process.env.DEVECO_HOME, 'tools/hvigor/hvigor/node_modules/typescript'));
for (const extension of ['.ts', '.ets']) {
  require.extensions[extension] = (module, filename) => module._compile(ts.transpileModule(fs.readFileSync(filename, 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 }
  }).outputText, filename);
}
const { TaskRecord, SourceRecord, OcrLine } = require('../entry/src/main/ets/domain/Models.ts');
const { findTasks } = require('../entry/src/main/ets/domain/TaskSearch.ts');
const originalLoad = Module._load;
const action = 'ohos.want.action.sendData';
let records = [];
let shareReads = 0;
Module._load = function (id, parent, isMain) {
  if (id === '@kit.ShareKit') return { systemShare: { getSharedData: async () => {
    shareReads++;
    if (records === null) throw new Error('plain Want');
    return { getRecords: () => records };
  } } };
  if (id === '@kit.ArkData') return { uniformTypeDescriptor: {
    getTypeDescriptor: type => ({ belongsTo: target => type === 'general.png' && target === 'general.image' })
  } };
  return originalLoad.call(this, id, parent, isMain);
};
global.canIUse = () => true;
const { sharedImageFromWant } = require('../entry/src/main/ets/platform/SharedImage.ets');
Module._load = originalLoad;

const old = Object.assign(new TaskRecord(), {
  id: 'old', title: '信号实验 Lab 1', context: '算法基础', location: '实验楼 A205',
  date: '2025-01-03', status: '已完成', sourceIds: ['other', 'linked', 'cross-owner']
});
const removed = Object.assign(new TaskRecord(), {
  id: 'removed', title: old.title, status: '已删除', sourceIds: ['linked']
});
const recent = Object.assign(new TaskRecord(), {
  id: 'recent', title: '算法基础', updatedAt: 100, notes: '准备报告', sourceIds: ['linked']
});
const source = (id, value, ownerId = 'guest') => Object.assign(new SourceRecord(), {
  id, ownerId, lines: [new OcrLine('0', value)]
});
const sources = [
  source('linked', '验 收口令：维纳滤波'),
  source('other', '材料简介'),
  source('cross-owner', '其他账号材料', 'xjtu:another'),
  source('unlinked', '未关联材料')
];
const tasks = [old, removed, recent];
assert.deepEqual(findTasks(tasks, sources, 'ＬＡＢ 1').map(hit => hit.task.id), ['old']);
assert.deepEqual(findTasks(tasks, sources, 'a205 实验楼').map(hit => hit.task.id), ['old']);
assert.deepEqual(findTasks(tasks, sources, '算法基础').map(hit => hit.task.id), ['recent', 'old']);
console.log('PASS 全局搜索覆盖旧日期、已完成事项、课程、地点及大小写全半角');
const hit = findTasks(tasks, sources, 'LAB 验收口令');
assert.deepEqual(hit.map(item => [item.task.id, item.sourceId, item.excerpt]), [['old', 'linked', '验 收口令：维纳滤波']]);
for (const query of ['  ', '未关联材料', '其他账号材料']) assert.deepEqual(findTasks(tasks, sources, query), []);
assert.equal(findTasks(tasks, sources, '维纳滤波').length, 2);
console.log('PASS 原文匹配定位到正确来源，同一来源的独立事项保留，回收站及无关来源排除');

async function main() {
  const bundle = 'com.jietuchengshi.app';
  const uri = 'file://media/Photo/4/a.png';
  assert.equal(await sharedImageFromWant({ action: 'ohos.want.action.home' }, bundle), null);
  assert.equal(shareReads, 0);
  records = [{ uri, utd: 'general.png' }];
  assert.equal((await sharedImageFromWant({ action }, bundle)).uri, uri);
  records.push({ uri: 'file://media/Photo/5/b.png', utd: 'general.png' });
  assert.match((await sharedImageFromWant({ action, uri, type: 'image/png' }, bundle)).error, /一张/);
  console.log('PASS 系统分享仅处理图片分享动作，多图不会降级为第一张');
  records = null;
  assert.equal((await sharedImageFromWant({ action, uri, type: 'image/png' }, bundle)).uri, uri);
  for (const bad of [
    'https://example.com/s.png', 'file:///data/local/a.png', 'file://com.jietuchengshi.app/data/private.png',
    'file://com.sender.test/images/%2e%2e/private.png', 'file://com.sender.test/images/%5Ca.png'
  ]) {
    assert.equal((await sharedImageFromWant({ action, uri: bad, type: 'image/png' }, bundle)).uri, '');
  }
  assert.equal((await sharedImageFromWant({ action, uri, type: 'text/plain' }, bundle)).uri, '');
  console.log('PASS 标准图片 Want 可接入，网络、本机私有路径及非图片类型被排除');
}
main().catch(error => { console.error(error); process.exitCode = 1; });
