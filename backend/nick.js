// 没取名的小动物，显示时叫什么：从对话标题或第一件活里取几个字。只给人看，不会告诉那位员工的模型。
const WORDS = new Intl.Segmenter('zh', { granularity: 'word' });
const POLITE = /^(?:请问|请|麻烦|劳驾|帮忙|帮我|帮|你好|您好|你把|hi|hello|hey|你能不能|能不能|你可以|可以|你能|我想要|我想|我要|我需要|我们来|我们|我觉得|给我|替我|现在|继续|接着|然后|另外|再|先|把|please|can you|could you|help me|i want to|i need to|let'?s)(?![a-z])[\s,，:：]*/i;
const DO = new Set([...'写画做看查改读找修搞弄']);
const LOOSE = new Set([...'的了和与在把是就都也很吗呢吧及或并从到对将被为这那它之里上中', '一个', 'the', 'a', 'an', 'of', 'and', 'to', 'for', 'in', 'on', 'with', 'or', 'from']);
const wide = s => [...s].reduce((n, c) => n + (c.codePointAt(0) > 0x2e7f ? 2 : 1), 0);
const MAX = 14;                                   // 七个汉字，或十四个字母

export function nick(text) {
  const t = String(text ?? '').replace(/```[\s\S]*?```/g, '\n').replace(/<[^>\n]{1,80}>/g, ' ').replace(/https?:\/\/\S+/gi, '\n')
    .replace(/(?:[a-z]:|~|\.{1,2})?(?:[\\/][^\s\\/，。；：“”"'`]+)+/gi, p => ` ${p.split(/[\\/]/).pop().replace(/\.\w{1,6}$/, '')} `);
  for (let part of t.split(/[\n，。！？；：、,!?;:|（）()【】《》「」“”"'`…—]+|\.\s|\s-\s/)) {
    part = part.replace(/[*#_~>=\[\]{}]+/g, ' ').replace(/一(?:个|只|张|份|些|下|段|篇|首|种|幅|点)/g, '').replace(/\s+/g, ' ').trim();
    for (let was = ''; was !== part;) { was = part; part = part.replace(POLITE, ''); }
    const words = [...WORDS.segment(part)].map(x => x.segment), out = [];
    if (DO.has(words[0]) && wide(words.slice(1).join('').trim()) >= 4) words.shift();
    for (const w of words) { if (wide(out.join('') + w) > MAX) break; out.push(w); }
    if (!out.length && words.length) out.push([...words[0]].slice(0, MAX).join(''));       // 一个词就很长
    while (out.length && (LOOSE.has(out.at(-1).toLowerCase()) || /^[\s\p{P}\p{S}]*$/u.test(out.at(-1)))) out.pop();
    const name = out.join('').trim();
    if (wide(name) >= 3 && /[\p{L}]/u.test(name)) return name;
  }
  return '';
}
