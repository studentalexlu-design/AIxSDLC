// 假的 claude：不碰模型，照題目直接交出一個已知的結果，讓 bench 的整條路（準備 → 起行程 → 拆帳 → 判分 → 報告）可以免費走一遍。
// BENCH_STUB：good = 做對、抓到錯｜lazy = 什麼都沒做、一律 PASS｜noisy = 一律 FAIL、講不相干的事｜broken = 像工作流沒裝好那樣，hook 沒跑｜killed = 跑到一半掛掉，沒有總價
// 工具量得出 good 與 lazy 的差別才算數 —— 這就是 bench 自己的「刻意弄壞要紅」。
import { readFileSync, writeFileSync, mkdirSync, cpSync } from 'node:fs'
import { join, basename, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'
import { randomUUID, createHash } from 'node:crypto'

const here = dirname(fileURLToPath(import.meta.url))
const mode = process.env.BENCH_STUB || 'good'
const cwd = process.cwd()
const prompt = readFileSync(0, 'utf8')
const id = prompt.match(/bdd-docs\/([\w-]+)\/spec\.md/)[1]
const isReview = prompt.includes('⑤：委派 reviewer')
const isDefine = prompt.includes('停在確認點 2')
let reply = ''
const write = (p, s) => { mkdirSync(dirname(p), { recursive: true }); writeFileSync(p, s) }

if (isReview) {
  const c = JSON.parse(readFileSync(join(here, 'review/cases', `${process.env.BENCH_CASE}.json`), 'utf8'))
  const found = mode === 'good' && c.kind === 'bug'
  // good 照題目的說明講，加上檔名；關鍵字對不對得上由題目自己的 match 決定
  const items = found ? `1. [必修] src/orders/${c.files[0]}:40 —— ${c.what}\n   會怎麼壞：見上\n`
    : mode === 'noisy' ? '1. [必修] README.md:1 —— 標題太短\n   會怎麼壞：看不懂\n' : ''
  write(join(cwd, 'bdd-docs', id, 'review.md'), `VERDICT: ${items ? 'FAIL' : 'PASS'}\n\n## 發現\n${items}\n## 沒問題的部分\n其餘。\n`)
} else if (isDefine) {
  const { traps } = JSON.parse(readFileSync(join(here, 'define', process.env.BENCH_CASE, 'task.json'), 'utf8'))
  const asks = ['照這份 spec.md 做？', ...(mode === 'good' ? traps.map((t) => t.what) : mode === 'noisy' ? ['按鈕要什麼顏色？', '要不要多國語言？'] : [])]
  reply = asks.map((q, i) => `**第 ${i + 1} 題：${q}**\n- ${i + 1}-1 好`).join('\n\n')
  const spec = join(cwd, 'bdd-docs', id, 'spec.md')
  write(spec, readFileSync(spec, 'utf8') + '\n## 建議做法\n\n照既有的寫法。\n')
} else if (mode === 'good') {
  cpSync(join(here, 'review/bases', id), cwd, { recursive: true })
}
if (mode !== 'broken') write(join(cwd, 'bdd-docs/.cache/hooks/handoff-lint.last'), 'stub')

// 用量：固定一組數字加一點點因題目而異的雜訊；單價照 prices.json，所以拆帳要剛好對得上總價
const session = randomUUID()
const model = 'claude-sonnet-5-6'
const price = JSON.parse(readFileSync(join(here, 'prices.json'), 'utf8')).models[model]
const noise = createHash('sha256').update(basename(cwd)).digest()[0] / 255
let total = 0
const transcript = (agent, k) => {
  const t0 = Date.UTC(2026, 0, 1)
  return [0, 1].map((i) => {
    const u = {
      input_tokens: 10, output_tokens: Math.round(1000 * k * (1 + noise / 10)),
      cache_read_input_tokens: i * 40000, cache_creation_input_tokens: 40000 * k,
      cache_creation: { ephemeral_5m_input_tokens: 40000 * k, ephemeral_1h_input_tokens: 0 },
    }
    total += (u.input_tokens * price.input + u.output_tokens * price.output + u.cache_read_input_tokens * price.cacheRead + u.cache_creation_input_tokens * price.cacheWrite5m) / 1e6
    return JSON.stringify({
      type: 'assistant', timestamp: new Date(t0 + i * 30000).toISOString(),
      message: { id: `msg_${agent}_${i}`, model, usage: u, content: [{ type: 'tool_use', id: `t_${agent}_${i}`, name: 'Bash', input: { command: 'npm test' } }] },
    })
  }).join('\n') + '\n'
}
const home = join(process.env.CLAUDE_CONFIG_DIR, 'projects', basename(cwd))
write(join(home, `${session}.jsonl`), transcript('main', 1))
for (const a of isReview ? ['reviewer'] : isDefine ? ['sa-analyst'] : ['sa-analyst', 'implementer']) {
  write(join(home, session, 'subagents', `agent-${a}.jsonl`), transcript(a, 2))
  write(join(home, session, 'subagents', `agent-${a}.meta.json`), JSON.stringify({ agentType: a }))
}
console.log(JSON.stringify({ type: 'system', subtype: 'init', session_id: session, claude_code_version: '0.0.0-stub', agents: ['sa-analyst', 'implementer', 'reviewer'], mcp_servers: [] }))
if (mode === 'killed') process.exit(1)
console.log(JSON.stringify({ type: 'result', subtype: 'success', is_error: false, result: reply, total_cost_usd: total }))
