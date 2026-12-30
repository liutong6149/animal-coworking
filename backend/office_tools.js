// 员工手里的公司工具：看名单、派活、带话、请示。各家共用这一份说明。
import { tt } from './lang.js';
const always = { 'anthropic/alwaysLoad': true }, obj = (properties, required = []) => ({ type: 'object', properties, required });
/** delegate：能不能派活；ask：请示走不走这里；note：能不能带话 */
export const tools = ({ delegate = false, ask = true, note = true } = {}) => [
  ...(!ask ? [] : [{ name: 'permission', description: tt('向老板请示'), inputSchema: obj({ tool_name: { type: 'string' }, input: { type: 'object' }, tool_use_id: { type: 'string' } }, ['tool_name', 'input']) }]),
  ...(delegate ? [
    { name: 'staff', description: tt('查看公司里有哪些同事、各自的职位、现在有没有空。'), inputSchema: obj({}), annotations: { readOnlyHint: true }, _meta: always },
    { name: 'assign', description: tt('把任务派给公司里的同事（真实员工，会在自己的工位上做）。可以一次派给几个人，他们同时开工；全部做完后返回各自的汇报和文件夹。任务要写完整，同事看不到你和老板的对话。'),
      inputSchema: obj({ jobs: { type: 'array', minItems: 1, items: obj({ name: { type: 'string', description: tt('同事的名字') }, task: { type: 'string', description: tt('完整的任务说明') } }, ['name', 'task']) } }, ['jobs']), _meta: always }] : []),
  ...(!note ? [] : [
    { name: 'note', description: tt('给公司里的同事带一句话（老板让你“跟某某说”“转告另一个 agent”时用这个，不要去找别的会话）。同事在忙也可以：ta 手上的活做完就会看到。不用等回复，ta 的回答老板在 ta 的工位上看得到。不知道名字先用 staff 看名单。'),
      inputSchema: obj({ name: { type: 'string', description: tt('同事的名字') }, text: { type: 'string', description: tt('要带的话，写完整，同事看不到你和老板的对话') } }, ['name', 'text']), _meta: always },
    ...(delegate ? [] : [{ name: 'staff', description: tt('查看公司里有哪些同事、各自的职位、现在有没有空。'), inputSchema: obj({}), annotations: { readOnlyHint: true }, _meta: always }])])];
