'use strict';

/* =====================================================================
 * 汉末.起源 · 内容管理后台 前端
 * 单页应用：侧边栏导航 + 内容表/关卡/配置编辑 + 模组管理 + 合并预览 + 字段参考 + 校验
 * ===================================================================== */

const $ = (sel, root = document) => root.querySelector(sel);
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const clone = (v) => (v === undefined ? undefined : JSON.parse(JSON.stringify(v)));
const isObj = (v) => v !== null && typeof v === 'object' && !Array.isArray(v);

const TABLE_FILES = ['currencies', 'upgrades', 'heroes', 'enemies', 'skills', 'notices', 'events', 'visuals'];
const TABLE_META = {
  currencies: { title: '货币', icon: '钱' },
  upgrades: { title: '强化', icon: '强' },
  heroes: { title: '武将', icon: '将' },
  enemies: { title: '敌人', icon: '敌' },
  skills: { title: '计策', icon: '策' },
  notices: { title: '公告', icon: '告' },
  events: { title: '事件', icon: '事' },
  visuals: { title: '视觉', icon: '图' },
};
const NAMED_COLORS = { accent: '#e0b04a', gold: '#f0cf7a', red: '#e0604a', green: '#7fbf7a', white: '#ffffff' };
const IF_OPTS = [{ v: '', l: '总是执行' }, { v: 'hit', l: 'if hit（命中时）' }, { v: 'no_hit', l: 'if no_hit（未命中）' }, { v: 'healed', l: 'if healed（治疗生效）' }, { v: 'hero_alive', l: 'if hero_alive' }, { v: 'hero_down', l: 'if hero_down' }];

/* ---------------- 路径工具 ---------------- */
function getPath(obj, path) {
  if (!path) return obj;
  let cur = obj;
  for (const part of String(path).split('.')) {
    if (cur === null || cur === undefined) return undefined;
    cur = Array.isArray(cur) ? cur[Number(part)] : cur[part];
  }
  return cur;
}
function setPath(obj, path, val) {
  const parts = String(path).split('.');
  let cur = obj;
  for (let i = 0; i < parts.length - 1; i++) {
    const p = parts[i];
    const next = parts[i + 1];
    if (cur[p] === null || cur[p] === undefined || typeof cur[p] !== 'object') {
      cur[p] = /^\d+$/.test(next) ? [] : {};
    }
    cur = cur[p];
  }
  cur[parts[parts.length - 1]] = val;
}
function delPath(obj, path) {
  const parts = String(path).split('.');
  let cur = obj;
  for (let i = 0; i < parts.length - 1; i++) {
    cur = cur === null || cur === undefined ? undefined : cur[parts[i]];
    if (cur === null || cur === undefined) return;
  }
  const last = parts[parts.length - 1];
  if (Array.isArray(cur)) cur.splice(Number(last), 1);
  else delete cur[last];
}

/* ---------------- 全局状态 ---------------- */
const state = {
  view: 'overview',
  overview: null,
  content: null,
  reference: null,
  merged: null,
  modDetail: null,
  editor: null,
  search: '',
  mergedTab: 'heroes',
  mergedSearch: '',
  mergedOpen: {},
  godotRunning: false,
  godotResult: null,
  modal: null,
};

/* ---------------- API ---------------- */
async function api(path, opts) {
  const res = await fetch(path, opts);
  let data;
  try {
    data = await res.json();
  } catch (e) {
    throw new Error('服务器响应无法解析');
  }
  if (!res.ok) throw new Error(data && data.error ? data.error : '请求失败（' + res.status + '）');
  return data;
}
function putJson(path, value) {
  return api(path, { method: 'PUT', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(value) });
}
function postJson(path, value) {
  return api(path, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(value || {}) });
}
async function loadData() {
  const [overview, content, reference, merged] = await Promise.all([
    api('/api/overview'),
    api('/api/content'),
    api('/api/reference'),
    api('/api/merged'),
  ]);
  state.overview = overview;
  state.content = content;
  state.reference = reference;
  state.merged = merged;
}
function applyValidation(v) {
  if (v && state.overview) state.overview.validation = v;
}
function toast(msg, kind) {
  const root = $('#toast-root');
  const el = document.createElement('div');
  el.className = 'toast' + (kind ? ' ' + kind : '');
  el.textContent = msg;
  root.appendChild(el);
  setTimeout(() => { el.style.opacity = '0'; el.style.transition = 'opacity .3s'; }, 2600);
  setTimeout(() => el.remove(), 3000);
}

/* ---------------- 引用数据辅助 ---------------- */
function refList(key) { return (state.reference && state.reference[key]) || []; }
function mergedRecords(table) { return state.merged && state.merged.tables && state.merged.tables[table] ? state.merged.tables[table] : []; }
function mergedStages() { return state.merged && state.merged.levels && state.merged.levels.stages ? state.merged.levels.stages : []; }
function currencyOptions() {
  const seen = new Set();
  const out = [];
  mergedRecords('currencies').forEach((r) => {
    if (!seen.has(r.id)) { seen.add(r.id); out.push({ v: r.id, l: (r.record.name || r.id) + '（' + r.id + '）' }); }
  });
  refList('currencies').forEach((c) => {
    if (!seen.has(c.id)) { seen.add(c.id); out.push({ v: c.id, l: c.name + '（' + c.id + '）' }); }
  });
  return out;
}
function tableOptions(table) {
  return mergedRecords(table).map((r) => {
    const name = r.record.name || r.record.title || r.id;
    return { v: r.id, l: name + '（' + r.id + '）' };
  });
}
function statOptions() { return refList('stats').map((s) => ({ v: s, l: s })); }
function basePackId() { return state.overview && state.overview.base_pack ? state.overview.base_pack.id : ''; }
function packLabel(pack) { return pack === basePackId() ? '基础' : pack; }
function packBadge(pack) {
  if (!pack) return '';
  if (pack === basePackId()) return '<span class="badge base">基础</span>';
  return '<span class="badge mod" title="来自模组 ' + esc(pack) + '">模组 ' + esc(pack) + '</span>';
}
function kindBadge(kind) {
  if (kind === 'new') return '<span class="badge new">新增</span>';
  if (kind === 'patch') return '<span class="badge patch">覆盖</span>';
  if (kind === 'remove') return '<span class="badge remove">删除</span>';
  return '';
}

/* =====================================================================
 * 字段定义
 * ===================================================================== */
const CMP_FIELDS = [
  { k: 'eq', l: 'eq (=)', t: 'num', opt: true },
  { k: 'ne', l: 'ne (≠)', t: 'num', opt: true },
  { k: 'gte', l: 'gte (≥)', t: 'num', opt: true },
  { k: 'gt', l: 'gt (>)', t: 'num', opt: true },
  { k: 'lte', l: 'lte (≤)', t: 'num', opt: true },
  { k: 'lt', l: 'lt (<)', t: 'num', opt: true },
];

const COND_FIELDS = {
  wave: CMP_FIELDS,
  kills: CMP_FIELDS,
  run_time: CMP_FIELDS,
  currency: [{ k: 'id', l: '货币', t: 'select', from: 'currencies' }, ...CMP_FIELDS],
  wall_ratio: [{ k: 'below', l: 'below（低于）', t: 'num', opt: true }, { k: 'above', l: 'above（高于）', t: 'num', opt: true }, ...CMP_FIELDS],
  upgrade_level: [{ k: 'id', l: '强化 id', t: 'select', from: 'upgrades' }, ...CMP_FIELDS],
  hero_level: [{ k: 'id', l: '武将 id', t: 'select', from: 'heroes', allowMain: true }, ...CMP_FIELDS],
  flag: [{ k: 'key', l: '标记名', t: 'text' }, { k: 'value', l: '期望值（默认 true）', t: 'jsonval', opt: true }],
  chance: [{ k: 'p', l: '概率 p（0~1）', t: 'num' }],
  payload: [
    { k: 'key', l: '载荷字段', t: 'text' },
    { k: 'eq', l: 'eq', t: 'jsonval', opt: true },
    { k: 'ne', l: 'ne', t: 'jsonval', opt: true },
    { k: 'in', l: 'in（JSON 数组）', t: 'json', opt: true },
    { k: 'truthy', l: 'truthy', t: 'jsonval', opt: true },
  ],
  stage: [{ k: 'id', l: '关卡 id', t: 'select', from: 'stages' }],
};

const POS_FIELD = { k: 'pos', l: '位置', t: 'pos' };
const CENTER_FIELD = { k: 'center', l: '中心位置', t: 'pos' };
const DAMAGE_FIELD = { k: 'damage', l: '伤害', t: 'numspec' };
const PIERCE_FIELD = { k: 'pierce', l: '破甲 0~1', t: 'num', opt: true };
const SOURCE_FIELD = { k: 'source', l: '伤害来源', t: 'select', opts: ['ability', 'skill', 'event'], empty: '（默认）', opt: true };
const COLOR_FIELD = { k: 'color', l: '颜色', t: 'colorspec' };

const OP_FIELDS = {
  damage_area: [CENTER_FIELD, { k: 'offset', l: '偏移 [x,y]', t: 'vec2' }, { k: 'radius', l: '半径', t: 'num', opt: true }, DAMAGE_FIELD, PIERCE_FIELD, { k: 'stun', l: '眩晕(秒)', t: 'numspec', opt: true }, SOURCE_FIELD],
  stun_area: [CENTER_FIELD, { k: 'offset', l: '偏移 [x,y]', t: 'vec2' }, { k: 'radius', l: '半径', t: 'num', opt: true }, { k: 'stun', l: '眩晕(秒)', t: 'numspec' }],
  damage_all: [DAMAGE_FIELD, PIERCE_FIELD, { k: 'stun', l: '眩晕(秒)', t: 'numspec', opt: true }, { k: 'source', l: '伤害来源', t: 'select', opts: ['skill', 'ability', 'event'], empty: '（默认）', opt: true }],
  damage_front: [DAMAGE_FIELD, PIERCE_FIELD, SOURCE_FIELD],
  damage_chain: [{ k: 'band', l: '判定带宽度', t: 'num', opt: true }, { k: 'max_targets', l: '最多目标数', t: 'int', opt: true }, { k: 'x_tolerance', l: 'X 容差', t: 'num', opt: true }, DAMAGE_FIELD, PIERCE_FIELD, SOURCE_FIELD],
  talisman: [{ k: 'target', l: '目标选择', t: 'select', opts: ['densest', 'front'], empty: '（默认 densest）', opt: true }, { k: 'radius', l: '半径', t: 'num', opt: true }, { k: 'max_x', l: '最大 X', t: 'num', opt: true }, DAMAGE_FIELD, { k: 'burn_dps', l: '灼烧 DPS', t: 'numspec', opt: true }, { k: 'burn_time', l: '灼烧时间', t: 'num', opt: true }, PIERCE_FIELD, { k: 'text', l: '命中飘字', t: 'text' }, { k: 'impact_color', l: '命中颜色', t: 'colorspec', opt: true }, { k: 'impact_sound', l: '命中音效', t: 'select', from: 'audio', empty: '（默认 fire）', opt: true }, { k: 'sound', l: '施放音效', t: 'select', from: 'audio', empty: '（无）', opt: true }, { k: 'volume_db', l: '音量 dB', t: 'num', opt: true }],
  fire_zone: [{ k: 'target', l: '目标选择', t: 'select', opts: ['densest', 'front'], empty: '（默认 densest）', opt: true }, { k: 'radius', l: '半径', t: 'num', opt: true }, { k: 'max_x', l: '最大 X', t: 'num', opt: true }, { k: 'offset', l: '落点偏移 [x,y]', t: 'vec2' }, { k: 'duration', l: '持续时间', t: 'num', opt: true }, { k: 'total', l: '总伤害', t: 'numspec' }, PIERCE_FIELD, { k: 'burn_ratio', l: '灼烧比例', t: 'num', opt: true }, { k: 'burn_time', l: '灼烧时间', t: 'num', opt: true }, { k: 'tick_interval', l: '跳伤间隔', t: 'num', opt: true }],
  heal_wall: [{ k: 'flat', l: '固定修复', t: 'numspec', opt: true }, { k: 'ratio', l: '最大生命比例', t: 'numspec', opt: true }],
  heal_hero: [{ k: 'flat', l: '固定治疗', t: 'numspec', opt: true }, { k: 'percent', l: '最大生命比例', t: 'numspec', opt: true }],
  buff: [{ k: 'kind', l: '增益类型', t: 'select', opts: ['arrow_rain', 'drum'] }, { k: 'time', l: '持续时间', t: 'num', opt: true }, { k: 'rate', l: '箭雨射速倍率', t: 'num', opt: true }, { k: 'extra_interval', l: '箭雨额外间隔', t: 'num', opt: true }, { k: 'extra_start', l: '箭雨起始延迟', t: 'num', opt: true }, { k: 'dmg_mult', l: '战鼓伤害倍率', t: 'num', opt: true }, { k: 'speed_mult', l: '战鼓攻速倍率', t: 'num', opt: true }],
  fx_ring: [POS_FIELD, { k: 'offset', l: '偏移 [x,y]', t: 'vec2' }, { k: 'r0', l: '起始半径', t: 'num', opt: true }, { k: 'r1', l: '结束半径', t: 'num', opt: true }, COLOR_FIELD, { k: 'life', l: '时长', t: 'num', opt: true }, { k: 'width', l: '线宽', t: 'num', opt: true }],
  fx_streak: [{ k: 'from', l: '起点位置', t: 'pos' }, { k: 'from_offset', l: '起点偏移 [x,y]', t: 'vec2' }, { k: 'to', l: '终点位置', t: 'pos' }, { k: 'to_offset', l: '终点偏移 [x,y]', t: 'vec2' }, COLOR_FIELD, { k: 'width', l: '线宽', t: 'num', opt: true }, { k: 'life', l: '时长', t: 'num', opt: true }],
  fx_text: [POS_FIELD, { k: 'offset', l: '偏移 [x,y]', t: 'vec2' }, { k: 'text', l: '文本', t: 'text' }, COLOR_FIELD, { k: 'size', l: '字号', t: 'int', opt: true }, { k: 'life', l: '时长', t: 'num', opt: true }, { k: 'rise', l: '上浮速度', t: 'num', opt: true }, { k: 'gravity', l: '重力', t: 'num', opt: true }, { k: 'serif', l: '衬线字体', t: 'bool' }],
  fx_burst: [POS_FIELD, { k: 'offset', l: '偏移 [x,y]', t: 'vec2' }, COLOR_FIELD, { k: 'count', l: '粒子数', t: 'int', opt: true }, { k: 'speed', l: '速度', t: 'num', opt: true }, { k: 'life', l: '寿命', t: 'num', opt: true }, { k: 'size', l: '大小', t: 'num', opt: true }, { k: 'gravity', l: '重力', t: 'num', opt: true }, { k: 'kind', l: '粒子类型', t: 'text' }],
  fx_banner: [{ k: 'title', l: '主标题', t: 'text' }, { k: 'sub', l: '副标题', t: 'text' }, COLOR_FIELD, { k: 'life', l: '时长', t: 'num', opt: true }],
  fx_boulders: [{ k: 'count', l: '落石数', t: 'int', opt: true }, { k: 'radius', l: '基础半径', t: 'num', opt: true }, { k: 'radius_per_target', l: '目标半径系数', t: 'num', opt: true }, { k: 'delay', l: '延迟', t: 'num', opt: true }],
  sound: [{ k: 'name', l: '音效名', t: 'select', from: 'audio' }, { k: 'volume_db', l: '音量 dB', t: 'num', opt: true }, { k: 'pitch', l: '音高（数字或 [min,max]）', t: 'json', opt: true }],
  trauma: [{ k: 'amount', l: '震动强度', t: 'numspec' }],
  toast: [{ k: 'text', l: '文本', t: 'text' }, COLOR_FIELD],
  show_notice: [{ k: 'id', l: '公告 id', t: 'select', from: 'notices' }],
  grant_currency: [{ k: 'currency', l: '货币', t: 'select', from: 'currencies' }, { k: 'amount', l: '数量', t: 'numspec' }, { k: 'reason', l: '原因标签', t: 'text' }],
  spend_currency: [{ k: 'currency', l: '货币', t: 'select', from: 'currencies' }, { k: 'amount', l: '数量', t: 'numspec' }, { k: 'reason', l: '原因标签', t: 'text' }],
  set_flag: [{ k: 'key', l: '标记名', t: 'text' }, { k: 'value', l: '值（默认 true）', t: 'jsonval', opt: true }],
  clear_flag: [{ k: 'key', l: '标记名', t: 'text' }],
  fire_event: [{ k: 'id', l: '事件 id', t: 'select', from: 'events' }, { k: 'payload', l: '载荷（JSON 对象）', t: 'json', opt: true }],
  grant_upgrade: [{ k: 'id', l: '强化 id', t: 'select', from: 'upgrades' }, { k: 'levels', l: '等级数', t: 'int', opt: true }],
  grant_hero: [{ k: 'id', l: '武将 id', t: 'select', from: 'heroes' }, { k: 'levels', l: '等级数', t: 'int', opt: true }],
  spawn_enemy: [{ k: 'type', l: '敌人类型', t: 'select', from: 'enemies' }, { k: 'count', l: '数量', t: 'int', opt: true }],
};

const SCHEMAS = {
  currencies: {
    desc: '定义局内货币：初始数量、上限与是否为主货币。',
    fields: [
      { k: 'id', l: 'ID', t: 'text', req: true, ph: '小写字母/数字/下划线' },
      { k: 'name', l: '名称', t: 'text', req: true },
      { k: 'glyph', l: '图标字', t: 'text' },
      { k: 'color', l: '颜色', t: 'color' },
      { k: 'start', l: '初始数量', t: 'num' },
      { k: 'cap', l: '上限（0 = 不限）', t: 'num' },
      { k: 'primary', l: '主货币', t: 'bool', text: '作为默认货币' },
      { k: 'desc', l: '说明', t: 'textarea', wide: true },
    ],
  },
  upgrades: {
    desc: '强化项：花费、成长、解锁条件与属性效果。',
    fields: [
      { k: 'id', l: 'ID', t: 'text', req: true },
      { k: 'name', l: '名称', t: 'text', req: true },
      { k: 'glyph', l: '图标字', t: 'text' },
      { k: 'short', l: '简述', t: 'text', wide: true },
      { k: 'base_cost', l: '基础花费', t: 'cost', wide: true },
      { k: 'growth', l: '每级花费倍率', t: 'num' },
      { k: 'max_level', l: '最大等级（0 = 不限）', t: 'int' },
      { k: 'accent', l: '强调色', t: 'color' },
      { k: 'unlock', l: '解锁条件', t: 'unlock', wide: true },
      { k: 'effects', l: '属性效果', t: 'effects', wide: true },
      { k: 'heal_on_buy', l: '购买时按比例修复城墙', t: 'pair', keys: [['stat', '属性', 'selectStat'], ['ratio', '比例', 'num']], wide: true },
      { k: 'heal_hero_on_buy', l: '购买时治疗主将比例', t: 'num', opt: true },
    ],
  },
  heroes: {
    desc: '武将：招募/升级花费、解锁条件与自动施放的绝技（ability）。',
    fields: [
      { k: 'id', l: 'ID', t: 'text', req: true },
      { k: 'name', l: '名称', t: 'text', req: true },
      { k: 'title', l: '称号', t: 'text' },
      { k: 'glyph', l: '图标字', t: 'text' },
      { k: 'visual', l: '立绘键名', t: 'text' },
      { k: 'accent', l: '强调色', t: 'color' },
      { k: 'desc', l: '描述', t: 'textarea', wide: true },
      { k: 'recruit_cost', l: '招募花费', t: 'cost', wide: true },
      { k: 'upgrade_base', l: '升级基础花费', t: 'cost', wide: true },
      { k: 'upgrade_growth', l: '升级花费倍率', t: 'num' },
      { k: 'max_level', l: '最大等级（0 = 不限）', t: 'int' },
      { k: 'unlock', l: '解锁条件', t: 'unlock', wide: true },
      { k: 'ability', l: '绝技（ability）', t: 'ability', wide: true },
    ],
  },
  enemies: {
    desc: '敌人与首领：生命、速度、伤害、外观配色等。',
    fields: [
      { k: 'id', l: 'ID', t: 'text', req: true },
      { k: 'name', l: '名称', t: 'text', req: true },
      { k: 'title', l: '称号', t: 'text' },
      { k: 'visual', l: '立绘键名', t: 'text' },
      { k: 'boss', l: '首领', t: 'bool', text: '作为首领（可进 bosses 列表）' },
      { k: 'hp', l: '生命', t: 'num' },
      { k: 'speed', l: '速度', t: 'num' },
      { k: 'armor', l: '护甲 0~1', t: 'num' },
      { k: 'bounty', l: '赏金', t: 'int' },
      { k: 'dmg', l: '攻击伤害', t: 'num' },
      { k: 'atk_interval', l: '攻击间隔', t: 'num' },
      { k: 'wall_dmg', l: '对城墙伤害', t: 'num' },
      { k: 'spacing', l: '队列间距', t: 'num' },
      { k: 'radius', l: '碰撞半径', t: 'num' },
      { k: 'scale', l: '缩放', t: 'num' },
      { k: 'heal_power', l: '治疗强度', t: 'num' },
      { k: 'heal_interval', l: '治疗间隔', t: 'num' },
      { k: 'heal_range', l: '治疗范围', t: 'num' },
      { k: 'turban', l: '头巾色', t: 'color' },
      { k: 'cloth', l: '衣服色', t: 'color' },
      { k: 'accent', l: '强调色', t: 'color' },
    ],
  },
  skills: {
    desc: '计策：冷却、解锁、可选花费与动作列表。',
    fields: [
      { k: 'id', l: 'ID', t: 'text', req: true },
      { k: 'name', l: '名称', t: 'text', req: true },
      { k: 'key', l: '按键', t: 'text' },
      { k: 'alt_key', l: '备用按键', t: 'text' },
      { k: 'cooldown', l: '冷却（秒）', t: 'num' },
      { k: 'accent', l: '强调色', t: 'color' },
      { k: 'unlock', l: '解锁条件', t: 'unlock', wide: true },
      { k: 'cost', l: '施放花费（可选）', t: 'cost', wide: true },
      { k: 'desc', l: '描述', t: 'textarea', wide: true },
      { k: 'actions', l: '动作列表', t: 'actions', wide: true },
    ],
  },
  notices: {
    desc: '公告：标题界面公告（placement=title）或对局内提示/横幅（placement=play）。',
    fields: [],
  },
  visuals: {
    desc: '贴图视觉定义：按 id 与 heroes / enemies 的 visual 字段对应，支持单图 / 网格序列帧 / 图集；未定义时回退到程序化矢量绘制。',
    fields: [],
  },
  events: {
    desc: '事件规则：触发器 + 条件 + 动作。',
    fields: [
      { k: 'id', l: 'ID', t: 'text', req: true },
      { k: 'trigger', l: '触发器', t: 'select', from: 'triggers' },
      { k: 'once', l: '只触发一次', t: 'bool', text: '整局只触发一次' },
      { k: 'cooldown', l: '冷却（秒）', t: 'num', opt: true },
      { k: 'every', l: '周期（秒）', t: 'num', opt: true, hint: '仅 trigger = interval 时生效' },
      { k: 'enabled', l: '启用', t: 'bool', text: '启用该事件' },
      { k: 'conditions', l: '触发条件', t: 'conditions', wide: true },
      { k: 'actions', l: '执行动作', t: 'actions', wide: true },
    ],
  },
};

