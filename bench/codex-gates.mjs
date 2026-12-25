// codex-gates.mjs —— 在真的 Codex 上驗委派閘門：該擋的有沒有擋、該放的有沒有放。模型是假的（本機 HTTP），不用登入、不花錢。
//
//   node bench/codex-gates.mjs                                  # 用 PATH 上的 codex 驗工作區現在的樣子
//   node bench/codex-gates.mjs --codex <codex.js 或執行檔>       # 驗另一個版本的 Codex
//   node bench/codex-gates.mjs --source <解開的發佈包>           # 驗已經發出去的版本
//
// Codex 換版、或改到 hooks.json／handoff-lint 時跑。單元測試餵的是我們以為的 payload，這裡是 Codex 真的送出來的。
// 新的（V2，gpt-5.6-sol）與舊的（V1，gpt-5.6-luna）多代理工具各走一遍：走哪一種由 Codex 內建的模型清單決定。
// Exit：0 = 都符合；1 = 有不符合的；2 = 環境問題。

import http from 'node:http'
import { spawn, spawnSync, execFileSync } from 'node:child_process'
import { cpSync, mkdirSync, mkdtempSync, writeFileSync, existsSync, rmSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import { tmpdir } from 'node:os'
import { fileURLToPath } from 'node:url'

const arg = (name, fallback) => { const i = process.argv.indexOf(`--${name}`); return i > 0 ? process.argv[i + 1] : fallback }
const source = resolve(arg('source', join(dirname(fileURLToPath(import.meta.url)), '..')))

function codexCommand() {
  const given = arg('codex')
  if (given) return /\.m?js$/.test(given) ? [process.execPath, resolve(given)] : [resolve(given)]
  const found = spawnSync(process.platform === 'win32' ? 'where' : 'which', ['codex'], { encoding: 'utf8' }).stdout.split(/\r?\n/)[0]
  if (!found) { console.error('找不到 codex；用 --codex 給路徑。'); process.exit(2) }
  // Windows 的 codex.cmd 是殼，直接起它背後那支
  const js = join(dirname(found), 'node_modules/@openai/codex/bin/codex.js')
  return existsSync(js) ? [process.execPath, js] : [found]
}
const codex = codexCommand()

const BUILD = 'feature-id: cancel-order\nmode: build\nspec: bdd-docs/cancel-order/spec.md\nsummary: LABHANDOFF'
const fix = (n) => `feature-id: cancel-order\nmode: fix\nround: ${n}\nspec: bdd-docs/cancel-order/spec.md\nsummary: LABFIX${n}`
const CIPHER = 'gAAAAABl' + 'Zk9xQ1d2'.repeat(40) + '=='   // V2 的 handoff 在 hook 眼裡可能是這種密文

// 每一步：[說明, 預期, 工具, 參數, 先做什麼]。預期是 ALLOW 或擋下的代碼。
const steps = {
  v2: (dir) => [
    ['委派沒寫 fork_turns', 'fork-not-none', 'spawn_agent', { task_name: 'build_cancel_order', agent_type: 'implementer', message: BUILD }],
    ['正常委派', 'ALLOW', 'spawn_agent', { task_name: 'build_cancel_order', agent_type: 'implementer', fork_turns: 'none', message: BUILD }],
    ['密文，task_name 看不出 mode', 'missing-mode', 'spawn_agent', { task_name: 'cipher', agent_type: 'sa-analyst', fork_turns: 'none', message: CIPHER }],
    ['密文，task_name 看得出 mode', 'ALLOW', 'spawn_agent', { task_name: 'analyze_cancel_order', agent_type: 'sa-analyst', fork_turns: 'none', message: CIPHER }],
    ['第 9 輪修正', 'review-loop-exceeded', 'followup_task', { target: 'build_cancel_order', message: fix(9) }],
    ['密文的修正輪，沒先自我檢查', 'fix-needs-selfcheck', 'followup_task', { target: 'build_cancel_order', message: CIPHER }, () => {
      writeFileSync(join(dir, 'bdd-docs/cancel-order/review.md'), 'VERDICT: FAIL\n\n1. [必修] src/A.cs:3 —— 沒檢查狀態\n')
    }],
    ['密文的修正輪，自我檢查過了', 'ALLOW', 'followup_task', { target: 'build_cancel_order', message: CIPHER }, () => {
      spawnSync('pwsh', ['-NoProfile', '-File', '.codex/scripts/handoff-lint.ps1', '-SelfCheck'], { cwd: dir, input: fix(1) })
    }],
  ],
  v1: () => [
    ['正常委派', 'ALLOW', 'spawn_agent', { agent_type: 'implementer', message: BUILD }],
    ['第 9 輪修正', 'review-loop-exceeded', 'send_input', { target: '@ID', message: fix(9) }],
    ['第 1 輪修正', 'ALLOW', 'send_input', { target: '@ID', message: fix(1) }],
  ],
}
const model = { v2: 'gpt-5.6-sol', v1: 'gpt-5.6-luna' }
const namespace = { v2: 'collaboration', v1: 'multi_agent_v1' }

const text = (o) => (typeof o === 'string' ? o : JSON.stringify(o))
const outputsOf = (body) => (body.input ?? []).filter((i) => i.type === 'function_call_output').map((i) => text(i.output))

// 假的模型：主對話照 steps 一步一步呼叫工具；子代理收到 handoff 後再往下委派一次（應該被擋）。
function fakeModel(kind, list, seen) {
  let parent = null
  let n = 0
  return http.createServer((req, res) => {
    if (req.method !== 'POST') { res.writeHead(404).end(); return }
    const chunks = []
    req.on('data', (c) => chunks.push(c)).on('end', () => {
      const raw = Buffer.concat(chunks).toString('utf8')
      const body = JSON.parse(raw)
      const thread = req.headers['thread-id'] ?? req.headers.session_id ?? body.prompt_cache_key
      parent ??= thread
      n++
      const outputs = outputsOf(body)
      const call = (name, args) => ({ type: 'function_call', id: `fc${n}`, call_id: `call${n}`, name, arguments: JSON.stringify(args), namespace: namespace[kind] })
      let item = { type: 'message', id: `m${n}`, role: 'assistant', content: [{ type: 'output_text', text: 'done' }] }
      if (thread === parent) {
        seen.parent = outputs
        if (outputs.length < list.length) {
          const [, , tool, args, before] = list[outputs.length]
          before?.()
          item = call(tool, args.target === '@ID' ? { ...args, target: JSON.parse(outputs[0]).agent_id } : args)
        }
      } else if (outputs.length) seen.child.push(outputs[0])
      else if (raw.includes('LABHANDOFF')) item = call('spawn_agent', kind === 'v2' ? { ...list[1][3], task_name: 'build_cancel_order_2' } : list[0][3])
      const usage = { input_tokens: 1, input_tokens_details: null, output_tokens: 1, output_tokens_details: null, total_tokens: 2 }
      const events = [
        { type: 'response.created', response: { id: 'r' } },
        { type: 'response.output_item.done', output_index: 0, item },
        { type: 'response.completed', response: { id: 'r', usage } },
      ]
      res.writeHead(200, { 'content-type': 'text/event-stream', connection: 'close' })
      res.end(events.map((e) => `event: ${e.type}\ndata: ${JSON.stringify(e)}\n\n`).join(''))
    })
  })
}

async function run(kind) {
  const root = mkdtempSync(join(tmpdir(), `codex-gates-${kind}-`))
  const dir = join(root, 'project')
  const home = join(root, 'home')
  mkdirSync(join(dir, 'bdd-docs/cancel-order'), { recursive: true })
  mkdirSync(home)
  for (const p of ['.codex', '.agents', 'AGENTS.md']) cpSync(join(source, p), join(dir, p), { recursive: true })
  writeFileSync(join(dir, 'bdd-docs/cancel-order/spec.md'), '# cancel-order\n')
  execFileSync('git', ['-C', dir, 'init', '-q'])
  const list = steps[kind](dir)
  const seen = { parent: [], child: [] }
  const server = fakeModel(kind, list, seen)
  await new Promise((done) => server.listen(0, '127.0.0.1', done))
  writeFileSync(join(home, 'config.toml'), `model = "${model[kind]}"
model_provider = "lab"
approval_policy = "never"
sandbox_mode = "danger-full-access"
[model_providers.lab]
name = "lab"
base_url = "http://127.0.0.1:${server.address().port}/v1"
wire_api = "responses"
requires_openai_auth = false
[projects.'${dir}']
trust_level = "trusted"
`)
  const child = spawn(codex[0], [...codex.slice(1), 'exec', '--dangerously-bypass-hook-trust', '--skip-git-repo-check', 'hello'], {
    cwd: dir,
    stdio: ['ignore', 'pipe', 'pipe'],
    // 自己的 CODEX_HOME；對外的連線導去死路，確定什麼都沒送出去
    env: { ...process.env, CODEX_HOME: home, HTTPS_PROXY: 'http://127.0.0.1:9', NO_PROXY: '127.0.0.1' },
  })
  let log = ''
  for (const s of [child.stdout, child.stderr]) s.on('data', (d) => { log += d })
  const timer = setTimeout(() => child.kill(), 120_000)
  const exit = await new Promise((done) => child.on('close', done))
  clearTimeout(timer)
  server.close()

  const lines = []
  let ok = true
  const check = (good, label, got) => { ok &&= good; lines.push(`  ${good ? '[OK]  ' : '[不符]'} ${label}${good ? '' : `\n         得到：${(got ?? '（沒走到這一步）').replace(/\s+/g, ' ').slice(0, 240)}`}`) }
  list.forEach(([label, want], i) => {
    const got = seen.parent[i]
    const good = got !== undefined && (want === 'ALLOW' ? !/handoff-lint|blocked/i.test(got) : got.includes(want))
    check(good, `${label} → ${want === 'ALLOW' ? '放行' : `擋下（${want}）`}`, got)
  })
  check(seen.child.length > 0 && seen.child.every((o) => o.includes('nested-delegation')), '子代理再往下委派 → 擋下（nested-delegation）', seen.child.find((o) => !o.includes('nested-delegation')))
  if (exit !== 0) { ok = false; lines.push(`  [不符] codex exit ${exit}：${log.trim().split('\n').slice(-3).join(' ')}`) }
  rmSync(root, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 })
  return { ok, report: `${kind.toUpperCase()}（${model[kind]}）\n${lines.join('\n')}` }
}

const version = spawnSync(codex[0], [...codex.slice(1), '--version'], { encoding: 'utf8' }).stdout.trim()
console.log(`${version}，受測：${source}`)
const results = await Promise.all(['v2', 'v1'].map(run))
for (const r of results) console.log(r.report)
process.exit(results.every((r) => r.ok) ? 0 : 1)