/* =====================================================================
 * 字段渲染
 * ===================================================================== */
function bind(path, kind, f) {
  let a = `data-bind="${esc(path)}" data-kind="${kind}"`;
  if (f && f.opt) a += ' data-optional="1"';
  return a;
}
function fieldWrap(f, inner, extraCls) {
  const wide = f.wide ? ' wide' : '';
  const hint = f.hint ? `<span class="hint">${esc(f.hint)}</span>` : '';
  return `<div class="field${wide}${extraCls ? ' ' + extraCls : ''}"><span class="field-label">${esc(f.l || f.k)}${f.req ? ' <span class="req">*</span>' : ''}${f.showKey === false ? '' : ` <span class="k">${esc(f.k)}</span>`}</span>${inner}${hint}</div>`;
}
function colorHex(c) {
  if (!c) return '#e0b04a';
  if (NAMED_COLORS[c]) return NAMED_COLORS[c];
  if (typeof c === 'string' && /^#[0-9a-fA-F]{6}/.test(c)) return c.slice(0, 7);
  if (typeof c === 'string' && /^#[0-9a-fA-F]{3}$/.test(c)) return '#' + c[1] + c[1] + c[2] + c[2] + c[3] + c[3];
  return '#e0b04a';
}
function selectHtml(path, val, options, attrs) {
  const cur = val === undefined || val === null ? '' : String(val);
  const opts = options.slice();
  if (cur !== '' && !opts.some((o) => String(o.v) === cur)) opts.unshift({ v: cur, l: cur + '（未在当前列表）' });
  return `<select ${attrs}>${opts.map((o) => `<option value="${esc(o.v)}" ${String(o.v) === cur ? 'selected' : ''}>${esc(o.l)}</option>`).join('')}</select>`;
}
function optsFrom(f) {
  if (f.opts) return f.opts.map((o) => (typeof o === 'string' ? { v: o, l: o } : o));
  switch (f.from) {
    case 'currencies': return currencyOptions();
    case 'enemies': return tableOptions('enemies');
    case 'heroes': return tableOptions('heroes');
    case 'upgrades': return tableOptions('upgrades');
    case 'notices': return tableOptions('notices');
    case 'events': return tableOptions('events');
    case 'skills': return tableOptions('skills');
    case 'stages': return mergedStages().map((s) => ({ v: s.id, l: (s.record.name || s.id) + '（' + s.id + '）' }));
    case 'stats': return statOptions();
    case 'audio': return refList('audio').map((s) => ({ v: s, l: s }));
    case 'positions': return refList('positions').map((s) => ({ v: s, l: s }));
    case 'triggers': return refList('triggers').map((s) => ({ v: s, l: s }));
    case 'ops': return refList('ops').map((s) => ({ v: s, l: s }));
    case 'conditions': return refList('conditions').map((s) => ({ v: s, l: s }));
    case 'colors': return refList('colors').map((s) => ({ v: s, l: s }));
  }
  return [];
}
function renderFields(fields, basePath) {
  return `<div class="form-grid">${fields.map((f) => renderField(f, basePath)).join('')}</div>`;
}
function renderField(f, basePath) {
  const path = basePath ? `${basePath}.${f.k}` : f.k;
  const val = getPath(state.editor.form, path);
  switch (f.t) {
    case 'text':
      return fieldWrap(f, `<input type="text" ${bind(path, 'str', f)} value="${esc(val ?? '')}" placeholder="${esc(f.ph || '')}">`);
    case 'textarea':
      return fieldWrap(f, `<textarea ${bind(path, 'str', f)} placeholder="${esc(f.ph || '')}">${esc(val ?? '')}</textarea>`);
    case 'num':
      return fieldWrap(f, `<input type="number" step="${f.step || 'any'}" ${bind(path, 'num', f)} value="${val ?? ''}" placeholder="${esc(f.ph || '')}">`);
    case 'int':
      return fieldWrap(f, `<input type="number" step="1" ${bind(path, 'int', f)} value="${val ?? ''}" placeholder="${esc(f.ph || '')}">`);
    case 'bool':
      return `<div class="field${f.wide ? ' wide' : ''}"><span class="field-label">${esc(f.l)} <span class="k">${esc(f.k)}</span></span><div class="check-line inline"><input type="checkbox" ${bind(path, 'bool', f)} ${val ? 'checked' : ''}> <span>${esc(f.text || '启用')}</span></div></div>`;
    case 'color':
      return fieldWrap(f, `<div class="color-row"><input type="text" ${bind(path, 'str', f)} value="${esc(val ?? '')}" placeholder="如 #e0b04a"><input type="color" data-colorpick="${esc(path)}" value="${colorHex(val)}"></div>`);
    case 'select': {
      let options = optsFrom(f);
      if (f.empty !== undefined) options = [{ v: '', l: f.empty }, ...options];
      if (f.allowMain) options = [...options, { v: 'main', l: 'main（主将）' }];
      const kind = f.kind || 'str';
      return fieldWrap(f, selectHtml(path, val, options, `${bind(path, kind, f)}${f.rerender ? ' data-rerender="1"' : ''}`));
    }
    case 'json':
      return fieldWrap(f, `<textarea class="mono" rows="2" ${bind(path, 'json', f)} placeholder="${esc(f.ph || 'JSON')}">${val === undefined ? '' : esc(JSON.stringify(val))}</textarea>`);
    case 'jsonval': {
      let txt = '';
      if (val !== undefined) txt = typeof val === 'string' ? val : JSON.stringify(val);
      return fieldWrap(f, `<input type="text" ${bind(path, 'jsonval', f)} value="${esc(txt)}" placeholder="true / 1 / &quot;文本&quot;">`);
    }
    case 'cost': return fieldWrap(f, renderCost(path, val));
    case 'unlock': return fieldWrap(f, renderUnlock(path, val));
    case 'actions': return fieldWrap(f, renderActions(path, val));
    case 'conditions': return fieldWrap(f, renderConditions(path, val));
    case 'effects': return fieldWrap(f, renderEffects(path, val));
    case 'numspec': return fieldWrap(f, renderNumSpec(path, val, f));
    case 'colorspec': return fieldWrap(f, renderColorSpec(path, val, f));
    case 'vec2': return fieldWrap(f, renderVec2(path, val));
    case 'pos': return fieldWrap(f, renderPos(path, val, f));
    case 'pool': return fieldWrap(f, renderPool(path, val));
    case 'bosses': return fieldWrap(f, renderBosses(path, val));
    case 'bonus': return fieldWrap(f, renderBonus(path, val));
    case 'scaling': return fieldWrap(f, renderScaling(path, val));
    case 'pair': return fieldWrap(f, renderPair(path, val, f));
    case 'ability': return fieldWrap(f, renderAbility(path, val));
    case 'deps': return fieldWrap(f, renderDeps(path, val, f.currentId || ''));
    case 'info': return fieldWrap(f, `<div class="dim small">${esc(f.text || '')}</div>`);
  }
  return fieldWrap(f, `<div class="dim small">不支持的字段类型：${esc(f.t)}</div>`);
}

function renderVec2(path, val) {
  const x = Array.isArray(val) ? val[0] : (isObj(val) ? val.x : undefined);
  const y = Array.isArray(val) ? val[1] : (isObj(val) ? val.y : undefined);
  return `<div class="row" style="gap:6px;flex-wrap:nowrap"><input type="number" step="any" style="width:78px;flex:0 0 78px" data-bind="${esc(path)}" data-kind="vec" data-sub="0" value="${x ?? ''}" placeholder="x"><input type="number" step="any" style="width:78px;flex:0 0 78px" data-bind="${esc(path)}" data-kind="vec" data-sub="1" value="${y ?? ''}" placeholder="y"></div>`;
}

function renderNumSpec(path, val, f) {
  if (isObj(val)) {
    const keys = ['base', 'per_level', 'per_wave', 'scale', 'min', 'max'];
    return `<div class="subbox"><div class="sub-title">成长公式 <span class="dim">(base + per_level×等级 + per_wave×波次) × scale，再受 min/max 限制</span><span class="spacer"></span><button type="button" class="btn sm" data-act="numspec-flat" data-path="${esc(path)}">简化为数字</button></div><div class="form-grid" style="grid-template-columns:repeat(3,minmax(0,1fr))">${keys.map((k) => `<div class="field"><span class="field-label">${k}</span><input type="number" step="any" data-bind="${esc(path)}.${k}" data-kind="num" data-optional="1" value="${val[k] ?? ''}" placeholder="—"></div>`).join('')}</div></div>`;
  }
  return `<div class="row" style="gap:6px;flex-wrap:nowrap"><input type="number" step="any" data-bind="${esc(path)}" data-kind="num" ${f && f.opt ? 'data-optional="1"' : ''} value="${val ?? ''}" placeholder="数字" style="flex:1"><button type="button" class="btn sm" data-act="numspec-expand" data-path="${esc(path)}" title="改为成长公式">公式</button></div>`;
}

function renderColorSpec(path, val, f) {
  if (isObj(val)) {
    return `<div class="subbox"><div class="sub-title">颜色对象 <span class="spacer"></span><button type="button" class="btn sm" data-act="color-flat" data-path="${esc(path)}">简化为颜色值</button></div><div class="color-row"><input type="text" data-bind="${esc(path)}.color" data-kind="str" value="${esc(val.color ?? '')}" placeholder="accent / #hex"><input type="color" data-colorpick="${esc(path)}" value="${colorHex(val.color)}"></div><div class="form-grid" style="grid-template-columns:repeat(3,minmax(0,1fr));margin-top:6px">${['alpha', 'lighten', 'darken'].map((k) => `<div class="field"><span class="field-label">${k}</span><input type="number" step="any" data-bind="${esc(path)}.${k}" data-kind="num" data-optional="1" value="${val[k] ?? ''}" placeholder="—"></div>`).join('')}</div></div>`;
  }
  return `<div class="color-row"><input type="text" data-bind="${esc(path)}" data-kind="str" ${f && f.opt ? 'data-optional="1"' : ''} value="${esc(val ?? '')}" placeholder="accent / #hex / gold"><input type="color" data-colorpick="${esc(path)}" value="${colorHex(val)}"><button type="button" class="btn sm" data-act="color-expand" data-path="${esc(path)}" title="添加透明度 / 明暗">+</button></div>`;
}

function renderPos(path, val, f) {
  if (isObj(val)) {
    return `<div class="subbox"><div class="sub-title">自定义坐标 <span class="spacer"></span><button type="button" class="btn sm" data-act="pos-preset" data-path="${esc(path)}">改回预设位置</button></div><div class="row" style="gap:6px"><input type="number" step="any" style="width:80px" data-bind="${esc(path)}.x" data-kind="num" value="${val.x ?? 0}" placeholder="x"><input type="number" step="any" style="width:80px" data-bind="${esc(path)}.y" data-kind="num" value="${val.y ?? 0}" placeholder="y"></div></div>`;
  }
  const options = [{ v: '', l: '（默认）' }, ...refList('positions').map((p) => ({ v: p, l: p })), { v: '__custom__', l: '自定义坐标 {x,y}…' }];
  return selectHtml(path, val, options, `${bind(path, 'pos', f)} data-rerender="1"`);
}

function renderCost(path, val) {
  const obj = isObj(val) ? val : {};
  const opts = currencyOptions();
  const rows = Object.keys(obj).map((cid) => {
    const curOpts = opts.some((o) => o.v === cid) ? opts : [{ v: cid, l: cid + '（未定义）' }, ...opts];
    return `<div class="kv-row"><select data-act="cost-cur" data-path="${esc(path)}" data-old="${esc(cid)}">${curOpts.map((o) => `<option value="${esc(o.v)}" ${o.v === cid ? 'selected' : ''}>${esc(o.l)}</option>`).join('')}</select><input type="number" step="1" data-bind="${esc(path)}.${esc(cid)}" data-kind="num" value="${obj[cid] ?? 0}"><button type="button" class="btn sm danger" data-act="cost-del" data-path="${esc(path)}" data-key="${esc(cid)}" title="移除该货币">×</button></div>`;
  }).join('');
  return `<div class="subbox"><div class="sub-title">花费 / 数量 <span class="dim">{货币id: 数量}</span><span class="spacer"></span><button type="button" class="btn sm" data-act="cost-add" data-path="${esc(path)}">+ 货币</button></div>${rows || '<div class="dim small">尚未设置货币，点击右上角添加</div>'}</div>`;
}

function renderUnlock(path, val) {
  const obj = isObj(val) ? val : null;
  if (!obj) {
    return `<div class="subbox"><div class="row"><span class="dim small">无解锁条件（默认直接可用）</span><span class="spacer"></span><button type="button" class="btn sm" data-act="unlock-add" data-path="${esc(path)}">设置解锁条件</button></div></div>`;
  }
  return `<div class="subbox"><div class="sub-title">解锁条件 <span class="dim">wave / flag / hero 任填一项或多项</span><span class="spacer"></span><button type="button" class="btn sm danger" data-act="obj-del" data-path="${esc(path)}">清除</button></div><div class="form-grid" style="grid-template-columns:repeat(3,minmax(0,1fr))"><div class="field"><span class="field-label">波次 wave</span><input type="number" step="1" data-bind="${esc(path)}.wave" data-kind="int" data-optional="1" value="${obj.wave ?? ''}" placeholder="如 4"></div><div class="field"><span class="field-label">标记 flag</span><input type="text" data-bind="${esc(path)}.flag" data-kind="str" data-optional="1" value="${esc(obj.flag ?? '')}" placeholder="如 unlocked_x"></div><div class="field"><span class="field-label">前置武将 hero</span>${selectHtml(`${path}.hero`, obj.hero ?? '', [{ v: '', l: '（无）' }, ...tableOptions('heroes')], bind(`${path}.hero`, 'str', { opt: true }))}</div></div></div>`;
}

function renderActions(path, val) {
  const list = Array.isArray(val) ? val : [];
  const cards = list.map((a, i) => renderActionCard(path, a || {}, i, list.length)).join('');
  return `<div class="subbox"><div class="sub-title">动作列表 <span class="dim">${list.length} 个动作，按顺序执行</span><span class="spacer"></span><button type="button" class="btn sm" data-act="action-add" data-path="${esc(path)}">+ 添加动作</button></div>${cards || '<div class="dim small">暂无动作</div>'}</div>`;
}
function renderActionCard(path, a, i, total) {
  const p = `${path}.${i}`;
  const op = a.op || '';
  const opOpts = refList('ops').map((o) => ({ v: o, l: o }));
  if (op && !opOpts.some((o) => o.v === op)) opOpts.unshift({ v: op, l: op + '（未知）' });
  const fields = OP_FIELDS[op] || [];
  const known = new Set(['op', 'if', ...fields.map((f) => f.k)]);
  const extra = Object.keys(a).filter((k) => !known.has(k));
  return `<div class="list-card"><div class="list-card-head"><span class="idx">#${i + 1}</span><select data-act="action-op" data-path="${esc(path)}" data-idx="${i}" title="动作类型">${opOpts.map((o) => `<option value="${esc(o.v)}" ${o.v === op ? 'selected' : ''}>${esc(o.l)}</option>`).join('')}</select>${selectHtml(`${p}.if`, a.if ?? '', IF_OPTS, bind(`${p}.if`, 'str', { opt: true }))}<span class="lc-actions"><button type="button" class="btn icon" data-act="list-move" data-path="${esc(path)}" data-idx="${i}" data-dir="-1" title="上移" ${i === 0 ? 'disabled' : ''}>↑</button><button type="button" class="btn icon" data-act="list-move" data-path="${esc(path)}" data-idx="${i}" data-dir="1" title="下移" ${i === total - 1 ? 'disabled' : ''}>↓</button><button type="button" class="btn icon" data-act="list-dup" data-path="${esc(path)}" data-idx="${i}" title="复制">⧉</button><button type="button" class="btn icon danger" data-act="list-del" data-path="${esc(path)}" data-idx="${i}" title="删除">×</button></span></div>${fields.length ? `<div class="form-grid" style="grid-template-columns:repeat(3,minmax(0,1fr))">${fields.map((f) => renderField(f, p)).join('')}</div>` : '<div class="dim small">该动作无额外字段</div>'}${extra.length ? `<div class="dim small" style="margin-top:6px">附加字段：<span class="mono">${extra.map(esc).join(', ')}</span>（可在右侧 JSON 中编辑）</div>` : ''}</div>`;
}

function renderConditions(path, val) {
  if (isObj(val)) {
    return `<div class="subbox"><div class="dim small">conditions 当前为对象形式，请直接在右侧 JSON 中编辑，或改为数组形式后使用可视化编辑。</div></div>`;
  }
  const list = Array.isArray(val) ? val : [];
  const cards = list.map((c, i) => renderCondCard(path, c || {}, i)).join('');
  return `<div class="subbox"><div class="sub-title">触发条件 <span class="dim">${list.length} 个条件，全部满足才触发（AND）</span><span class="spacer"></span><button type="button" class="btn sm" data-act="cond-add" data-path="${esc(path)}">+ 添加条件</button></div>${cards || '<div class="dim small">无条件（每次触发都满足）</div>'}</div>`;
}
function renderCondCard(path, c, i) {
  const p = `${path}.${i}`;
  const type = c.type || '';
  const typeOpts = refList('conditions').map((x) => ({ v: x, l: x }));
  if (type && !typeOpts.some((o) => o.v === type)) typeOpts.unshift({ v: type, l: type + '（未知）' });
  const fields = COND_FIELDS[type] || [];
  return `<div class="list-card"><div class="list-card-head"><span class="idx">#${i + 1}</span><select data-act="cond-type" data-path="${esc(path)}" data-idx="${i}" title="条件类型">${typeOpts.map((o) => `<option value="${esc(o.v)}" ${o.v === type ? 'selected' : ''}>${esc(o.l)}</option>`).join('')}</select><label class="switch" style="margin-left:4px"><input type="checkbox" data-bind="${esc(p)}.negate" data-kind="bool" ${c.negate ? 'checked' : ''}><span class="track"></span><span>取反</span></label><span class="lc-actions"><button type="button" class="btn icon danger" data-act="list-del" data-path="${esc(path)}" data-idx="${i}">×</button></span></div>${fields.length ? `<div class="form-grid" style="grid-template-columns:repeat(4,minmax(0,1fr))">${fields.map((f) => renderField(f, p)).join('')}</div>` : '<div class="dim small">该条件无参数</div>'}</div>`;
}

function renderEffects(path, val) {
  const list = Array.isArray(val) ? val : [];
  const cards = list.map((e, i) => {
    const p = `${path}.${i}`;
    return `<div class="list-card"><div class="list-card-head"><span class="idx">#${i + 1}</span>${selectHtml(`${p}.stat`, e.stat ?? '', statOptions(), bind(`${p}.stat`, 'str', {}))}<span class="lc-actions"><button type="button" class="btn icon danger" data-act="list-del" data-path="${esc(path)}" data-idx="${i}">×</button></span></div><div class="form-grid" style="grid-template-columns:repeat(3,minmax(0,1fr))">${[['add_per_level', '每级加值'], ['mul_per_level', '每级倍率'], ['set', '设为'], ['min', '下限'], ['max', '上限'], ['cap', '封顶']].map(([k, l]) => `<div class="field"><span class="field-label">${l} <span class="k">${k}</span></span><input type="number" step="any" data-bind="${esc(p)}.${k}" data-kind="num" data-optional="1" value="${e[k] ?? ''}" placeholder="—"></div>`).join('')}</div></div>`;
  }).join('');
  return `<div class="subbox"><div class="sub-title">属性效果 <span class="dim">每级加值 / 倍率等，至少填一项</span><span class="spacer"></span><button type="button" class="btn sm" data-act="effect-add" data-path="${esc(path)}">+ 添加效果</button></div>${cards || '<div class="dim small">暂无效果</div>'}</div>`;
}

function renderPool(path, val) {
  const list = Array.isArray(val) ? val : [];
  const cards = list.map((e, i) => {
    const p = `${path}.${i}`;
    return `<div class="list-card"><div class="list-card-head"><span class="idx">#${i + 1}</span>${selectHtml(`${p}.type`, e.type ?? '', tableOptions('enemies'), bind(`${p}.type`, 'str', {}))}<span class="lc-actions"><button type="button" class="btn icon danger" data-act="list-del" data-path="${esc(path)}" data-idx="${i}">×</button></span></div><div class="form-grid" style="grid-template-columns:repeat(2,minmax(0,1fr))"><div class="field"><span class="field-label">解锁波次 <span class="k">unlock</span></span><input type="number" step="1" data-bind="${esc(p)}.unlock" data-kind="int" data-optional="1" value="${e.unlock ?? ''}" placeholder="1"></div><div class="field"><span class="field-label">权重 <span class="k">weight</span></span><input type="number" step="any" data-bind="${esc(p)}.weight" data-kind="num" data-optional="1" value="${e.weight ?? ''}" placeholder="1"></div></div></div>`;
  }).join('');
  return `<div class="subbox"><div class="sub-title">敌人波次池 <span class="dim">${list.length} 个敌种</span><span class="spacer"></span><button type="button" class="btn sm" data-act="pool-add" data-path="${esc(path)}">+ 添加敌种</button></div>${cards || '<div class="dim small">暂无敌种</div>'}</div>`;
}

function renderBosses(path, val) {
  const list = Array.isArray(val) ? val : [];
  const bossOpts = tableOptions('enemies').filter((o) => {
    const r = mergedRecords('enemies').find((x) => x.id === o.v);
    return r && r.record.boss === true && !list.includes(o.v);
  });
  return `<div class="subbox"><div class="sub-title">首领轮换表 <span class="dim">按顺序循环出场，仅可选 boss=true 的敌人</span></div><div class="chips">${list.map((id, i) => `<span class="chip-item">${esc(id)}<button type="button" data-act="boss-del" data-path="${esc(path)}" data-idx="${i}">×</button></span>`).join('') || '<span class="dim small">暂无首领</span>'}</div><div class="row" style="margin-top:7px">${bossOpts.length ? `<select data-act="boss-add" data-path="${esc(path)}"><option value="">+ 添加首领…</option>${bossOpts.map((o) => `<option value="${esc(o.v)}">${esc(o.l)}</option>`).join('')}</select>` : '<span class="dim small">没有更多可选首领</span>'}</div></div>`;
}

function renderBonus(path, val) {
  if (!isObj(val)) return `<div class="subbox"><div class="row"><span class="dim small">未设置每波清场奖励</span><span class="spacer"></span><button type="button" class="btn sm" data-act="bonus-add" data-path="${esc(path)}">设置 clear_bonus</button></div></div>`;
  return `<div class="subbox"><div class="sub-title">每波清场奖励 <span class="spacer"></span><button type="button" class="btn sm danger" data-act="obj-del" data-path="${esc(path)}">清除</button></div><div class="form-grid" style="grid-template-columns:repeat(3,minmax(0,1fr))"><div class="field"><span class="field-label">货币 <span class="k">currency</span></span>${selectHtml(`${path}.currency`, val.currency ?? '', currencyOptions(), bind(`${path}.currency`, 'str', {}))}</div><div class="field"><span class="field-label">基础 <span class="k">base</span></span><input type="number" step="any" data-bind="${esc(path)}.base" data-kind="num" data-optional="1" value="${val.base ?? ''}" placeholder="25"></div><div class="field"><span class="field-label">每波递增 <span class="k">per_wave</span></span><input type="number" step="any" data-bind="${esc(path)}.per_wave" data-kind="num" data-optional="1" value="${val.per_wave ?? ''}" placeholder="8"></div></div></div>`;
}

function renderScaling(path, val) {
  if (!isObj(val)) return `<div class="subbox"><div class="row"><span class="dim small">未设置波次成长系数</span><span class="spacer"></span><button type="button" class="btn sm" data-act="scaling-add" data-path="${esc(path)}">设置 scaling</button></div></div>`;
  return `<div class="subbox"><div class="sub-title">波次成长系数 <span class="dim">每波指数增长倍率</span><span class="spacer"></span><button type="button" class="btn sm danger" data-act="obj-del" data-path="${esc(path)}">清除</button></div><div class="form-grid" style="grid-template-columns:repeat(4,minmax(0,1fr))">${[['hp', '生命'], ['bounty', '赏金'], ['dmg', '伤害'], ['wall_dmg', '对墙伤害']].map(([k, l]) => `<div class="field"><span class="field-label">${l} <span class="k">${k}</span></span><input type="number" step="any" data-bind="${esc(path)}.${k}" data-kind="num" data-optional="1" value="${val[k] ?? ''}" placeholder="1.0"></div>`).join('')}</div></div>`;
}

function renderPair(path, val, f) {
  if (!isObj(val)) return `<div class="subbox"><div class="row"><span class="dim small">未设置</span><span class="spacer"></span><button type="button" class="btn sm" data-act="pair-add" data-path="${esc(path)}" data-kind="${esc(f.pairKind || '')}">设置</button></div></div>`;
  const cells = f.keys.map(([k, l, kind]) => {
    let ctrl;
    if (kind === 'selectStat') ctrl = selectHtml(`${path}.${k}`, val[k] ?? '', statOptions(), bind(`${path}.${k}`, 'str', {}));
    else ctrl = `<input type="number" step="any" data-bind="${esc(path)}.${k}" data-kind="num" data-optional="1" value="${val[k] ?? ''}" placeholder="—">`;
    return `<div class="field"><span class="field-label">${esc(l)} <span class="k">${esc(k)}</span></span>${ctrl}</div>`;
  }).join('');
  return `<div class="subbox"><div class="sub-title">${esc(f.pairTitle || '参数')} <span class="spacer"></span><button type="button" class="btn sm danger" data-act="obj-del" data-path="${esc(path)}">清除</button></div><div class="form-grid" style="grid-template-columns:repeat(${Math.max(2, f.keys.length)},minmax(0,1fr))">${cells}</div></div>`;
}

function renderAbility(path, val) {
  if (!isObj(val)) return `<div class="subbox"><div class="row"><span class="dim small">未设置绝技</span><span class="spacer"></span><button type="button" class="btn sm" data-act="ability-add" data-path="${esc(path)}">设置绝技</button></div></div>`;
  return `<div class="subbox"><div class="sub-title">绝技 <span class="dim">自动施放：冷却 + 动作列表</span></div><div class="form-grid" style="grid-template-columns:repeat(2,minmax(0,1fr))"><div class="field"><span class="field-label">冷却（秒） <span class="k">cooldown</span></span><input type="number" step="any" data-bind="${esc(path)}.cooldown" data-kind="num" value="${val.cooldown ?? 1}"></div><div class="field"><span class="field-label">命中要求 <span class="k">requires_hit</span></span><div class="check-line inline"><input type="checkbox" data-bind="${esc(path)}.requires_hit" data-kind="bool" ${val.requires_hit ? 'checked' : ''}><span>需命中敌人才进入冷却</span></div></div></div><div style="margin-top:8px">${renderActions(`${path}.actions`, val.actions)}</div></div>`;
}

function renderDeps(path, val, currentId) {
  const list = Array.isArray(val) ? val : [];
  const all = (state.overview ? state.overview.mods : []).map((m) => m.id).filter((id) => id !== currentId && !list.includes(id));
  return `<div class="subbox"><div class="sub-title">依赖模组 <span class="dim">被依赖的模组需同时启用，否则本模组会被阻塞</span></div><div class="chips">${list.map((id) => `<span class="chip-item">${esc(id)}<button type="button" data-act="dep-del" data-path="${esc(path)}" data-id="${esc(id)}">×</button></span>`).join('') || '<span class="dim small">无依赖</span>'}</div><div class="row" style="margin-top:7px">${all.length ? `<select data-act="dep-add" data-path="${esc(path)}"><option value="">+ 添加依赖模组…</option>${all.map((id) => `<option value="${esc(id)}">${esc(id)}</option>`).join('')}</select>` : '<span class="dim small">没有其他可选模组</span>'}</div></div>`;
}

/* 通用对象表单（config.json / pack.json） */
function renderGeneric(path, obj, depth) {
  const rows = [];
  Object.keys(obj || {}).forEach((k) => {
    const p = path ? `${path}.${k}` : k;
    const v = obj[k];
    if (isObj(v)) {
      rows.push(`<div class="field wide"><div class="subbox"><div class="sub-title">${esc(k)} <span class="spacer"></span><button type="button" class="btn sm danger" data-act="gen-del" data-path="${esc(path)}" data-key="${esc(k)}">删除该组</button></div>${renderGeneric(p, v, depth + 1)}</div></div>`);
      return;
    }
    let ctrl;
    if (Array.isArray(v)) ctrl = `<textarea class="mono" rows="3" data-bind="${esc(p)}" data-kind="json" data-optional="1">${esc(JSON.stringify(v, null, 2))}</textarea>`;
    else if (typeof v === 'number') ctrl = `<input type="number" step="any" data-bind="${esc(p)}" data-kind="num" data-optional="1" value="${v}">`;
    else if (typeof v === 'boolean') ctrl = `<div class="check-line inline"><input type="checkbox" data-bind="${esc(p)}" data-kind="bool" data-rerender="1" ${v ? 'checked' : ''}><span>${v ? 'true' : 'false'}</span></div>`;
    else if (v === null) ctrl = `<input type="text" data-bind="${esc(p)}" data-kind="json" data-optional="1" value="null">`;
    else ctrl = `<input type="text" data-bind="${esc(p)}" data-kind="str" data-optional="1" value="${esc(v)}">`;
    rows.push(`<div class="field"><span class="field-label">${esc(k)} <button type="button" class="btn icon ghost" data-act="gen-del" data-path="${esc(path)}" data-key="${esc(k)}" title="删除字段">×</button></span>${ctrl}</div>`);
  });
  const addRow = `<div class="row" style="margin-top:8px"><input type="text" class="inp" style="max-width:170px" data-gen-key placeholder="新字段名"><input type="text" class="inp mono" style="max-width:220px" data-gen-val placeholder='值（JSON，如 1、"a"、true）'><button type="button" class="btn sm" data-act="gen-add" data-path="${esc(path)}">+ 添加字段</button></div>`;
  return `<div class="form-grid">${rows.join('') || '<div class="dim small">（空对象）</div>'}</div>${addRow}`;
}

/* 公告专用表单（placement / style 动态切换） */
function renderNoticeForm() {
  const form = state.editor.form;
  const placement = form.placement === 'title' ? 'title' : 'play';
  const style = form.style === 'banner' ? 'banner' : 'toast';
  const head = `<div class="form-grid"><div class="field"><span class="field-label">ID <span class="req">*</span></span><input type="text" data-bind="id" data-kind="str" value="${esc(form.id ?? '')}"></div><div class="field"><span class="field-label">显示位置 <span class="k">placement</span></span><select data-bind="placement" data-kind="str" data-rerender="1"><option value="title" ${placement === 'title' ? 'selected' : ''}>title · 标题界面公告板</option><option value="play" ${placement === 'play' ? 'selected' : ''}>play · 对局内提示</option></select></div>`;
  if (placement === 'title') {
    return head + `<div class="field"><span class="field-label">标题 <span class="req">*</span> <span class="k">title</span></span><input type="text" data-bind="title" data-kind="str" value="${esc(form.title ?? '')}"></div><div class="field"><span class="field-label">正文 <span class="req">*</span> <span class="k">body</span></span><textarea data-bind="body" data-kind="str">${esc(form.body ?? '')}</textarea></div><div class="form-grid"><div class="field"><span class="field-label">排序权重 <span class="k">priority</span></span><input type="number" step="1" data-bind="priority" data-kind="int" data-optional="1" value="${form.priority ?? ''}" placeholder="越大越靠前"></div><div class="field"><span class="field-label">颜色 <span class="k">color</span></span><div class="color-row"><input type="text" data-bind="color" data-kind="str" value="${esc(form.color ?? '')}" placeholder="#f0cf7a"><input type="color" data-colorpick="color" value="${colorHex(form.color)}"></div></div></div></div>`;
  }
  const soundFields = `<div class="form-grid"><div class="field"><span class="field-label">提示音效 <span class="k">sound</span></span>${selectHtml('sound', form.sound ?? '', [{ v: '', l: '（无）' }, ...refList('audio').map((a) => ({ v: a, l: a }))], bind('sound', 'str', { opt: true }))}</div><div class="field"><span class="field-label">音效音量 dB <span class="k">volume_db</span></span><input type="number" step="any" data-bind="volume_db" data-kind="num" data-optional="1" value="${form.volume_db ?? ''}" placeholder="-6"></div></div>`;
  if (style === 'banner') {
    return head + `<div class="field"><span class="field-label">样式 <span class="k">style</span></span><select data-bind="style" data-kind="str" data-rerender="1"><option value="toast" ${style === 'toast' ? 'selected' : ''}>toast · 顶部飘字</option><option value="banner" ${style === 'banner' ? 'selected' : ''}>banner · 居中大横幅</option></select></div><div class="form-grid"><div class="field"><span class="field-label">主标题 <span class="k">title</span></span><input type="text" data-bind="title" data-kind="str" value="${esc(form.title ?? '')}"></div><div class="field"><span class="field-label">副标题 <span class="k">sub</span></span><input type="text" data-bind="sub" data-kind="str" value="${esc(form.sub ?? '')}"></div><div class="field"><span class="field-label">颜色 <span class="k">color</span></span><div class="color-row"><input type="text" data-bind="color" data-kind="str" value="${esc(form.color ?? '')}" placeholder="#f0cf7a"><input type="color" data-colorpick="color" value="${colorHex(form.color)}"></div></div><div class="field"><span class="field-label">时长（秒） <span class="k">life</span></span><input type="number" step="any" data-bind="life" data-kind="num" data-optional="1" value="${form.life ?? ''}" placeholder="2.0"></div></div>${soundFields}</div>`;
  }
  return head + `<div class="field"><span class="field-label">样式 <span class="k">style</span></span><select data-bind="style" data-kind="str" data-rerender="1"><option value="toast" ${style === 'toast' ? 'selected' : ''}>toast · 顶部飘字</option><option value="banner" ${style === 'banner' ? 'selected' : ''}>banner · 居中大横幅</option></select></div><div class="field"><span class="field-label">文本 <span class="req">*</span> <span class="k">text</span></span><textarea data-bind="text" data-kind="str">${esc(form.text ?? '')}</textarea></div><div class="form-grid"><div class="field"><span class="field-label">颜色 <span class="k">color</span></span><div class="color-row"><input type="text" data-bind="color" data-kind="str" value="${esc(form.color ?? '')}" placeholder="#f2e6cf"><input type="color" data-colorpick="color" value="${colorHex(form.color)}"></div></div><div class="field"><span class="field-label">时长（秒） <span class="k">duration</span></span><input type="number" step="any" data-bind="duration" data-kind="num" data-optional="1" value="${form.duration ?? ''}" placeholder="2.2"></div></div>${soundFields}</div>`;
}

/* 视觉（visuals）专用表单：kind 切换显示帧尺寸 / 动画表 / 图集帧表 */
function renderVisualForm() {
  const form = state.editor.form;
  const kind = ['single', 'sheet', 'atlas'].includes(form.kind) ? form.kind : 'single';
  const head = `<div class="form-grid"><div class="field"><span class="field-label">ID <span class="req">*</span> <span class="k">id</span></span><input type="text" data-bind="id" data-kind="str" value="${esc(form.id ?? '')}" placeholder="与 heroes / enemies 的 visual 字段一致"></div><div class="field"><span class="field-label">类型 <span class="k">kind</span></span><select data-bind="kind" data-kind="str" data-rerender="1"><option value="single" ${kind === 'single' ? 'selected' : ''}>single · 单张静态图</option><option value="sheet" ${kind === 'sheet' ? 'selected' : ''}>sheet · 网格序列帧</option><option value="atlas" ${kind === 'atlas' ? 'selected' : ''}>atlas · 图集帧表</option></select></div><div class="field wide"><span class="field-label">贴图路径 <span class="req">*</span> <span class="k">texture</span></span><input type="text" data-bind="texture" data-kind="str" value="${esc(form.texture ?? '')}" placeholder="res://assets/sprites/xxx.png 或 res://mods/&lt;id&gt;/sprites/xxx.png"></div><div class="field"><span class="field-label">过滤方式 <span class="k">filter</span></span><select data-bind="filter" data-kind="str"><option value="linear" ${(form.filter ?? 'linear') === 'linear' ? 'selected' : ''}>linear · 平滑（手绘 / 高清）</option><option value="nearest" ${form.filter === 'nearest' ? 'selected' : ''}>nearest · 最近邻（像素画）</option></select></div><div class="field"><span class="field-label">缩放 <span class="k">scale</span></span><input type="number" step="any" data-bind="scale" data-kind="num" data-optional="1" value="${form.scale ?? ''}" placeholder="1 或 [x, y] 用 JSON 编辑"></div><div class="field"><span class="field-label">锚点 [x, y] <span class="k">anchor</span></span>${renderVec2('anchor', form.anchor)}</div><div class="field"><span class="field-label">像素偏移 [x, y] <span class="k">offset</span></span>${renderVec2('offset', form.offset)}</div></div>`;
  const jsonField = (key, label, hint, ph) => `<div class="field wide"><span class="field-label">${esc(label)} <span class="k">${key}</span></span><textarea class="mono" rows="6" data-bind="${key}" data-kind="json" data-optional="1" placeholder="${esc(ph)}">${form[key] === undefined ? '' : esc(JSON.stringify(form[key], null, 2))}</textarea><span class="hint">${esc(hint)}</span></div>`;
  let body = '';
  if (kind === 'sheet') {
    body = `<div style="margin-top:10px">${renderField({ k: 'frame', l: '单帧尺寸 {w, h}', t: 'pair', keys: [['w', '宽 w', 'num'], ['h', '高 h', 'num']], pairTitle: '单帧尺寸 {w, h}', pairKind: 'frame' }, '')}</div>${jsonField('anim', '动画表 anim', '每项 {row: 行号(从0起), frames: 帧数, fps: 帧率}；动画名支持 idle / walk / attack / down（缺失时自动回退）', '{\n  "idle": {"row": 0, "frames": 2, "fps": 4},\n  "attack": {"row": 1, "frames": 2, "fps": 8}\n}')}`;
  } else if (kind === 'atlas') {
    body = `${jsonField('frames', '帧区域表 frames', '支持三种写法：{帧名: {x,y,w,h}}、TexturePacker JSON Hash 的 frames（含 frame 子对象）、Aseprite 导出的 frames 数组（filename + frame）', '{\n  "idle_0": {"x": 0, "y": 0, "w": 32, "h": 44}\n}')}${jsonField('anim', '动画表 anim', '每项 {frames: [帧名…], fps}（也可直接写帧名数组，fps 默认 8）', '{\n  "idle": {"frames": ["idle_0", "idle_1"], "fps": 4}\n}')}`;
  } else {
    body = '<div class="dim small" style="margin-top:10px">单张静态图：无需帧配置，始终绘制整张贴图。锚点默认 [0.5, 1.0]（贴图底边中点 = 角色脚底），可按素材留白调整 anchor / offset / scale。</div>';
  }
  return head + body + '</div>';
}

/* =====================================================================
 * 新建模板与摘要
 * ===================================================================== */
function scopeArray(file) {
  const ed = state.editor;
  if (!ed) return null;
  if (ed.scope === 'base') return state.content && state.content.files ? state.content.files[file] : null;
  return state.modDetail && state.modDetail.files ? state.modDetail.files[file] : null;
}
function uniqueId(table, base) {
  const ids = new Set();
  (scopeArray(table) || []).forEach((r) => { if (r && r.id) ids.add(String(r.id)); });
  if (state.editor && state.editor.scope === 'mod') mergedRecords(table).forEach((r) => ids.add(String(r.id)));
  if (!ids.has(base)) return base;
  let i = 2;
  while (ids.has(base + '_' + i)) i++;
  return base + '_' + i;
}
function newRecordTemplate(table) {
  const cur = (currencyOptions()[0] || { v: 'gold' }).v;
  const stat = (refList('stats')[0]) || 'archer_damage';
  const enemy = (tableOptions('enemies')[0] || { v: 'huangjin' }).v;
  const notice = (tableOptions('notices')[0] || { v: '' }).v;
  const bossEnemy = (mergedRecords('enemies').find((r) => r.record.boss === true) || { id: enemy }).id;
  switch (table) {
    case 'currencies':
      return { id: uniqueId(table, 'new_currency'), name: '新货币', glyph: '币', color: '#f0cf7a', start: 0, cap: 0, primary: false };
    case 'upgrades':
      return { id: uniqueId(table, 'new_upgrade'), name: '新强化', glyph: '强', short: '', base_cost: { [cur]: 50 }, growth: 1.15, accent: '#e0b04a', unlock: { wave: 1 }, effects: [{ stat: stat, add_per_level: 1 }] };
    case 'heroes':
      return { id: uniqueId(table, 'new_hero'), name: '新武将', title: '', glyph: '将', visual: 'new_hero', accent: '#e0b04a', desc: '', recruit_cost: { [cur]: 200 }, upgrade_base: { [cur]: 100 }, upgrade_growth: 1.18, max_level: 0, unlock: { wave: 1 }, ability: { cooldown: 3.0, requires_hit: true, actions: [{ op: 'damage_area', center: 'hero_front', radius: 150, damage: { base: 40, per_level: 10 } }] } };
    case 'enemies':
      return { id: uniqueId(table, 'new_enemy'), name: '新敌人', visual: 'new_enemy', hp: 60.0, speed: 40.0, armor: 0.0, bounty: 8, dmg: 10.0, atk_interval: 1.1, wall_dmg: 12.0, spacing: 0.6, radius: 20.0, scale: 1.0, turban: '#d7a63a', cloth: '#6f5a45', accent: '#b8452f' };
    case 'skills':
      return { id: uniqueId(table, 'new_skill'), name: '新计策', key: 'T', alt_key: '', cooldown: 20.0, unlock: { wave: 1 }, accent: '#f07a3c', desc: '', actions: [{ op: 'damage_all', damage: { base: 60, per_wave: 30 }, pierce: 0.3, source: 'skill' }] };
    case 'notices':
      return { id: uniqueId(table, 'new_notice'), placement: 'play', style: 'toast', text: '新的提示', color: '#f2e6cf', duration: 2.2 };
    case 'events':
      return { id: uniqueId(table, 'new_event'), trigger: 'wave_start', once: true, conditions: [{ type: 'wave', eq: 2 }], actions: [{ op: 'show_notice', id: notice }] };
    case 'visuals':
      return { id: uniqueId(table, 'new_visual'), kind: 'single', texture: 'res://assets/sprites/example.png', filter: 'linear', anchor: [0.5, 1.0], scale: 1.0 };
    case 'levels':
      return { id: uniqueStageId(state.editor.form, 'new_stage'), name: '新关卡', desc: '', order: ((state.editor.form.stages || []).length + 1) };
  }
  return { id: uniqueId(table, 'new_item') };
}
function uniqueStageId(levels, base) {
  const ids = new Set((levels.stages || []).map((s) => s && s.id));
  if (!ids.has(base)) return base;
  let i = 2;
  while (ids.has(base + '_' + i)) i++;
  return base + '_' + i;
}
function normalizeLevels(lv) {
  if (!isObj(lv)) lv = { stages: [] };
  if (!isObj(lv.defaults)) lv.defaults = {};
  if (!Array.isArray(lv.stages)) lv.stages = [];
  return lv;
}
function recordSummary(table, r) {
  if (!r) return '';
  switch (table) {
    case 'currencies': return `${r.name || ''} · 初始 ${r.start ?? 0}${r.primary ? ' · 主货币' : ''}`;
    case 'upgrades': return `${r.name || ''}${r.short ? ' · ' + r.short : ''}`;
    case 'heroes': return `${r.name || ''}${r.title ? ' · ' + r.title : ''}`;
    case 'enemies': return `${r.name || ''} · HP ${r.hp ?? '?'} · 赏金 ${r.bounty ?? '?'}${r.boss ? ' · 首领' : ''}`;
    case 'skills': return `${r.name || ''} · 冷却 ${r.cooldown ?? '?'}s`;
    case 'notices': return r.placement === 'title' ? `标题公告 · ${r.title || ''}` : `对局提示 · ${r.text || r.title || ''}`;
    case 'events': return `${r.trigger || '?'} · ${(Array.isArray(r.actions) ? r.actions.length : 0)} 个动作`;
    case 'visuals': return `${r.kind || 'single'} · ${r.texture || '（未设置贴图）'}`;
  }
  return r.name || r.id || '';
}

/* =====================================================================
 * 渲染：侧边栏 / 顶栏 / 校验条
 * ===================================================================== */
function render() {
  renderNav();
  renderTopbar();
  renderValidationBar();
  renderMain();
  renderSideFoot();
}

function renderNav() {
  const ov = state.overview;
  const ed = state.editor;
  const counts = ov ? ov.base_counts : {};
  const mods = ov ? ov.mods : [];
  const enabledCount = mods.filter((m) => m.enabled).length;
  const activeBase = (file) => state.view === 'editor' && ed && ed.scope === 'base' && (ed.file === file || (file === 'config' && ed.file === 'pack'));
  const activeMods = state.view === 'mods' || (state.view === 'editor' && ed && ed.scope === 'mod');
  const navItem = (label, icon, active, act, arg, right) => `<button class="nav-item${active ? ' active' : ''}" data-act="${act}" ${arg ? `data-arg="${esc(arg)}"` : ''}><span class="ni-icon">${icon}</span><span>${label}</span>${right || ''}</button>`;
  const tableItems = TABLE_FILES.map((t) => navItem(TABLE_META[t].title, TABLE_META[t].icon, activeBase(t), 'nav-table', t, `<span class="ni-count">${counts[t] ?? 0}</span>`));
  const dotCls = mods.some((m) => m.blocked || (m.errors && m.errors.length)) ? 'err' : (enabledCount > 0 ? '' : 'off');
  const html = [
    `<div class="nav-group"><div class="nav-group-title">总览</div>`,
    navItem('概览', '览', state.view === 'overview', 'nav-overview'),
    navItem('校验中心', '验', state.view === 'validate', 'nav-validate', '', ov && ov.validation && ov.validation.errors.length ? `<span class="ni-count" style="color:#ff8a6a">${ov.validation.errors.length}</span>` : ''),
    `</div>`,
    `<div class="nav-group"><div class="nav-group-title">基础内容</div>`,
    ...tableItems,
    navItem('关卡', '关', activeBase('levels'), 'nav-levels', '', `<span class="ni-count">${(ov && ov.validation && ov.validation.counts && ov.validation.counts.stages) || 0}</span>`),
    navItem('配置 / 内容包', '配', activeBase('config'), 'nav-config'),
    `</div>`,
    `<div class="nav-group"><div class="nav-group-title">模组</div>`,
    navItem('模组管理', '模', activeMods, 'nav-mods', '', `<span class="ni-dot ${dotCls}"></span><span class="ni-count">${enabledCount}/${mods.length}</span>`),
    `</div>`,
    `<div class="nav-group"><div class="nav-group-title">工具</div>`,
    navItem('合并预览', '合', state.view === 'merged', 'nav-merged'),
    navItem('字段参考', '参', state.view === 'reference', 'nav-reference'),
    `</div>`,
  ].join('');
  $('#nav').innerHTML = html;
}

function renderSideFoot() {
  const ov = state.overview;
  if (!ov) { $('#side-foot').innerHTML = ''; return; }
  $('#side-foot').innerHTML = `<b>项目</b> ${esc(ov.root)}<br><b>Godot</b> ${ov.godot && ov.godot.found ? '已找到' : '未找到'}`;
}

function renderTopbar() {
  const ov = state.overview;
  if (!ov) { $('#topbar').innerHTML = ''; return; }
  let title = '概览';
  let sub = ov.root;
  if (state.view === 'validate') title = '校验中心';
  else if (state.view === 'merged') title = '合并预览';
  else if (state.view === 'reference') title = '字段参考';
  else if (state.view === 'mods') { title = '模组管理'; sub = `内置：${ov.builtin_mods_dir} · 用户：${ov.user_mods_dir}`; }
  else if (state.view === 'editor' && state.editor) {
    const ed = state.editor;
    if (ed.scope === 'base') {
      if (TABLE_FILES.includes(ed.file)) title = TABLE_META[ed.file].title;
      else if (ed.file === 'levels') title = '关卡（levels.json）';
      else if (ed.file === 'config') title = '全局配置（config.json）';
      else if (ed.file === 'pack') title = '内容包信息（pack.json）';
      sub = '基础内容包 · content/' + ed.file + '.json';
    } else {
      const man = state.modDetail ? state.modDetail.manifest : {};
      title = '模组：' + (man.name || ed.modId);
      sub = (ed.source === 'builtin' ? '内置模组 · ' : '用户模组 · ') + (state.modDetail ? state.modDetail.dir : '');
    }
  }
  const val = ov.validation || { errors: [], warnings: [] };
  const errN = val.errors ? val.errors.length : 0;
  const warnN = val.warnings ? val.warnings.length : 0;
  const godotOk = ov.godot && ov.godot.found;
  $('#topbar').innerHTML = `<div class="tb-left"><div class="tb-title">${esc(title)}</div><div class="tb-sub" title="${esc(sub)}">${esc(sub)}</div></div><div class="tb-right"><span class="chip ${godotOk ? 'ok' : 'warn'}" title="${esc(ov.godot && ov.godot.path ? ov.godot.path : '未找到 Godot（可设置环境变量 GODOT_BIN）')}">Godot ${godotOk ? '就绪' : '未找到'}</span>${errN ? `<span class="chip err clickable" data-act="nav-validate">错误 <b>${errN}</b></span>` : '<span class="chip ok">校验通过</span>'}${warnN ? `<span class="chip warn clickable" data-act="nav-validate">警告 <b>${warnN}</b></span>` : ''}<button class="btn sm" data-act="refresh-all" title="重新从磁盘读取全部内容">↻ 刷新数据</button><button class="btn sm primary" data-act="run-godot" ${state.godotRunning ? 'disabled' : ''}>${state.godotRunning ? '<span class="spinner"></span> Godot 校验中…' : '▶ Godot 实测校验'}</button></div>`;
}

function renderValidationBar() {
  const bar = $('#validation-bar');
  const ov = state.overview;
  if (!ov) { bar.innerHTML = ''; return; }
  const val = ov.validation || { errors: [], warnings: [] };
  const errs = val.errors || [];
  const warns = val.warnings || [];
  bar.className = errs.length ? 'has-err' : (warns.length ? 'has-warn' : '');
  let text;
  if (errs.length) text = `✖ 校验未通过：${errs.length} 个错误 — ${errs[0]}${errs.length > 1 ? ' …' : ''}`;
  else if (warns.length) text = `▲ ${warns.length} 个警告 — ${warns[0]}`;
  else {
    const c = val.counts || {};
    const total = (c.currencies || 0) + (c.upgrades || 0) + (c.heroes || 0) + (c.enemies || 0) + (c.skills || 0) + (c.notices || 0) + (c.events || 0) + (c.stages || 0);
    text = `✔ 内容校验通过 · 当前生效 ${val.packs ? val.packs.length : 1} 个内容包，共 ${total} 条记录`;
  }
  bar.innerHTML = `<span class="vb-text">${esc(text)}</span><span class="vb-right">点击查看校验中心 →</span>`;
}

function renderMain() {
  const main = $('#main');
  const ed = state.editor;
  const key = state.view + '|' + (ed ? `${ed.scope}:${ed.file}:${ed.selectedId || ''}:${ed.isNew ? 'new' : ''}` : '');
  const sameKey = state._renderKey === key;
  const scroll = sameKey ? main.scrollTop : 0;
  state._renderKey = key;
  let html = '';
  if (!state.overview) html = '<div class="empty">加载中…</div>';
  else if (state.view === 'overview') html = renderOverview();
  else if (state.view === 'validate') html = renderValidate();
  else if (state.view === 'merged') html = renderMerged();
  else if (state.view === 'reference') html = renderReference();
  else if (state.view === 'mods') html = renderMods();
  else if (state.view === 'editor') html = renderEditor();
  main.innerHTML = html;
  main.scrollTop = scroll;
}
function rerenderEditor() {
  renderTopbar();
  renderValidationBar();
  renderMain();
  renderSideFoot();
}

/* =====================================================================
 * 概览
 * ===================================================================== */
function renderOverview() {
  const ov = state.overview;
  const merged = state.merged;
  const counts = ov.base_counts || {};
  const stageCount = state.content && state.content.files && state.content.files.levels && Array.isArray(state.content.files.levels.stages) ? state.content.files.levels.stages.length : 0;
  const statCards = TABLE_FILES.map((t) => `<div class="stat" data-act="nav-table" data-arg="${t}"><div class="stat-num">${counts[t] ?? 0}</div><div class="stat-label">${TABLE_META[t].icon} · ${TABLE_META[t].title}</div><div class="stat-extra">content/${t}.json</div></div>`).join('') + `<div class="stat" data-act="nav-levels"><div class="stat-num">${stageCount}</div><div class="stat-label">关 · 关卡</div><div class="stat-extra">content/levels.json</div></div>`;
  const val = ov.validation || { errors: [], warnings: [], packs: [], reports: [] };
  const mods = ov.mods || [];
  const modRows = mods.length ? mods.map((m) => `<div class="list-item" data-act="open-mod" data-source="${esc(m.source)}" data-id="${esc(m.id)}"><div class="li-top"><span class="li-id">${esc(m.id)}</span><span class="muted">${esc(m.manifest.name || '')}</span><span class="li-tags">${m.blocked ? '<span class="badge err">阻塞</span>' : (m.enabled ? '<span class="badge ok">已启用</span>' : '<span class="badge off">已停用</span>')}<span class="badge ${m.source === 'builtin' ? 'base' : 'mod'}">${m.source === 'builtin' ? '内置' : '用户'}</span></span></div><div class="li-sum">${esc(m.manifest.description || '（无描述）')}</div></div>`).join('') : '<div class="empty">还没有模组，去「模组管理」新建一个吧</div>';
  const issues = [];
  (val.errors || []).slice(0, 6).forEach((e) => issues.push(`<div class="vitem err"><span class="vi-icon">✖</span><span>${esc(e)}</span></div>`));
  (val.warnings || []).slice(0, 4).forEach((w) => issues.push(`<div class="vitem warn"><span class="vi-icon">▲</span><span>${esc(w)}</span></div>`));
  if (!issues.length) issues.push('<div class="vitem" style="color:var(--green);border:1px solid rgba(127,191,122,.3);background:rgba(127,191,122,.06)"><span class="vi-icon">✔</span><span>当前所有基础内容与已启用模组均通过校验。</span></div>');
  const activePacks = (merged && merged.packs) || [];
  return `<h2 class="page-title">内容总览</h2><p class="page-desc">基础内容包与模组的一站式管理：增删查改、合并预览、校验与字段参考。所有修改直接写入磁盘，刷新即生效。</p><div class="grid-4" style="margin-bottom:14px">${statCards}</div><div class="grid-2"><div class="card"><div class="card-title">基础内容包 <span class="sub">content/pack.json</span></div><div class="row" style="margin-bottom:8px"><span class="badge base">${esc(ov.base_pack.id || 'base')}</span><b style="color:var(--gold2)">${esc(ov.base_pack.name || '')}</b><span class="muted">v${esc(ov.base_pack.version || '?')}</span></div><div class="muted" style="margin-bottom:10px">${esc(ov.base_pack.description || '')}</div><div class="path-line">项目目录：${esc(ov.root)}</div><div class="path-line">基础内容：${esc(ov.content_dir)}</div><div class="path-line">内置模组：${esc(ov.builtin_mods_dir)}</div><div class="path-line">用户模组：${esc(ov.user_mods_dir)}</div><div class="path-line">启用记录：${esc(ov.mods_state_path)}</div><div class="row" style="margin-top:10px"><button class="btn sm" data-act="nav-config">编辑配置</button><button class="btn sm" data-act="nav-levels">编辑关卡</button><button class="btn sm" data-act="nav-merged">查看合并结果</button></div></div><div class="card"><div class="card-title">模组 <span class="sub">${mods.filter((m) => m.enabled).length} 个已启用 / 共 ${mods.length} 个</span><span class="spacer"></span><button class="btn sm primary" data-act="nav-mods">管理模组</button></div><div class="list">${modRows}</div></div></div><div class="grid-2"><div class="card"><div class="card-title">校验与提示 <span class="sub">Python 即时校验（与 Godot ContentDB 规则一致）</span><span class="spacer"></span><button class="btn sm" data-act="nav-validate">校验中心</button></div><div class="vlist">${issues.join('')}</div></div><div class="card"><div class="card-title">当前生效的内容包顺序 <span class="sub">按优先级与依赖拓扑排序</span></div>${activePacks.length ? activePacks.map((p, i) => `<div class="row" style="padding:5px 0;border-bottom:1px solid var(--line)"><span class="dim mono">${i + 1}</span>${p.kind === 'base' ? '<span class="badge base">基础</span>' : '<span class="badge mod">模组</span>'}<b>${esc(p.name || p.id)}</b><span class="dim mono small">${esc(p.id)}</span><span class="spacer"></span><span class="dim small">v${esc(p.version || '?')}</span></div>`).join('') : '<div class="dim">暂无'}</div></div></div>`;
}

/* =====================================================================
 * 内容表编辑器
 * ===================================================================== */
function selectRecordIntoEditor(rec) {
  const ed = state.editor;
  ed.form = clone(rec);
  ed.originalId = rec.id;
  ed.selectedId = rec.id;
  ed.isNew = false;
  ed.dirty = false;
  ed.jsonDirty = false;
  ed.jsonError = '';
}

function renderEditor() {
  const ed = state.editor;
  if (!ed) return '<div class="empty">请选择左侧菜单开始编辑</div>';
  if (ed.scope === 'base') {
    if (TABLE_FILES.includes(ed.file)) return renderTableEditor();
    if (ed.file === 'levels') return renderLevelsEditor();
    if (ed.file === 'config' || ed.file === 'pack') return renderConfigEditor(false);
    return '';
  }
  const man = state.modDetail ? state.modDetail.manifest : {};
  const tabs = renderModTabs();
  let inner = '';
  if (ed.file === 'manifest') inner = renderManifestEditor();
  else if (TABLE_FILES.includes(ed.file)) inner = renderTableEditor();
  else if (ed.file === 'levels') inner = renderLevelsEditor();
  else if (ed.file === 'config') inner = renderConfigEditor(true);
  return `<div class="editor-head"><div class="eh-title">模组：${esc(man.name || ed.modId)} <span class="mono dim">${esc(ed.modId)}</span><span class="badge ${ed.source === 'builtin' ? 'base' : 'mod'}">${ed.source === 'builtin' ? '内置 mods/' : '用户 user://mods'}</span></div><div class="eh-actions"><button class="btn sm" data-act="nav-mods">← 返回模组列表</button></div></div>${tabs}${inner}`;
}

function renderModTabs() {
  const ed = state.editor;
  const d = state.modDetail;
  const files = d ? d.files || {} : {};
  const defs = [{ file: 'manifest', label: '基础信息' }];
  TABLE_FILES.forEach((t) => defs.push({ file: t, label: TABLE_META[t].title, count: Array.isArray(files[t]) ? files[t].length : 0 }));
  defs.push({ file: 'levels', label: '关卡', count: files.levels && Array.isArray(files.levels.stages) ? files.levels.stages.length : 0 });
  defs.push({ file: 'config', label: '配置', count: files.config ? 1 : 0 });
  const tabs = defs.map((t) => `<button class="tab${ed.file === t.file ? ' active' : ''}" data-act="mod-tab" data-file="${t.file}">${esc(t.label)}${t.count ? ` <span class="cnt">${t.count}</span>` : ''}${t.file !== 'manifest' && t.file !== 'config' && !t.count ? '' : ''}</button>`).join('');
  let delBtn = '';
  if (ed.file !== 'manifest') {
    const has = TABLE_FILES.includes(ed.file) ? (files[ed.file] || []).length > 0 : (ed.file === 'levels' ? !!files.levels : !!files.config);
    if (has) delBtn = `<button class="btn sm danger" style="margin-left:auto" data-act="delete-mod-file" title="删除模组中的该内容文件">删除该文件</button>`;
  }
  return `<div class="tabs">${tabs}${delBtn}</div>`;
}

function renderTableEditor() {
  const ed = state.editor;
  const table = ed.file;
  const meta = TABLE_META[table];
  const scope = ed.scope;
  const records = scopeArray(table) || [];
  const baseArr = (state.content.files[table] || []);
  const kinds = scope === 'mod' && state.modDetail ? (state.modDetail.kinds[table] || {}) : {};
  const mergedOwners = {};
  if (scope === 'base' && state.merged) mergedRecords(table).forEach((r) => { mergedOwners[r.id] = r.pack; });
  const q = (state.search || '').trim().toLowerCase();
  const filtered = records.filter((r) => !q || String(r.id).toLowerCase().includes(q) || String(r.name || r.title || r.text || '').toLowerCase().includes(q));

  const listHtml = filtered.length ? filtered.map((r) => {
    const tags = [];
    if (scope === 'mod') tags.push(kindBadge(kinds[r.id]));
    else {
      const owner = mergedOwners[r.id];
      if (owner && owner !== basePackId()) tags.push('<span class="badge patch" title="被模组覆盖">被覆盖</span>');
      else if (!owner && r.remove !== true) tags.push('<span class="badge remove" title="合并后不存在">未生效</span>');
    }
    if (r.remove === true) tags.push('<span class="badge remove">remove</span>');
    return `<div class="list-item${ed.selectedId === r.id ? ' active' : ''}" data-act="rec-open" data-id="${esc(r.id)}"><div class="li-top"><span class="li-id">${esc(r.id)}</span><span class="li-tags">${tags.join('')}</span></div><div class="li-sum">${esc(recordSummary(table, r))}</div></div>`;
  }).join('') : `<div class="empty">${q ? '没有匹配的条目' : (scope === 'mod' ? '该模组在此表中暂无记录' : '暂无记录')}</div>`;

  let modTools = '';
  if (scope === 'mod') {
    const baseNotInMod = baseArr.filter((b) => !records.some((r) => r.id === b.id));
    if (baseNotInMod.length) {
      modTools = `<div class="row" style="margin-bottom:8px;gap:6px"><select data-act="rec-add-patch" title="复制一条基础记录到模组中进行覆盖"><option value="">+ 覆盖基础条目…</option>${baseNotInMod.map((b) => `<option value="${esc(b.id)}">${esc(b.id)} · ${esc(recordSummary(table, b))}</option>`).join('')}</select><select data-act="rec-add-remove" title="在模组中标记删除一条基础记录"><option value="">+ 删除基础条目…</option>${baseNotInMod.map((b) => `<option value="${esc(b.id)}">${esc(b.id)} · ${esc(recordSummary(table, b))}</option>`).join('')}</select></div>`;
    }
  }

  let editorHtml;
  if (!ed.form) {
    editorHtml = `<div class="empty" style="padding:50px 20px"><b>${meta.title}</b> 编辑器<br><br>从左侧选择一个条目，或点击「+ 新建」${scope === 'mod' ? '；也可以用上方下拉框覆盖 / 删除基础条目' : ''}。</div>`;
  } else {
    const form = ed.form;
    const idBadge = scope === 'mod' ? kindBadge(kinds[form.id]) : '';
    const fieldsHtml = table === 'notices' ? renderNoticeForm() : (table === 'visuals' ? renderVisualForm() : renderFields(SCHEMAS[table].fields, ''));
    editorHtml = `<div class="editor-head"><div class="eh-title">${esc(form.name || form.title || form.text || form.id || '新建条目')} <span class="mono dim">${esc(form.id || '')}</span>${idBadge}${ed.isNew ? '<span class="badge new">新建未保存</span>' : ''}${form.remove === true ? '<span class="badge remove">删除标记 remove:true</span>' : ''}</div><div class="eh-actions">${scope === 'mod' && !ed.isNew && form.remove !== true ? '<button class="btn sm" data-act="rec-mark-remove" title="把该记录改为 {id, remove:true}，合并时删除基础条目">转为删除标记</button>' : ''}</div></div><div class="editor-cols"><div class="panel"><div class="panel-title">结构化编辑 <span class="sub">${esc(SCHEMAS[table].desc || '')}</span></div>${fieldsHtml}</div>${jsonPanelHtml()}</div>${saveBarHtml()}`;
  }

  return `<div class="editor-layout"><div class="list-panel"><div class="toolbar"><input class="search-input" data-search placeholder="搜索 id / 名称…" value="${esc(state.search)}"><button class="btn primary sm" data-act="rec-new">+ 新建</button></div>${modTools}<div class="list" id="record-list">${listHtml}</div><div class="dim small" style="padding:6px 4px 0">共 ${records.length} 条${q ? `，匹配 ${filtered.length} 条` : ''}</div></div><div class="editor-panel">${editorHtml}</div></div>`;
}

function refreshRecordList() {
  const ed = state.editor;
  if (!ed || state.view !== 'editor' || !TABLE_FILES.includes(ed.file)) return;
  const table = ed.file;
  const records = scopeArray(table) || [];
  const kinds = ed.scope === 'mod' && state.modDetail ? (state.modDetail.kinds[table] || {}) : {};
  const mergedOwners = {};
  if (ed.scope === 'base' && state.merged) mergedRecords(table).forEach((r) => { mergedOwners[r.id] = r.pack; });
  const q = (state.search || '').trim().toLowerCase();
  const filtered = records.filter((r) => !q || String(r.id).toLowerCase().includes(q) || String(r.name || r.title || r.text || '').toLowerCase().includes(q));
  const el = $('#record-list');
  if (!el) return;
  el.innerHTML = filtered.length ? filtered.map((r) => {
    const tags = [];
    if (ed.scope === 'mod') tags.push(kindBadge(kinds[r.id]));
    else {
      const owner = mergedOwners[r.id];
      if (owner && owner !== basePackId()) tags.push('<span class="badge patch" title="被模组覆盖">被覆盖</span>');
      else if (!owner && r.remove !== true) tags.push('<span class="badge remove" title="合并后不存在">未生效</span>');
    }
    if (r.remove === true) tags.push('<span class="badge remove">remove</span>');
    return `<div class="list-item${ed.selectedId === r.id ? ' active' : ''}" data-act="rec-open" data-id="${esc(r.id)}"><div class="li-top"><span class="li-id">${esc(r.id)}</span><span class="li-tags">${tags.join('')}</span></div><div class="li-sum">${esc(recordSummary(table, r))}</div></div>`;
  }).join('') : `<div class="empty">${q ? '没有匹配的条目' : '暂无记录'}</div>`;
}

/* ---------------- JSON 面板 & 保存条 ---------------- */
function jsonPanelHtml() {
  const ed = state.editor;
  if (!ed.form) return '';
  return `<div class="panel json-box"><div class="panel-title"><span class="pt-main">完整 JSON</span><span class="sub">可直接编辑后点「应用 JSON」；保存时会自动应用未应用的 JSON 修改</span></div><textarea id="json-editor" spellcheck="false">${esc(JSON.stringify(ed.form, null, 2))}</textarea><div class="json-err" id="json-err">${esc(ed.jsonError || '')}</div><div class="row"><button class="btn sm" data-act="json-apply">应用 JSON 到表单</button><button class="btn sm ghost" data-act="json-reset">从表单重置 JSON</button></div></div>`;
}
function saveBarHtml() {
  const ed = state.editor;
  const statusCls = ed.dirty ? 'dirty' : 'saved';
  const statusTxt = ed.jsonDirty ? '● JSON 已修改，保存时自动应用' : (ed.dirty ? '● 有未保存的更改' : '已与磁盘同步');
  const delLabel = ed.scope === 'mod' ? '删除该记录' : '删除条目';
  return `<div class="save-bar"><span class="sb-status ${statusCls}" id="sb-status">${esc(statusTxt)}</span><div class="sb-actions">${!ed.isNew && ed.originalId ? `<button class="btn sm danger" data-act="delete-record">${delLabel}</button>` : ''}<button class="btn sm" data-act="revert-editor" ${ed.dirty ? '' : 'disabled'}>撤销更改</button><button class="btn primary" data-act="save-editor">保存${ed.scope === 'mod' ? '到模组' : ''}</button></div></div>`;
}

/* ---------------- 关卡编辑器 ---------------- */
function renderLevelsEditor() {
  const ed = state.editor;
  const isMod = ed.scope === 'mod';
  let head = '';
  if (!ed.form) {
    return `<div class="editor-head"><div class="eh-title">关卡 <span class="badge off">该${isMod ? '模组' : '内容包'}尚未创建 levels.json</span></div></div><div class="empty" style="padding:50px 20px"><b>还没有关卡文件</b><br><br>点击下方按钮创建<button class="btn primary" style="margin-left:10px" data-act="levels-create">创建 levels.json</button></div>`;
  }
  const lv = ed.form;
  const stageIds = (lv.stages || []).map((s) => s && s.id).filter(Boolean);
  const dsOptions = [{ v: '', l: '（未指定）' }, ...(lv.stages || []).filter((s) => s && s.id).map((s) => ({ v: s.id, l: (s.name || s.id) + '（' + s.id + '）' }))];
  const defaultsForm = `<div class="form-grid">${[
    { k: 'waves', l: '总波数', t: 'int' },
    { k: 'endless', l: '无尽模式', t: 'bool', text: '通关后继续无尽波次' },
    { k: 'prep_first', l: '首波准备时间', t: 'num' },
    { k: 'prep', l: '波间准备时间', t: 'num' },
    { k: 'wave_enemy_cap', l: '单波敌人上限', t: 'int' },
    { k: 'boss_every', l: '首领间隔波数', t: 'int' },
  ].map((f) => renderField(f, 'defaults')).join('')}<div class="field wide">${renderField({ k: 'clear_bonus', l: '每波清场奖励', t: 'bonus' }, 'defaults')}</div><div class="field wide">${renderField({ k: 'scaling', l: '波次成长系数', t: 'scaling' }, 'defaults')}</div><div class="field wide">${renderField({ k: 'boss_wave_count', l: '首领波敌人数量', t: 'pair', keys: [['base', '基础', 'num'], ['per_wave', '每波递增', 'num']], pairTitle: '首领波数量 {base, per_wave}', pairKind: 'count' }, 'defaults')}</div><div class="field wide">${renderField({ k: 'normal_wave_count', l: '普通波敌人数量', t: 'pair', keys: [['base', '基础', 'num'], ['per_wave', '每波递增', 'num']], pairTitle: '普通波数量 {base, per_wave}', pairKind: 'count' }, 'defaults')}</div><div class="field wide">${renderField({ k: 'pool', l: '敌人波次池', t: 'pool' }, 'defaults')}</div><div class="field wide">${renderField({ k: 'bosses', l: '首领轮换表', t: 'bosses' }, 'defaults')}</div></div>`;

  const stageCards = (lv.stages || []).map((st, i) => {
    const p = `stages.${i}`;
    const id = st && st.id ? st.id : '';
    return `<div class="list-card"><div class="list-card-head"><span class="idx">关卡 ${i + 1}</span><span class="mono dim">${esc(id)}</span><span class="lc-actions"><button type="button" class="btn sm danger" data-act="stage-del" data-idx="${i}">删除关卡</button></span></div><div class="form-grid"><div class="field"><span class="field-label">ID <span class="req">*</span> <span class="k">id</span></span><input type="text" data-bind="${p}.id" data-kind="str" value="${esc(st.id ?? '')}"></div><div class="field"><span class="field-label">名称 <span class="k">name</span></span><input type="text" data-bind="${p}.name" data-kind="str" value="${esc(st.name ?? '')}"></div><div class="field wide"><span class="field-label">描述 <span class="k">desc</span></span><textarea data-bind="${p}.desc" data-kind="str">${esc(st.desc ?? '')}</textarea></div><div class="field"><span class="field-label">排序 <span class="k">order</span></span><input type="number" step="1" data-bind="${p}.order" data-kind="int" data-optional="1" value="${st.order ?? ''}" placeholder="按数字升序"></div></div><details style="margin-top:8px"><summary class="small muted" style="cursor:pointer">覆盖默认关卡字段（留空 = 继承 defaults）</summary><div class="form-grid" style="margin-top:8px"><div class="field"><span class="field-label">总波数 <span class="k">waves</span></span><input type="number" step="1" data-bind="${p}.waves" data-kind="int" data-optional="1" value="${st.waves ?? ''}" placeholder="默认 ${lv.defaults ? (lv.defaults.waves ?? '—') : '—'}"></div><div class="field"><span class="field-label">无尽模式 <span class="k">endless</span></span><select data-bind="${p}.endless" data-kind="bool3"><option value="" ${st.endless === undefined ? 'selected' : ''}>继承默认</option><option value="true" ${st.endless === true ? 'selected' : ''}>true</option><option value="false" ${st.endless === false ? 'selected' : ''}>false</option></select></div><div class="field"><span class="field-label">首波准备 <span class="k">prep_first</span></span><input type="number" step="any" data-bind="${p}.prep_first" data-kind="num" data-optional="1" value="${st.prep_first ?? ''}" placeholder="继承"></div><div class="field"><span class="field-label">波间准备 <span class="k">prep</span></span><input type="number" step="any" data-bind="${p}.prep" data-kind="num" data-optional="1" value="${st.prep ?? ''}" placeholder="继承"></div><div class="field"><span class="field-label">首领间隔 <span class="k">boss_every</span></span><input type="number" step="1" data-bind="${p}.boss_every" data-kind="int" data-optional="1" value="${st.boss_every ?? ''}" placeholder="继承"></div><div class="field"><span class="field-label">单波上限 <span class="k">wave_enemy_cap</span></span><input type="number" step="1" data-bind="${p}.wave_enemy_cap" data-kind="int" data-optional="1" value="${st.wave_enemy_cap ?? ''}" placeholder="继承"></div></div><div class="dim small" style="margin-top:6px">pool / bosses / scaling / clear_bonus 等覆盖请使用右侧 JSON 编辑。</div></details></div>`;
  }).join('');

  return `<div class="editor-head"><div class="eh-title">关卡（levels.json） <span class="mono dim">${isMod ? ed.modId : 'content'}</span><span class="badge base">${(lv.stages || []).length} 个关卡</span></div><div class="eh-actions"><button class="btn sm" data-act="stage-add">+ 添加关卡</button></div></div><div class="editor-cols"><div><div class="panel"><div class="panel-title">默认关卡设置 <span class="sub">defaults · 会深合并进每一个关卡</span></div>${defaultsForm}</div><div class="panel"><div class="panel-title">默认关卡 <span class="sub">default_stage</span></div><div class="form-grid"><div class="field"><span class="field-label">开局关卡</span>${selectHtml('default_stage', lv.default_stage ?? '', dsOptions, bind('default_stage', 'str', {}))}</div></div></div><div class="panel"><div class="panel-title">关卡列表 <span class="sub">stages · ${(lv.stages || []).length} 个</span><span class="spacer"></span><button class="btn sm" data-act="stage-add">+ 添加关卡</button></div>${stageCards || '<div class="empty">还没有关卡，点击「+ 添加关卡」</div>'}</div></div>${jsonPanelHtml()}</div>${saveBarHtml()}`;
}

/* ---------------- 配置 / 内容包编辑器 ---------------- */
function renderConfigEditor(forMod) {
  const ed = state.editor;
  const isMod = ed.scope === 'mod';
  let tabs = '';
  if (!isMod) {
    tabs = `<div class="tabs"><button class="tab${ed.file === 'config' ? ' active' : ''}" data-act="nav-config">配置 config.json</button><button class="tab${ed.file === 'pack' ? ' active' : ''}" data-act="nav-pack">内容包 pack.json</button></div>`;
  }
  if (ed.form === null || ed.form === undefined) {
    return `${tabs}<div class="empty" style="padding:50px 20px">该文件尚未创建，保存后将生成。</div>`;
  }
  const isPack = ed.file === 'pack';
  const title = isPack ? '内容包信息（pack.json）' : '全局配置（config.json）';
  const desc = isPack ? '基础内容包的 id、名称、版本与描述。' : '布局、主将、弓弩手站位、基础属性（base_stats，被强化 effects 引用）与提前召唤奖励等全局参数。';
  let existsBadge = '';
  if (isMod) {
    const exists = state.modDetail && state.modDetail.files ? state.modDetail.files[ed.file] : null;
    if (!exists) existsBadge = '<span class="badge off">模组内尚未创建，保存后生成</span>';
    else existsBadge = '<span class="badge patch">模组覆盖文件</span>';
  }
  return `${tabs}<div class="editor-head"><div class="eh-title">${title} ${existsBadge}</div></div><div class="editor-cols"><div class="panel"><div class="panel-title">结构化编辑 <span class="sub">${esc(desc)}</span></div>${renderGeneric('', ed.form, 0)}</div>${jsonPanelHtml()}</div>${saveBarHtml()}`;
}

/* ---------------- 模组 manifest 编辑器 ---------------- */
function renderManifestEditor() {
  const ed = state.editor;
  const m = ed.form || {};
  const err = state.modDetail && state.modDetail.manifest_error ? state.modDetail.manifest_error : '';
  const fields = `<div class="form-grid"><div class="field"><span class="field-label">模组 ID <span class="k">id</span></span><input type="text" value="${esc(m.id ?? '')}" disabled><span class="hint">ID 不可修改；如需新 ID 请用「复制模组」</span></div><div class="field"><span class="field-label">名称 <span class="req">*</span> <span class="k">name</span></span><input type="text" data-bind="name" data-kind="str" value="${esc(m.name ?? '')}"></div><div class="field"><span class="field-label">版本 <span class="k">version</span></span><input type="text" data-bind="version" data-kind="str" value="${esc(m.version ?? '')}"></div><div class="field"><span class="field-label">作者 <span class="k">author</span></span><input type="text" data-bind="author" data-kind="str" value="${esc(m.author ?? '')}"></div><div class="field"><span class="field-label">适用游戏版本 <span class="k">game_version</span></span><input type="text" data-bind="game_version" data-kind="str" data-optional="1" value="${esc(m.game_version ?? '')}" placeholder="如 &gt;=0.3.0"></div><div class="field"><span class="field-label">优先级 <span class="k">priority</span></span><input type="number" step="1" data-bind="priority" data-kind="int" value="${m.priority ?? 0}"><span class="hint">越大越晚叠加（越优先）</span></div><div class="field"><span class="field-label">默认启用 <span class="k">enabled_by_default</span></span><div class="check-line inline"><input type="checkbox" data-bind="enabled_by_default" data-kind="bool" ${m.enabled_by_default ? 'checked' : ''}><span>首次加载时默认启用</span></div></div><div class="field wide"><span class="field-label">描述 <span class="k">description</span></span><textarea data-bind="description" data-kind="str">${esc(m.description ?? '')}</textarea></div><div class="field wide">${renderField({ k: 'dependencies', l: '依赖模组', t: 'deps', currentId: ed.modId }, '')}</div></div>`;
  return `<div class="editor-head"><div class="eh-title">基础信息 <span class="mono dim">mod.json</span></div></div>${err ? `<div class="vlist" style="margin-bottom:10px"><div class="vitem err"><span class="vi-icon">✖</span><span>${esc(err)}</span></div></div>` : ''}<div class="editor-cols"><div class="panel"><div class="panel-title">模组清单 <span class="sub">mods/${esc(ed.modId)}/mod.json · 其余自定义字段可在右侧 JSON 中维护</span></div>${fields}</div>${jsonPanelHtml()}</div>${saveBarHtml()}`;
}

/* =====================================================================
 * 模组管理
 * ===================================================================== */
function renderMods() {
  const ov = state.overview;
  const mods = (ov && ov.mods) || [];
  const cards = mods.map((m) => {
    const man = m.manifest || {};
    const counts = m.record_counts || {};
    const countChips = Object.keys(counts).filter((k) => counts[k] > 0).map((k) => `<span class="badge ${k === 'levels' ? 'base' : 'patch'}">${TABLE_META[k] ? TABLE_META[k].title : '关卡'} ${counts[k]}</span>`).join('');
    const errs = (m.errors || []).concat(m.manifest_error ? [m.manifest_error] : []);
    return `<div class="mod-card${m.enabled ? '' : ' disabled'}${m.blocked ? ' blocked' : ''}"><div class="mc-head"><span class="mc-name">${esc(man.name || m.id)}</span><span class="mc-id">${esc(m.id)}</span><span class="badge ${m.source === 'builtin' ? 'base' : 'mod'}">${m.source === 'builtin' ? '内置 mods/' : '用户 user://mods'}</span>${m.blocked ? '<span class="badge err">阻塞</span>' : ''}</div><div class="mc-desc">${esc(man.description || '（无描述）')}</div><div class="mc-meta"><span>版本 ${esc(man.version || '?')}</span><span>作者 ${esc(man.author || '—')}</span><span>优先级 ${man.priority ?? 0}</span><span>默认${man.enabled_by_default ? '启用' : '停用'}</span>${(man.dependencies || []).length ? `<span>依赖：${esc((man.dependencies || []).join(', '))}</span>` : ''}</div><div class="mc-counts">${countChips || '<span class="badge off">暂无内容记录</span>'}</div>${errs.length ? `<div class="mc-errors">${errs.map((e) => '✖ ' + esc(e)).join('<br>')}</div>` : ''}<div class="mc-actions"><label class="switch" title="启用 / 停用（写入 user://mods.json）"><input type="checkbox" data-act="mod-toggle" data-source="${esc(m.source)}" data-id="${esc(m.id)}" ${m.enabled ? 'checked' : ''}><span class="track"></span><span>${m.enabled ? '已启用' : '已停用'}</span></label><span class="spacer"></span><button class="btn sm primary" data-act="open-mod" data-source="${esc(m.source)}" data-id="${esc(m.id)}">编辑内容</button><button class="btn sm" data-act="mod-dup-open" data-source="${esc(m.source)}" data-id="${esc(m.id)}">复制</button><button class="btn sm danger" data-act="mod-delete-open" data-source="${esc(m.source)}" data-id="${esc(m.id)}">删除</button></div><div class="path-line">${esc(m.dir)}</div></div>`;
  }).join('');
  return `<h2 class="page-title">模组管理</h2><p class="page-desc">模组由 <span class="mono">mod.json</span> 与 <span class="mono">content/*.json</span> 组成。启用状态写入用户目录的 <span class="mono">mods.json</span>；合并时同 id 记录深合并（数组整体替换），新 id 追加，<span class="mono">{"remove": true}</span> 删除，按 priority 降序 + 依赖拓扑排序。</p><div class="toolbar"><button class="btn primary" data-act="mod-create-open">+ 新建模组</button><span class="dim small">共 ${mods.length} 个模组，${mods.filter((m) => m.enabled).length} 个已启用 · 内置目录：<span class="mono">${esc(ov.builtin_mods_dir)}</span> · 用户目录：<span class="mono">${esc(ov.user_mods_dir)}</span></span></div>${mods.length ? `<div class="mod-grid">${cards}</div>` : '<div class="empty" style="padding:50px 20px"><b>还没有模组</b><br><br><button class="btn primary" data-act="mod-create-open">+ 新建第一个模组</button></div>'}`;
}

function openCreateModModal() {
  const mods = (state.overview && state.overview.mods) || [];
  const body = `<div class="form-grid"><div class="field"><span class="field-label">存放位置 <span class="k">source</span></span><select id="nm-source"><option value="builtin">内置模组目录（mods/，随工程保存）</option><option value="user">用户模组目录（user://mods，仅本机）</option></select></div><div class="field"><span class="field-label">模组 ID <span class="req">*</span></span><input type="text" id="nm-id" placeholder="小写字母/数字/下划线，如 my_mod"></div><div class="field"><span class="field-label">名称</span><input type="text" id="nm-name" placeholder="如 群雄割据"></div><div class="field"><span class="field-label">版本</span><input type="text" id="nm-version" value="1.0.0"></div><div class="field"><span class="field-label">作者</span><input type="text" id="nm-author" placeholder="你的名字"></div><div class="field"><span class="field-label">优先级</span><input type="number" step="1" id="nm-priority" value="0"></div><div class="field wide"><span class="field-label">描述</span><textarea id="nm-desc" placeholder="这个模组增加了什么？"></textarea></div><div class="field wide"><span class="field-label">依赖模组（可多选，Ctrl 点选）</span><select id="nm-deps" multiple size="3">${mods.map((m) => `<option value="${esc(m.id)}">${esc(m.id)} · ${esc(m.manifest.name || '')}</option>`).join('')}</select></div><div class="field wide"><div class="check-line inline"><input type="checkbox" id="nm-default" checked><span>默认启用（enabled_by_default）</span></div></div></div>`;
  openModal({
    title: '新建模组',
    desc: '将在所选目录创建 <id>/mod.json 与空的 content/ 目录，创建后自动进入编辑。',
    body,
    okLabel: '创建模组',
    onOk: async () => {
      const id = ($('#nm-id').value || '').trim();
      if (!/^[a-z0-9_]{2,40}$/.test(id)) throw new Error('模组 ID 只能用小写字母、数字、下划线，长度 2~40');
      const deps = Array.from($('#nm-deps').selectedOptions).map((o) => o.value);
      const payload = {
        source: $('#nm-source').value,
        id,
        name: ($('#nm-name').value || '').trim() || id,
        version: ($('#nm-version').value || '').trim() || '1.0.0',
        author: ($('#nm-author').value || '').trim(),
        description: ($('#nm-desc').value || '').trim(),
        priority: Number($('#nm-priority').value) || 0,
        enabled_by_default: $('#nm-default').checked,
        dependencies: deps,
      };
      const resp = await postJson('/api/mods/create', payload);
      applyValidation(resp.validation);
      await loadData();
      toast('已创建模组 ' + id, 'ok');
      await openMod(payload.source, id);
      return true;
    },
  });
}

function openDuplicateModModal(source, id) {
  const m = ((state.overview && state.overview.mods) || []).find((x) => x.source === source && x.id === id);
  const man = (m && m.manifest) || {};
  const body = `<div class="form-grid"><div class="field"><span class="field-label">新模组 ID <span class="req">*</span></span><input type="text" id="dm-id" placeholder="如 ${esc(id)}_copy"></div><div class="field"><span class="field-label">新名称</span><input type="text" id="dm-name" value="${esc((man.name || id) + ' 副本')}"></div></div><p class="modal-desc" style="margin:10px 0 0">将完整复制目录 <span class="mono">${esc(id)}</span> 的 mod.json 与全部内容文件到同目录下的新 ID，并移除对新 ID 自身的依赖。</p>`;
  openModal({
    title: '复制模组',
    body,
    okLabel: '复制',
    onOk: async () => {
      const newId = ($('#dm-id').value || '').trim();
      if (!/^[a-z0-9_]{2,40}$/.test(newId)) throw new Error('新模组 ID 只能用小写字母、数字、下划线，长度 2~40');
      const resp = await postJson('/api/mods/duplicate', { source, id, new_id: newId, new_name: ($('#dm-name').value || '').trim() });
      applyValidation(resp.validation);
      await loadData();
      render();
      toast('已复制为 ' + newId, 'ok');
      return true;
    },
  });
}

function openDeleteModModal(source, id) {
  const m = ((state.overview && state.overview.mods) || []).find((x) => x.source === source && x.id === id);
  const man = (m && m.manifest) || {};
  confirmDialog('删除模组', `确定要永久删除模组 <b>${esc(man.name || id)}</b>（<span class="mono">${esc(id)}</span>）吗？<br><br>将删除整个目录：<br><span class="mono small">${esc(m ? m.dir : '')}</span><br><br>该操作不可撤销，模组内的所有内容文件都会一并删除。`, '确认删除', async () => {
    const resp = await postJson('/api/mods/delete', { source, id });
    applyValidation(resp.validation);
    await loadData();
    if (state.view === 'editor' && state.editor && state.editor.scope === 'mod' && state.editor.modId === id) {
      state.view = 'mods';
      state.editor = null;
    }
    render();
    toast('已删除模组 ' + id, 'ok');
  });
}

/* =====================================================================
 * 合并预览
 * ===================================================================== */
function renderMerged() {
  const m = state.merged;
  if (!m) return '<div class="empty">加载中…</div>';
  const tabs = [...TABLE_FILES, 'stages'];
  const tabBtns = tabs.map((t) => {
    const cnt = t === 'stages' ? m.levels.stages.length : (m.tables[t] || []).length;
    const label = t === 'stages' ? '关卡' : TABLE_META[t].title;
    return `<button class="tab${state.mergedTab === t ? ' active' : ''}" data-act="merged-tab" data-tab="${t}">${label} <span class="cnt">${cnt}</span></button>`;
  }).join('');
  const issues = [];
  (m.errors || []).forEach((e) => issues.push(`<div class="vitem err"><span class="vi-icon">✖</span><span>${esc(e)}</span></div>`));
  (m.warnings || []).forEach((w) => issues.push(`<div class="vitem warn"><span class="vi-icon">▲</span><span>${esc(w)}</span></div>`));
  return `<h2 class="page-title">合并预览</h2><p class="page-desc">模拟游戏内 ContentDB 的加载结果：基础内容包 → 已启用且未阻塞的模组（按 priority 降序 + 依赖拓扑排序）→ 同 id 深合并 / 新 id 追加 / remove 删除 → levels.defaults 深合并进每一关。</p><div class="card"><div class="card-title">加载顺序 <span class="sub">${m.packs.length} 个内容包</span></div><div class="chips">${m.packs.map((p, i) => `<span class="chip ${p.kind === 'base' ? 'gold' : 'ok'}">${i + 1}. ${esc(p.name || p.id)} <span class="mono">${esc(p.id)}</span> v${esc(p.version || '?')}</span>`).join('')}</div><div class="dim small" style="margin-top:8px">当前主货币：<span class="mono">${esc(m.primary || '')}</span> · 默认关卡：<span class="mono">${esc(m.levels.default_stage || '')}</span></div></div>${issues.length ? `<div class="card"><div class="card-title">校验问题 <span class="sub">${issues.length} 条</span></div><div class="vlist">${issues.join('')}</div></div>` : ''}<div class="tabs">${tabBtns}</div><div class="toolbar"><input class="search-input" data-merged-search placeholder="搜索合并结果中的 id…" value="${esc(state.mergedSearch)}" style="max-width:320px"><span class="dim small">点击任意行展开完整 JSON</span></div><div id="merged-body">${mergedBodyHtml()}</div>`;
}
function mergedBodyHtml() {
  const m = state.merged;
  if (!m) return '';
  const tab = state.mergedTab;
  const q = (state.mergedSearch || '').trim().toLowerCase();
  const rows = tab === 'stages' ? m.levels.stages : (m.tables[tab] || []);
  const filtered = rows.filter((r) => !q || String(r.id).toLowerCase().includes(q) || JSON.stringify(r.record).toLowerCase().includes(q));
  if (!filtered.length) return '<div class="empty">没有匹配的记录</div>';
  const body = filtered.map((r) => {
    const key = tab + '/' + r.id;
    const open = !!state.mergedOpen[key];
    const sum = tab === 'stages' ? `${r.record.name || ''} · ${r.record.waves ?? '?'} 波` : recordSummary(tab, r.record);
    return `<tr class="clickable" data-act="merged-row" data-key="${esc(key)}"><td class="mono" style="white-space:nowrap">${open ? '▾' : '▸'} ${esc(r.id)}</td><td>${packBadge(r.pack)}</td><td class="muted">${esc(sum)}</td></tr>${open ? `<tr><td colspan="3"><pre class="code">${esc(JSON.stringify(r.record, null, 2))}</pre></td></tr>` : ''}`;
  }).join('');
  return `<table class="tbl"><thead><tr><th style="width:220px">ID</th><th style="width:150px">来源</th><th>摘要</th></tr></thead><tbody>${body}</tbody></table>`;
}
function refreshMergedBody() {
  const el = $('#merged-body');
  if (el) el.innerHTML = mergedBodyHtml();
}

/* =====================================================================
 * 字段参考
 * ===================================================================== */
function renderReference() {
  const r = state.reference;
  if (!r) return '<div class="empty">加载中…</div>';
  const opCards = (r.ops || []).map((op) => {
    const fields = OP_FIELDS[op] || [];
    const tags = fields.length ? fields.map((f) => `<span class="op-field"><b>${esc(f.k)}</b>${f.opt ? '?' : ''}</span>`).join('') + '<span class="op-field"><b>if</b>?</span>' : '<span class="op-field">无额外字段</span>';
    return `<div class="op-card"><div class="op-name">${esc(op)}</div><div class="op-fields">${tags}</div></div>`;
  }).join('');
  const tagList = (items, withId) => `<div class="ref-list">${items.map((it) => typeof it === 'string' ? `<span class="ref-tag"><b>${esc(it)}</b></span>` : `<span class="ref-tag"><b>${esc(it.id)}</b><i>${esc(it.name || it.title || '')}${it.kind ? ' · ' + esc(it.kind) : ''}${it.boss ? ' · 首领' : ''}${it.trigger ? ' · ' + it.trigger : ''}</i></span>`).join('') || '<span class="dim">无</span>'}</div>`;
  const condRows = (r.conditions || []).map((c) => `<tr><td class="mono" style="color:var(--gold2)">${esc(c)}</td><td class="dim small">${(COND_FIELDS[c] || []).map((f) => f.k).join(', ') || '—'}</td></tr>`).join('');
  return `<h2 class="page-title">字段参考</h2><p class="page-desc">以下清单直接解析自 GDScript 源码与资源生成脚本（action_runner.gd / event_engine.gd / gen_assets.py / 基础内容包），供填写事件条件与动作时对照。</p><div class="card"><div class="card-title">动作 op 一览 <span class="sub">${(r.ops || []).length} 种 · 字段名后带 ? 表示可选</span></div><div class="op-grid">${opCards}</div></div><div class="grid-2"><div class="card"><div class="card-title">事件触发器 trigger <span class="sub">${(r.triggers || []).length} 种</span></div>${tagList(r.triggers || [])}</div><div class="card"><div class="card-title">条件 type 与可用比较字段 <span class="sub">${(r.conditions || []).length} 种</span></div><table class="tbl"><thead><tr><th style="width:130px">type</th><th>字段</th></tr></thead><tbody>${condRows}</tbody></table><div class="dim small" style="margin-top:8px">所有条件都支持 <span class="mono">negate: true</span> 取反；比较字段支持 eq / ne / gte / gt / lte / lt。</div></div></div><div class="grid-2"><div class="card"><div class="card-title">音效名 <span class="sub">${(r.audio || []).length} 个 · sound.name / notice.sound</span></div>${tagList(r.audio || [])}</div><div class="card"><div class="card-title">颜色与位置</div><div class="small muted" style="margin-bottom:5px">命名颜色（也可写 #rrggbb 或对象 {color, alpha, lighten, darken}）</div>${tagList(r.colors || [])}<div class="small muted" style="margin:10px 0 5px">位置 pos / center / from / to（也可写 {x, y}）</div>${tagList(r.positions || [])}<div class="small muted" style="margin:10px 0 5px">动作 if 条件</div>${tagList(['hit', 'no_hit', 'healed', 'hero_alive', 'hero_down'])}</div></div><div class="card"><div class="card-title">当前可引用的 ID <span class="sub">来自合并后的生效内容（含已启用模组）</span></div><div class="grid-2"><div><div class="small muted" style="margin-bottom:5px">货币 currencies</div>${tagList(r.currencies || [])}<div class="small muted" style="margin:10px 0 5px">强化 upgrades</div>${tagList(r.upgrades || [])}<div class="small muted" style="margin:10px 0 5px">武将 heroes</div>${tagList(r.heroes || [])}<div class="small muted" style="margin:10px 0 5px">计策 skills</div>${tagList(r.skills || [])}<div class="small muted" style="margin:10px 0 5px">关卡 stages</div>${tagList(r.stages || [])}</div><div><div class="small muted" style="margin-bottom:5px">敌人 enemies</div>${tagList(r.enemies || [])}<div class="small muted" style="margin:10px 0 5px">公告 notices</div>${tagList(r.notices || [])}<div class="small muted" style="margin:10px 0 5px">事件 events</div>${tagList(r.events || [])}<div class="small muted" style="margin:10px 0 5px">贴图视觉 visuals（visual 键）</div>${tagList(r.visuals || [])}<div class="small muted" style="margin:10px 0 5px">基础属性 stats（config.base_stats）</div>${tagList(r.stats || [])}</div></div></div>`;
}

/* =====================================================================
 * 校验中心
 * ===================================================================== */
function renderValidate() {
  const ov = state.overview;
  const val = (ov && ov.validation) || { errors: [], warnings: [], packs: [], reports: [], counts: {} };
  const errs = val.errors || [];
  const warns = val.warnings || [];
  const counts = val.counts || {};
  const errHtml = errs.length ? `<div class="vlist">${errs.map((e) => `<div class="vitem err"><span class="vi-icon">✖</span><span>${esc(e)}</span></div>`).join('')}</div>` : '<div class="vitem" style="color:var(--green);border:1px solid rgba(127,191,122,.3);background:rgba(127,191,122,.06)"><span class="vi-icon">✔</span><span>没有错误</span></div>';
  const warnHtml = warns.length ? `<div class="vlist">${warns.map((w) => `<div class="vitem warn"><span class="vi-icon">▲</span><span>${esc(w)}</span></div>`).join('')}</div>` : '<div class="dim">没有警告</div>';
  const reportRows = (val.reports || []).map((r) => `<tr><td class="mono">${esc(r.id)}</td><td>${esc(r.name || '')}</td><td><span class="badge ${r.source === 'builtin' ? 'base' : 'mod'}">${r.source === 'builtin' ? '内置' : '用户'}</span></td><td>${r.priority ?? 0}</td><td>${r.enabled ? '<span class="badge ok">启用</span>' : '<span class="badge off">停用</span>'}</td><td>${r.blocked ? '<span class="badge err">阻塞</span>' : '<span class="badge ok">正常</span>'}</td><td class="small">${(r.errors || []).map(esc).join('<br>') || '—'}</td></tr>`).join('');
  const packsHtml = (val.packs || []).map((p) => `<span class="chip ${p.kind === 'base' ? 'gold' : 'ok'}">${esc(p.name || p.id)} <span class="mono">${esc(p.id)}</span></span>`).join('');
  let godotHtml = '';
  if (state.godotResult) {
    const g = state.godotResult;
    if (!g.ok) {
      godotHtml = `<div class="vlist"><div class="vitem err"><span class="vi-icon">✖</span><span>${esc(g.error || 'Godot 校验失败')}</span></div></div>${g.stdout || g.stderr ? `<pre class="code" style="margin-top:8px">${esc((g.stdout || '') + '\n' + (g.stderr || ''))}</pre>` : ''}`;
    } else {
      const gerrs = g.errors || [];
      const gwarns = g.warnings || [];
      const gcounts = g.counts || {};
      const greps = (g.reports || []).map((r) => `<tr><td class="mono">${esc(r.id)}</td><td>${esc(r.name || '')}</td><td>${r.priority ?? 0}</td><td>${r.enabled ? '启用' : '停用'}</td><td>${r.blocked ? '<span class="badge err">阻塞</span>' : '<span class="badge ok">正常</span>'}</td><td class="small">${(r.errors || []).map(esc).join('<br>') || '—'}</td></tr>`).join('');
      godotHtml = `<div class="row" style="margin-bottom:8px"><span class="chip ok">Godot 真实校验完成</span><span class="chip">${esc(g.godot || '')}</span>${gerrs.length ? `<span class="chip err">错误 ${gerrs.length}</span>` : '<span class="chip ok">错误 0</span>'}${gwarns.length ? `<span class="chip warn">警告 ${gwarns.length}</span>` : ''}</div><div class="ref-list" style="margin-bottom:10px">${Object.keys(gcounts).map((k) => `<span class="ref-tag"><b>${esc(TABLE_META[k] ? TABLE_META[k].title : k)}</b><i>${gcounts[k]}</i></span>`).join('')}</div>${gerrs.length ? `<div class="vlist" style="margin-bottom:8px">${gerrs.map((e) => `<div class="vitem err"><span class="vi-icon">✖</span><span>${esc(e)}</span></div>`).join('')}</div>` : ''}${gwarns.length ? `<div class="vlist" style="margin-bottom:8px">${gwarns.map((w) => `<div class="vitem warn"><span class="vi-icon">▲</span><span>${esc(w)}</span></div>`).join('')}</div>` : ''}${greps ? `<table class="tbl"><thead><tr><th>模组</th><th>名称</th><th>优先级</th><th>状态</th><th>依赖</th><th>错误</th></tr></thead><tbody>${greps}</tbody></table>` : ''}`;
    }
  } else {
    godotHtml = `<div class="dim">尚未运行。点击「运行 Godot 实测校验」将调用 <span class="mono">tools/validate_content.gd</span>，在无头 Godot 中真实加载 ContentDB 并返回结果。</div>`;
  }
  return `<h2 class="page-title">校验中心</h2><p class="page-desc">Python 端镜像了 ContentDB 的合并与校验规则（每次保存后即时更新）；「Godot 实测校验」则真正启动无头 Godot 加载全部内容，结果最权威。</p><div class="card"><div class="card-title">Python 即时校验 <span class="sub">${errs.length} 错误 · ${warns.length} 警告</span><span class="spacer"></span><button class="btn sm" data-act="refresh-all">↻ 重新读取</button></div><div class="ref-list" style="margin-bottom:10px">${Object.keys(counts).map((k) => `<span class="ref-tag"><b>${esc(TABLE_META[k] ? TABLE_META[k].title : (k === 'stages' ? '关卡' : k))}</b><i>${counts[k]}</i></span>`).join('')}</div><div class="small muted" style="margin-bottom:6px">生效内容包顺序</div><div class="chips" style="margin-bottom:12px">${packsHtml || '<span class="dim">无</span>'}</div><div class="small muted" style="margin-bottom:6px">错误</div>${errHtml}<div class="small muted" style="margin:12px 0 6px">警告</div>${warnHtml}${reportRows ? `<div class="small muted" style="margin:14px 0 6px">模组解析报告</div><table class="tbl"><thead><tr><th>ID</th><th>名称</th><th>来源</th><th>优先级</th><th>启用</th><th>状态</th><th>错误</th></tr></thead><tbody>${reportRows}</tbody></table>` : ''}</div><div class="card"><div class="card-title">Godot 实测校验 <span class="sub">tools/validate_content.gd</span><span class="spacer"></span><button class="btn primary" data-act="run-godot" ${state.godotRunning ? 'disabled' : ''}>${state.godotRunning ? '<span class="spinner"></span> 校验中…' : '▶ 运行 Godot 实测校验'}</button></div>${godotHtml}</div>`;
}

/* =====================================================================
 * 弹窗
 * ===================================================================== */
function openModal({ title, desc, body, okLabel, okClass, cancelLabel, onOk }) {
  state.modal = { onOk };
  const root = $('#modal-root');
  root.innerHTML = `<div class="modal-overlay" data-modal-overlay><div class="modal"><h3>${esc(title)}</h3>${desc ? `<p class="modal-desc">${desc}</p>` : ''}<div class="modal-body">${body || ''}</div><div class="modal-actions"><button class="btn" data-act="modal-cancel">${esc(cancelLabel || '取消')}</button><button class="btn ${okClass || 'primary'}" data-act="modal-ok">${esc(okLabel || '确定')}</button></div></div></div>`;
  root.classList.add('open');
  const first = root.querySelector('input:not([disabled]), select, textarea');
  if (first) setTimeout(() => { try { first.focus(); } catch (e) { /* ignore */ } }, 40);
}
function closeModal() {
  const root = $('#modal-root');
  root.classList.remove('open');
  root.innerHTML = '';
  state.modal = null;
}
function confirmDialog(title, messageHtml, okLabel, onOk, okClass) {
  openModal({ title, desc: messageHtml, body: '', okLabel, okClass: okClass || 'danger', onOk });
}
async function modalOk() {
  const m = state.modal;
  if (!m || !m.onOk) { closeModal(); return; }
  try {
    const keep = await m.onOk();
    if (keep !== false) closeModal();
  } catch (e) {
    toast(e.message || String(e), 'err');
  }
}

/* =====================================================================
 * 数据操作
 * ===================================================================== */
async function refreshAll(silent) {
  try {
    await loadData();
    if (state.view === 'editor' && state.editor && !state.editor.isNew) {
      const ed = state.editor;
      if (ed.scope === 'mod' && ed.modId) {
        try { state.modDetail = await api(`/api/mod/${encodeURIComponent(ed.modSource)}/${encodeURIComponent(ed.modId)}`); } catch (e) { /* 模组可能已被删除 */ }
      }
      if (ed.form) {
        if (ed.scope === 'base') {
          if (TABLE_FILES.includes(ed.file)) {
            const arr = state.content.files[ed.file] || [];
            const rec = arr.find((r) => r.id === ed.originalId);
            if (rec) { ed.form = clone(rec); ed.dirty = false; ed.jsonDirty = false; ed.jsonError = ''; }
          } else if (ed.file === 'levels') ed.form = normalizeLevels(clone(state.content.files.levels || { stages: [] }));
          else if (ed.file === 'config') ed.form = clone(state.content.files.config || {});
          else if (ed.file === 'pack') ed.form = clone(state.content.files.pack || {});
        } else if (state.modDetail) {
          if (ed.file === 'manifest') ed.form = clone(state.modDetail.manifest || {});
          else if (ed.file === 'levels') ed.form = state.modDetail.files.levels ? normalizeLevels(clone(state.modDetail.files.levels)) : null;
          else if (ed.file === 'config') ed.form = clone(state.modDetail.files.config || {});
          else if (TABLE_FILES.includes(ed.file)) {
            const arr = state.modDetail.files[ed.file] || [];
            const rec = arr.find((r) => r.id === ed.originalId);
            ed.form = rec ? clone(rec) : null;
            if (!rec) { ed.selectedId = null; ed.originalId = null; }
          }
          ed.dirty = false; ed.jsonDirty = false; ed.jsonError = '';
        }
      }
    }
    render();
    if (!silent) toast('已重新读取磁盘内容', 'ok');
  } catch (e) {
    toast(e.message || String(e), 'err');
  }
}

async function reloadModDetail() {
  const ed = state.editor;
  if (!ed || ed.scope !== 'mod') return;
  state.modDetail = await api(`/api/mod/${encodeURIComponent(ed.modSource)}/${encodeURIComponent(ed.modId)}`);
}

function parseJsonTextarea() {
  const el = $('#json-editor');
  if (!el) return { ok: false, error: '找不到 JSON 编辑框' };
  try {
    const v = JSON.parse(el.value);
    return { ok: true, value: v };
  } catch (e) {
    return { ok: false, error: 'JSON 解析失败：' + e.message };
  }
}
function applyJsonToForm(silent) {
  const ed = state.editor;
  const res = parseJsonTextarea();
  if (!res.ok) {
    ed.jsonError = res.error;
    const errEl = $('#json-err');
    if (errEl) errEl.textContent = res.error;
    const ta = $('#json-editor');
    if (ta) ta.classList.add('invalid');
    if (!silent) toast('JSON 有语法错误，请修正', 'err');
    return false;
  }
  if (!isObj(res.value)) {
    ed.jsonError = '顶层必须是 JSON 对象';
    const errEl = $('#json-err');
    if (errEl) errEl.textContent = ed.jsonError;
    if (!silent) toast(ed.jsonError, 'err');
    return false;
  }
  ed.form = res.value;
  ed.jsonError = '';
  ed.jsonDirty = false;
  ed.dirty = true;
  return true;
}
function syncJson() {
  const ed = state.editor;
  if (!ed || !ed.form) return;
  const ta = $('#json-editor');
  if (ta) {
    ta.value = JSON.stringify(ed.form, null, 2);
    ta.classList.remove('invalid');
  }
  ed.jsonDirty = false;
  ed.jsonError = '';
  const errEl = $('#json-err');
  if (errEl) errEl.textContent = '';
}
function markDirty() {
  const ed = state.editor;
  if (!ed) return;
  ed.dirty = true;
  const el = $('#sb-status');
  if (el) {
    el.className = 'sb-status dirty';
    el.textContent = '● 有未保存的更改';
  }
  const rb = document.querySelector('[data-act="revert-editor"]');
  if (rb) rb.disabled = false;
}

function validateRecordBeforeSave(table, form, originalId) {
  if (!isObj(form)) return '记录必须是 JSON 对象';
  const id = String(form.id ?? '').trim();
  if (!id) return 'id 不能为空';
  if (!/^[A-Za-z0-9_]+$/.test(id)) return 'id 只能包含字母、数字、下划线';
  const arr = scopeArray(table) || [];
  const dup = arr.some((r) => r && r.id === id && r.id !== originalId);
  if (dup) return `已存在 id 为 ${id} 的记录`;
  return '';
}

async function persistTableArray(file, arr, selectId, message) {
  const ed = state.editor;
  const url = ed.scope === 'base'
    ? `/api/content/${file}`
    : `/api/mod/${encodeURIComponent(ed.modSource)}/${encodeURIComponent(ed.modId)}/${file}`;
  const resp = await putJson(url, arr);
  applyValidation(resp.validation);
  await loadData();
  if (ed.scope === 'mod') await reloadModDetail();
  const fresh = scopeArray(file) || [];
  if (selectId && fresh.some((r) => r.id === selectId)) {
    selectRecordIntoEditor(fresh.find((r) => r.id === selectId));
  } else {
    ed.form = null; ed.selectedId = null; ed.originalId = null; ed.isNew = false; ed.dirty = false; ed.jsonDirty = false;
  }
  if (message) toast(message, 'ok');
  rerenderEditor();
}

async function saveEditor() {
  const ed = state.editor;
  if (!ed || !ed.form) return;
  if (ed.jsonDirty) {
    if (!applyJsonToForm(false)) return;
  }
  const form = ed.form;
  try {
    if (TABLE_FILES.includes(ed.file) && ed.file !== 'manifest') {
      const table = ed.file;
      const err = validateRecordBeforeSave(table, form, ed.originalId);
      if (err) { toast(err, 'err'); return; }
      const arr = clone(scopeArray(table) || []);
      const idx = arr.findIndex((r) => r && r.id === ed.originalId);
      const record = clone(form);
      if (idx >= 0) arr[idx] = record; else arr.push(record);
      const url = ed.scope === 'base'
        ? `/api/content/${table}`
        : `/api/mod/${encodeURIComponent(ed.modSource)}/${encodeURIComponent(ed.modId)}/${table}`;
      const resp = await putJson(url, arr);
      applyValidation(resp.validation);
      await loadData();
      if (ed.scope === 'mod') await reloadModDetail();
      const fresh = (scopeArray(table) || []).find((r) => r.id === record.id);
      if (fresh) selectRecordIntoEditor(fresh);
      toast('已保存 ' + table + ' / ' + record.id, 'ok');
      rerenderEditor();
      return;
    }
    let url;
    let payload = clone(form);
    if (ed.file === 'manifest') {
      if (!isObj(form)) { toast('mod.json 必须是对象', 'err'); return; }
      if (String(form.id ?? '') !== ed.modId) { toast('manifest 的 id 不可修改', 'err'); return; }
      url = `/api/mod/${encodeURIComponent(ed.modSource)}/${encodeURIComponent(ed.modId)}/manifest`;
    } else if (ed.scope === 'base') {
      url = `/api/content/${ed.file}`;
    } else {
      url = `/api/mod/${encodeURIComponent(ed.modSource)}/${encodeURIComponent(ed.modId)}/${ed.file}`;
    }
    if (ed.file === 'levels') {
      payload = normalizeLevels(payload);
      if (!payload.default_stage && payload.stages && payload.stages.length) payload.default_stage = payload.stages[0].id || '';
    }
    const resp = await putJson(url, payload);
    applyValidation(resp.validation);
    await loadData();
    if (ed.scope === 'mod') await reloadModDetail();
    ed.dirty = false; ed.jsonDirty = false; ed.jsonError = '';
    if (ed.file === 'manifest') ed.form = clone(state.modDetail.manifest || {});
    else if (ed.file === 'levels') ed.form = normalizeLevels(clone(scopeArray('levels') || { stages: [] }));
    else if (ed.file === 'config') ed.form = clone(scopeArray('config') || {});
    else if (ed.file === 'pack') ed.form = clone(state.content.files.pack || {});
    toast('已保存 ' + (ed.file === 'manifest' ? 'mod.json' : ed.file + '.json'), 'ok');
    rerenderEditor();
  } catch (e) {
    toast(e.message || String(e), 'err');
  }
}

function revertEditor() {
  const ed = state.editor;
  if (!ed) return;
  if (!ed.dirty) return;
  if (ed.file === 'manifest') { ed.form = clone(state.modDetail.manifest || {}); }
  else if (TABLE_FILES.includes(ed.file) && ed.file !== 'manifest') {
    const arr = scopeArray(ed.file) || [];
    if (ed.isNew || !ed.originalId) {
      ed.form = null; ed.isNew = false; ed.selectedId = null;
    } else {
      const rec = arr.find((r) => r.id === ed.originalId);
      if (rec) selectRecordIntoEditor(rec);
    }
  } else if (ed.file === 'levels') {
    ed.form = ed.scope === 'base' ? normalizeLevels(clone(state.content.files.levels || { stages: [] })) : (state.modDetail.files.levels ? normalizeLevels(clone(state.modDetail.files.levels)) : null);
  } else if (ed.file === 'config') {
    ed.form = clone(scopeArray('config') || {});
  } else if (ed.file === 'pack') {
    ed.form = clone(state.content.files.pack || {});
  }
  ed.dirty = false; ed.jsonDirty = false; ed.jsonError = '';
  toast('已撤销未保存的更改');
  rerenderEditor();
}

function deleteRecord() {
  const ed = state.editor;
  if (!ed || !ed.originalId) return;
  const table = ed.file;
  const id = ed.originalId;
  const isMod = ed.scope === 'mod';
  const msg = isMod
    ? `确定从模组中移除记录 <span class="mono">${esc(id)}</span> 吗？<br><br>仅删除模组文件中的这条记录（如果它是覆盖记录，移除后将恢复基础内容；如果是 remove 标记，移除后基础条目会重新出现）。`
    : `确定从基础内容 <span class="mono">content/${esc(table)}.json</span> 中删除记录 <span class="mono">${esc(id)}</span> 吗？<br><br>其他内容（事件、关卡池等）如果引用了它，合并校验会报错，请留意校验结果。`;
  confirmDialog('删除记录', msg, '确认删除', async () => {
    const arr = clone(scopeArray(table) || []).filter((r) => r && r.id !== id);
    await persistTableArray(table, arr, null, '已删除 ' + id);
  });
}

function deleteModFile() {
  const ed = state.editor;
  if (!ed || ed.scope !== 'mod') return;
  const file = ed.file;
  const label = file === 'levels' ? '关卡' : (TABLE_META[file] ? TABLE_META[file].title : file);
  confirmDialog('删除模组内容文件', `确定删除模组 <span class="mono">${esc(ed.modId)}</span> 的 <span class="mono">content/${esc(file)}.json</span> 吗？<br><br>该文件中的全部 ${label} 记录都会从模组中移除。`, '确认删除', async () => {
    await api(`/api/mod/${encodeURIComponent(ed.modSource)}/${encodeURIComponent(ed.modId)}/${file}`, { method: 'DELETE' });
    await loadData();
    await reloadModDetail();
    ed.dirty = false; ed.jsonDirty = false; ed.jsonError = '';
    ed.selectedId = null; ed.originalId = null; ed.isNew = false;
    if (TABLE_FILES.includes(file)) ed.form = null;
    else if (file === 'levels') ed.form = null;
    else if (file === 'config') ed.form = {};
    toast('已删除模组文件 ' + file + '.json', 'ok');
    rerenderEditor();
  });
}

function openBaseFile(file) {
  state.view = 'editor';
  state.editor = { scope: 'base', source: '', modSource: '', modId: '', file, selectedId: null, originalId: null, isNew: false, form: null, dirty: false, jsonError: '', jsonDirty: false };
  state.search = '';
  if (TABLE_FILES.includes(file)) {
    const arr = state.content.files[file] || [];
    if (arr.length) selectRecordIntoEditor(arr[0]);
  } else if (file === 'levels') {
    state.editor.form = normalizeLevels(clone(state.content.files.levels || { stages: [] }));
  } else if (file === 'config') {
    state.editor.form = clone(state.content.files.config || {});
  } else if (file === 'pack') {
    state.editor.form = clone(state.content.files.pack || {});
  }
  render();
}

async function openMod(source, id) {
  try {
    const d = await api(`/api/mod/${encodeURIComponent(source)}/${encodeURIComponent(id)}`);
    state.modDetail = d;
    state.view = 'editor';
    state.editor = { scope: 'mod', source, modSource: source, modId: id, file: 'manifest', selectedId: null, originalId: null, isNew: false, form: clone(d.manifest || {}), dirty: false, jsonError: '', jsonDirty: false };
    state.search = '';
    render();
  } catch (e) {
    toast(e.message || String(e), 'err');
  }
}

function modTab(file) {
  const ed = state.editor;
  if (!ed || ed.scope !== 'mod' || !state.modDetail) return;
  ed.file = file;
  ed.selectedId = null; ed.originalId = null; ed.isNew = false; ed.dirty = false; ed.jsonError = ''; ed.jsonDirty = false; ed.form = null;
  state.search = '';
  if (file === 'manifest') ed.form = clone(state.modDetail.manifest || {});
  else if (file === 'levels') ed.form = state.modDetail.files.levels ? normalizeLevels(clone(state.modDetail.files.levels)) : null;
  else if (file === 'config') ed.form = clone(state.modDetail.files.config || {});
  else if (TABLE_FILES.includes(file)) {
    const arr = state.modDetail.files[file] || [];
    if (arr.length) selectRecordIntoEditor(arr[0]);
  }
  render();
}

/* =====================================================================
 * Godot 校验
 * ===================================================================== */
async function runGodotValidate() {
  if (state.godotRunning) return;
  state.godotRunning = true;
  renderTopbar();
  if (state.view === 'validate') renderMain();
  try {
    const res = await postJson('/api/validate', {});
    state.godotResult = res;
    if (res.ok) {
      const e = (res.errors || []).length;
      const w = (res.warnings || []).length;
      toast(`Godot 实测校验完成：${e} 个错误，${w} 个警告`, e ? 'err' : 'ok');
    } else {
      toast('Godot 校验失败：' + (res.error || '未知错误'), 'err');
    }
  } catch (e) {
    state.godotResult = { ok: false, error: e.message || String(e) };
    toast('Godot 校验请求失败：' + (e.message || e), 'err');
  } finally {
    state.godotRunning = false;
    renderTopbar();
    renderMain();
  }
}

/* =====================================================================
 * 事件处理：绑定输入 / 结构操作
 * ===================================================================== */
function parseJsonLoose(raw) {
  try { return JSON.parse(raw); } catch (e) { return raw; }
}

function handleBind(el, isChange) {
  const ed = state.editor;
  if (!ed || !ed.form) return;
  const kind = el.dataset.kind || 'str';
  const path = el.dataset.bind;
  const optional = el.dataset.optional === '1';
  if (!isChange) {
    if (el.tagName === 'SELECT') return;
    if (kind === 'bool' || kind === 'bool3' || kind === 'pos') return;
  }
  let v;
  if (kind === 'bool') {
    v = !!el.checked;
  } else if (kind === 'num' || kind === 'int') {
    const raw = el.value.trim();
    if (raw === '') {
      if (optional) delPath(ed.form, path); else setPath(ed.form, path, 0);
      el.classList.remove('invalid');
      syncJson(); markDirty();
      return;
    }
    const n = Number(raw);
    if (Number.isNaN(n)) { el.classList.add('invalid'); return; }
    el.classList.remove('invalid');
    v = kind === 'int' ? Math.round(n) : n;
  } else if (kind === 'vec') {
    let arr = getPath(ed.form, path);
    if (!Array.isArray(arr)) arr = isObj(arr) ? [Number(arr.x) || 0, Number(arr.y) || 0] : [0, 0];
    const idx = Number(el.dataset.sub || 0);
    const raw = el.value.trim();
    arr[idx] = raw === '' ? 0 : Number(raw) || 0;
    setPath(ed.form, path, arr);
    syncJson(); markDirty();
    return;
  } else if (kind === 'json' || kind === 'jsonval') {
    const raw = el.value.trim();
    if (raw === '' && optional) {
      delPath(ed.form, path);
      el.classList.remove('invalid');
      syncJson(); markDirty();
      return;
    }
    if (raw === '') {
      if (kind === 'jsonval') { setPath(ed.form, path, ''); el.classList.remove('invalid'); syncJson(); markDirty(); }
      return;
    }
    try {
      v = kind === 'json' ? JSON.parse(raw) : parseJsonLoose(raw);
      el.classList.remove('invalid');
    } catch (e) {
      el.classList.add('invalid');
      return;
    }
  } else if (kind === 'bool3') {
    if (el.value === '') delPath(ed.form, path);
    else setPath(ed.form, path, el.value === 'true');
    syncJson(); markDirty();
    if (el.dataset.rerender === '1') rerenderEditor();
    return;
  } else if (kind === 'pos') {
    if (el.value === '__custom__') {
      setPath(ed.form, path, { x: 0, y: 0 });
      markDirty(); syncJson(); rerenderEditor();
      return;
    }
    if (el.value === '') delPath(ed.form, path); else setPath(ed.form, path, el.value);
    syncJson(); markDirty();
    rerenderEditor();
    return;
  } else {
    v = el.value;
    if (v === '' && optional) {
      delPath(ed.form, path);
      syncJson(); markDirty();
      return;
    }
  }
  setPath(ed.form, path, v);
  syncJson(); markDirty();
  if (el.dataset.rerender === '1') rerenderEditor();
}

const ACTIONS = {
  /* --- 导航 --- */
  'nav-overview': () => { state.view = 'overview'; state.editor = null; render(); },
  'nav-validate': () => { state.view = 'validate'; state.editor = null; render(); },
  'nav-merged': () => { state.view = 'merged'; state.editor = null; render(); },
  'nav-reference': () => { state.view = 'reference'; state.editor = null; render(); },
  'nav-mods': () => { state.view = 'mods'; state.editor = null; render(); },
  'nav-table': (el) => openBaseFile(el.dataset.arg),
  'nav-levels': () => openBaseFile('levels'),
  'nav-config': () => openBaseFile('config'),
  'nav-pack': () => openBaseFile('pack'),
  'open-mod': (el) => openMod(el.dataset.source, el.dataset.id),
  'refresh-all': () => refreshAll(false),
  'run-godot': () => runGodotValidate(),

  /* --- 弹窗 --- */
  'modal-cancel': () => closeModal(),
  'modal-ok': () => modalOk(),

  /* --- 模组管理 --- */
  'mod-create-open': () => openCreateModModal(),
  'mod-dup-open': (el) => openDuplicateModModal(el.dataset.source, el.dataset.id),
  'mod-delete-open': (el) => openDeleteModModal(el.dataset.source, el.dataset.id),
  'mod-toggle': async (el) => {
    const source = el.dataset.source, id = el.dataset.id;
    const enabled = !!el.checked;
    try {
      const resp = await postJson('/api/mods/toggle', { source, id, enabled });
      applyValidation(resp.validation);
      await loadData();
      render();
      toast((enabled ? '已启用模组 ' : '已停用模组 ') + id, 'ok');
    } catch (e) {
      toast(e.message || String(e), 'err');
      render();
    }
  },
  'mod-tab': (el) => modTab(el.dataset.file),

  /* --- 记录操作 --- */
  'rec-new': () => {
    const ed = state.editor;
    if (!ed || !TABLE_FILES.includes(ed.file)) return;
    const tpl = newRecordTemplate(ed.file);
    ed.form = tpl;
    ed.originalId = null;
    ed.selectedId = null;
    ed.isNew = true;
    ed.dirty = true;
    ed.jsonDirty = false;
    ed.jsonError = '';
    rerenderEditor();
  },
  'rec-open': (el) => {
    const ed = state.editor;
    if (!ed) return;
    const arr = scopeArray(ed.file) || [];
    const rec = arr.find((r) => r.id === el.dataset.id);
    if (!rec) return;
    selectRecordIntoEditor(rec);
    rerenderEditor();
  },
  'rec-add-patch': async (el) => {
    const id = el.value;
    if (!id) return;
    const ed = state.editor;
    const baseRec = (state.content.files[ed.file] || []).find((r) => r.id === id);
    if (!baseRec) return;
    const arr = clone(scopeArray(ed.file) || []);
    if (arr.some((r) => r.id === id)) { toast('模组中已存在该条目', 'err'); rerenderEditor(); return; }
    arr.push(clone(baseRec));
    try { await persistTableArray(ed.file, arr, id, '已添加覆盖条目 ' + id + '，修改后请保存'); } catch (e) { toast(e.message || String(e), 'err'); }
  },
  'rec-add-remove': async (el) => {
    const id = el.value;
    if (!id) return;
    const ed = state.editor;
    const arr = clone(scopeArray(ed.file) || []);
    if (arr.some((r) => r.id === id)) { toast('模组中已存在该条目', 'err'); rerenderEditor(); return; }
    arr.push({ id, remove: true });
    try { await persistTableArray(ed.file, arr, id, '已添加删除标记 ' + id); } catch (e) { toast(e.message || String(e), 'err'); }
  },
  'rec-mark-remove': () => {
    const ed = state.editor;
    if (!ed || !ed.form || !ed.form.id) return;
    const id = ed.form.id;
    confirmDialog('转为删除标记', `将把记录 <span class="mono">${esc(id)}</span> 改为 <span class="mono">{"id": "${esc(id)}", "remove": true}</span>。<br><br>保存后，合并时该基础条目会被删除。`, '确认转换', () => {
      ed.form = { id, remove: true };
      ed.dirty = true; ed.jsonDirty = false;
      syncJson(); markDirty(); rerenderEditor();
    });
  },
  'save-editor': () => saveEditor(),
  'revert-editor': () => revertEditor(),
  'delete-record': () => deleteRecord(),
  'delete-mod-file': () => deleteModFile(),

  /* --- JSON 面板 --- */
  'json-apply': () => {
    if (applyJsonToForm(false)) {
      toast('已应用 JSON 到表单', 'ok');
      rerenderEditor();
    }
  },
  'json-reset': () => { syncJson(); markDirty(); rerenderEditor(); },

  /* --- 复杂字段操作 --- */
  'numspec-expand': (el) => {
    const ed = state.editor; const path = el.dataset.path; const val = getPath(ed.form, path);
    if (isObj(val)) return;
    setPath(ed.form, path, { base: typeof val === 'number' ? val : 0 });
    syncJson(); markDirty(); rerenderEditor();
  },
  'numspec-flat': (el) => {
    const ed = state.editor; const path = el.dataset.path; const val = getPath(ed.form, path);
    if (!isObj(val)) return;
    setPath(ed.form, path, typeof val.base === 'number' ? val.base : 0);
    syncJson(); markDirty(); rerenderEditor();
  },
  'color-expand': (el) => {
    const ed = state.editor; const path = el.dataset.path; const val = getPath(ed.form, path);
    if (isObj(val)) return;
    setPath(ed.form, path, { color: typeof val === 'string' && val ? val : 'accent' });
    syncJson(); markDirty(); rerenderEditor();
  },
  'color-flat': (el) => {
    const ed = state.editor; const path = el.dataset.path; const val = getPath(ed.form, path);
    setPath(ed.form, path, isObj(val) ? (val.color || 'accent') : 'accent');
    syncJson(); markDirty(); rerenderEditor();
  },
  'pos-preset': (el) => {
    const ed = state.editor; delPath(ed.form, el.dataset.path);
    syncJson(); markDirty(); rerenderEditor();
  },
  'cost-add': (el) => {
    const ed = state.editor; const path = el.dataset.path;
    let obj = getPath(ed.form, path);
    if (!isObj(obj)) { obj = {}; setPath(ed.form, path, obj); }
    const opts = currencyOptions();
    const pick = opts.find((o) => obj[o.v] === undefined) || opts[0] || { v: 'gold' };
    if (obj[pick.v] !== undefined) { toast('所有已知货币都已添加', 'err'); return; }
    obj[pick.v] = 1;
    syncJson(); markDirty(); rerenderEditor();
  },
  'cost-del': (el) => {
    const ed = state.editor; const obj = getPath(ed.form, el.dataset.path);
    if (isObj(obj)) delete obj[el.dataset.key];
    syncJson(); markDirty(); rerenderEditor();
  },
  'cost-cur': (el) => {
    const ed = state.editor; const path = el.dataset.path; const oldKey = el.dataset.old; const newKey = el.value;
    const obj = getPath(ed.form, path);
    if (!isObj(obj) || oldKey === newKey) return;
    if (obj[newKey] !== undefined) { toast('已存在货币 ' + newKey, 'err'); rerenderEditor(); return; }
    const next = {};
    Object.keys(obj).forEach((k) => { next[k === oldKey ? newKey : k] = obj[k]; });
    setPath(ed.form, path, next);
    syncJson(); markDirty(); rerenderEditor();
  },
  'unlock-add': (el) => {
    const ed = state.editor; setPath(ed.form, el.dataset.path, { wave: 1 });
    syncJson(); markDirty(); rerenderEditor();
  },
  'obj-del': (el) => {
    const ed = state.editor; delPath(ed.form, el.dataset.path);
    syncJson(); markDirty(); rerenderEditor();
  },
  'bonus-add': (el) => {
    const ed = state.editor; const cur = (currencyOptions()[0] || { v: 'gold' }).v;
    setPath(ed.form, el.dataset.path, { currency: cur, base: 25, per_wave: 8 });
    syncJson(); markDirty(); rerenderEditor();
  },
  'scaling-add': (el) => {
    const ed = state.editor; setPath(ed.form, el.dataset.path, { hp: 1.1, bounty: 1.05, dmg: 1.05, wall_dmg: 1.02 });
    syncJson(); markDirty(); rerenderEditor();
  },
  'pair-add': (el) => {
    const ed = state.editor; const kind = el.dataset.kind || '';
    if (kind === 'count') setPath(ed.form, el.dataset.path, { base: 7, per_wave: 1 });
    else if (kind === 'frame') setPath(ed.form, el.dataset.path, { w: 32, h: 44 });
    else setPath(ed.form, el.dataset.path, { stat: (refList('stats')[0] || 'wall_max_hp'), ratio: 1.0 });
    syncJson(); markDirty(); rerenderEditor();
  },
  'ability-add': (el) => {
    const ed = state.editor;
    setPath(ed.form, el.dataset.path, { cooldown: 3.0, requires_hit: true, actions: [{ op: 'damage_area', center: 'hero_front', radius: 150, damage: { base: 40, per_level: 10 } }] });
    syncJson(); markDirty(); rerenderEditor();
  },
  'action-add': (el) => {
    const ed = state.editor; const path = el.dataset.path;
    let arr = getPath(ed.form, path);
    if (!Array.isArray(arr)) { arr = []; setPath(ed.form, path, arr); }
    arr.push({ op: 'damage_area', center: 'hero_front', radius: 150, damage: { base: 40, per_level: 10 } });
    syncJson(); markDirty(); rerenderEditor();
  },
  'action-op': (el) => {
    const ed = state.editor; const path = el.dataset.path; const i = Number(el.dataset.idx);
    const arr = getPath(ed.form, path);
    if (!Array.isArray(arr)) return;
    const old = arr[i] || {};
    const next = { op: el.value };
    if (old.if) next.if = old.if;
    arr[i] = next;
    syncJson(); markDirty(); rerenderEditor();
  },
  'cond-add': (el) => {
    const ed = state.editor; const path = el.dataset.path;
    let arr = getPath(ed.form, path);
    if (!Array.isArray(arr)) { arr = []; setPath(ed.form, path, arr); }
    arr.push({ type: 'wave', eq: 1 });
    syncJson(); markDirty(); rerenderEditor();
  },
  'cond-type': (el) => {
    const ed = state.editor; const path = el.dataset.path; const i = Number(el.dataset.idx);
    const arr = getPath(ed.form, path);
    if (!Array.isArray(arr)) return;
    const old = arr[i] || {};
    const next = { type: el.value };
    if (old.negate) next.negate = true;
    arr[i] = next;
    syncJson(); markDirty(); rerenderEditor();
  },
  'effect-add': (el) => {
    const ed = state.editor; const path = el.dataset.path;
    let arr = getPath(ed.form, path);
    if (!Array.isArray(arr)) { arr = []; setPath(ed.form, path, arr); }
    arr.push({ stat: refList('stats')[0] || 'archer_damage', add_per_level: 1 });
    syncJson(); markDirty(); rerenderEditor();
  },
  'pool-add': (el) => {
    const ed = state.editor; const path = el.dataset.path;
    let arr = getPath(ed.form, path);
    if (!Array.isArray(arr)) { arr = []; setPath(ed.form, path, arr); }
    const type = (tableOptions('enemies')[0] || { v: 'huangjin' }).v;
    arr.push({ type, unlock: 1, weight: 1 });
    syncJson(); markDirty(); rerenderEditor();
  },
  'boss-add': (el) => {
    if (!el.value) return;
    const ed = state.editor; const path = el.dataset.path;
    let arr = getPath(ed.form, path);
    if (!Array.isArray(arr)) { arr = []; setPath(ed.form, path, arr); }
    if (!arr.includes(el.value)) arr.push(el.value);
    syncJson(); markDirty(); rerenderEditor();
  },
  'boss-del': (el) => {
    const ed = state.editor; const arr = getPath(ed.form, el.dataset.path);
    if (!Array.isArray(arr)) return;
    arr.splice(Number(el.dataset.idx), 1);
    syncJson(); markDirty(); rerenderEditor();
  },
  'dep-add': (el) => {
    if (!el.value) return;
    const ed = state.editor; const path = el.dataset.path;
    let arr = getPath(ed.form, path);
    if (!Array.isArray(arr)) { arr = []; setPath(ed.form, path, arr); }
    if (!arr.includes(el.value)) arr.push(el.value);
    syncJson(); markDirty(); rerenderEditor();
  },
  'dep-del': (el) => {
    const ed = state.editor; const arr = getPath(ed.form, el.dataset.path);
    if (!Array.isArray(arr)) return;
    const i = arr.indexOf(el.dataset.id);
    if (i >= 0) arr.splice(i, 1);
    syncJson(); markDirty(); rerenderEditor();
  },
  'list-move': (el) => {
    const ed = state.editor; const arr = getPath(ed.form, el.dataset.path);
    if (!Array.isArray(arr)) return;
    const i = Number(el.dataset.idx), j = i + Number(el.dataset.dir);
    if (j < 0 || j >= arr.length) return;
    const t = arr[i]; arr[i] = arr[j]; arr[j] = t;
    syncJson(); markDirty(); rerenderEditor();
  },
  'list-dup': (el) => {
    const ed = state.editor; const arr = getPath(ed.form, el.dataset.path);
    if (!Array.isArray(arr)) return;
    const i = Number(el.dataset.idx);
    arr.splice(i + 1, 0, clone(arr[i]));
    syncJson(); markDirty(); rerenderEditor();
  },
  'list-del': (el) => {
    const ed = state.editor; const arr = getPath(ed.form, el.dataset.path);
    if (!Array.isArray(arr)) return;
    arr.splice(Number(el.dataset.idx), 1);
    syncJson(); markDirty(); rerenderEditor();
  },
  'stage-add': () => {
    const ed = state.editor;
    if (!ed || !isObj(ed.form)) return;
    if (!Array.isArray(ed.form.stages)) ed.form.stages = [];
    const id = uniqueStageId(ed.form, 'new_stage');
    ed.form.stages.push({ id, name: '新关卡', desc: '', order: ed.form.stages.length + 1 });
    syncJson(); markDirty(); rerenderEditor();
  },
  'stage-del': (el) => {
    const ed = state.editor; const i = Number(el.dataset.idx);
    const st = ed.form && ed.form.stages ? ed.form.stages[i] : null;
    if (!st) return;
    confirmDialog('删除关卡', `确定删除关卡 <span class="mono">${esc(st.id)}</span>（${esc(st.name || '')}）吗？保存后生效。`, '确认删除', () => {
      ed.form.stages.splice(i, 1);
      syncJson(); markDirty(); rerenderEditor();
    });
  },
  'levels-create': () => {
    const ed = state.editor;
    ed.form = { defaults: {}, default_stage: '', stages: [] };
    ed.dirty = true; ed.jsonDirty = false; ed.jsonError = '';
    rerenderEditor();
  },
  'gen-add': (el) => {
    const ed = state.editor;
    const row = el.parentElement;
    const keyEl = row.querySelector('[data-gen-key]');
    const valEl = row.querySelector('[data-gen-val]');
    const key = (keyEl ? keyEl.value : '').trim();
    if (!key) { toast('请输入字段名', 'err'); return; }
    const raw = (valEl ? valEl.value : '').trim();
    const val = raw === '' ? null : parseJsonLoose(raw);
    const base = el.dataset.path || '';
    const path = base ? `${base}.${key}` : key;
    setPath(ed.form, path, val);
    syncJson(); markDirty(); rerenderEditor();
  },
  'gen-del': (el) => {
    const ed = state.editor;
    const base = el.dataset.path || '';
    const key = el.dataset.key;
    const obj = base ? getPath(ed.form, base) : ed.form;
    if (isObj(obj)) delete obj[key];
    syncJson(); markDirty(); rerenderEditor();
  },

  /* --- 合并预览 --- */
  'merged-tab': (el) => { state.mergedTab = el.dataset.tab; renderMain(); },
  'merged-row': (el) => {
    const key = el.dataset.key;
    state.mergedOpen[key] = !state.mergedOpen[key];
    refreshMergedBody();
  },
};

/* =====================================================================
 * 全局监听 & 启动
 * ===================================================================== */
document.addEventListener('click', (e) => {
  if (e.target.matches && e.target.matches('[data-modal-overlay]')) { closeModal(); return; }
  const el = e.target.closest ? e.target.closest('[data-act]') : null;
  if (!el) return;
  if (el.tagName === 'SELECT' || el.tagName === 'INPUT') return;
  const fn = ACTIONS[el.dataset.act];
  if (!fn) return;
  e.preventDefault();
  fn(el);
});

document.addEventListener('change', (e) => {
  const el = e.target;
  if (el.matches && el.matches('[data-colorpick]')) {
    const ed = state.editor;
    if (!ed || !ed.form) return;
    const path = el.dataset.colorpick;
    const cur = getPath(ed.form, path);
    if (isObj(cur)) setPath(ed.form, path + '.color', el.value);
    else setPath(ed.form, path, el.value);
    syncJson(); markDirty(); rerenderEditor();
    return;
  }
  if (el.matches && el.matches('[data-bind]')) {
    handleBind(el, true);
    return;
  }
  const actEl = el.closest ? el.closest('[data-act]') : null;
  if (actEl && (actEl.tagName === 'SELECT' || (actEl.tagName === 'INPUT' && actEl.type === 'checkbox'))) {
    const fn = ACTIONS[actEl.dataset.act];
    if (fn) fn(actEl);
  }
});

document.addEventListener('input', (e) => {
  const el = e.target;
  if (el.matches && el.matches('#json-editor')) {
    const ed = state.editor;
    if (ed) {
      ed.jsonDirty = true;
      const statusEl = $('#sb-status');
      if (statusEl) { statusEl.className = 'sb-status dirty'; statusEl.textContent = '● JSON 已修改，保存时自动应用'; }
      const rb = document.querySelector('[data-act="revert-editor"]');
      if (rb) rb.disabled = false;
    }
    return;
  }
  if (el.matches && el.matches('[data-bind]')) {
    handleBind(el, false);
    return;
  }
  if (el.matches && el.matches('[data-search]')) {
    state.search = el.value;
    refreshRecordList();
    return;
  }
  if (el.matches && el.matches('[data-merged-search]')) {
    state.mergedSearch = el.value;
    refreshMergedBody();
  }
});

document.addEventListener('keydown', (e) => {
  if (e.key === 'Escape' && state.modal) { closeModal(); return; }
  if (e.key === 'Enter' && state.modal && e.target && e.target.tagName === 'INPUT') {
    e.preventDefault();
    modalOk();
  }
});

async function init() {
  try {
    await loadData();
    render();
  } catch (e) {
    $('#main').innerHTML = `<div class="empty" style="padding:60px 20px"><b>加载失败</b><br><br>${esc(e.message || String(e))}<br><br>请确认管理后台服务仍在运行（命令行窗口未关闭）。</div>`;
  }
}

init();
