# 團隊共用 skill：skill 來源（v5.6.0）

團隊有一批自己的 skill（公司的程式慣例、內部框架的用法、部署步驟），要發到好幾個專案、好幾個人，而且版本要一致。以前只能手動複製進每個專案的 `.agents/skills/`；5.5.0 以前，這樣放的 skill 還會在第二次升級工作流時被刪（5.5.1 修好）。

這一版加上「skill 來源」：

- 專案在 `sdlc.config.json` 列出要用哪幾個來源。
- `sdlc.ps1 skills` 負責下載、驗證、列計畫、寫檔。
- VS Code extension 在背景定時檢查，有新版時提示，**使用者同意了才寫**。

使用者的決定（2026-12-20）：

- 來源用**發佈頁 release**（GitHub、GitLab 或 Gitea，跟 `update.source` 同一套），不抓 git tag，也不指向共用資料夾。
- **每個人的 extension 都會提示**，誰都可以按更新（跟工作流升級一樣）。

## 形狀

### skill 包（團隊維護的那個 repo）

```
<skill repo>/
├── skill-pack.json          { "name": "acme-team", "version": "1.2.0", "min-workflow-version": "5.6.0" }
└── skills/<skill 名稱>/SKILL.md（＋同一個資料夾裡的其他檔）
```

- 打包指令：`pwsh .codex/scripts/sdlc.ps1 skills pack -Source <skill repo> [-OutDir <資料夾>]`。驗證都過了才打包，規則如下：
  - `name` 與每個 skill 的名稱只能是小寫英數與 `-`。
  - `version` 是 `x.y.z`。`min-workflow-version` 可以不寫。
  - 每個 `skills/<名稱>/SKILL.md` 的 frontmatter 都要有 `name`（等於資料夾名稱）和 `description`。
  - 不准有符號連結。
  - 跟這套工作流內建的 skill 同名的，直接拒絕打包（裝的時候反正會被擋）。
- 產出 `<OutDir，預設 <skill repo>/dist>/<name>-<version>.zip`，裡面多一份 `manifest.json`，每個檔記一個 sha256。
- 維護者把 zip 放上 release，tag 就是版本（例如 `v1.2.0`）。`pack` 只產生、不上傳，因為發佈是對外的動作。

### 專案這邊

```json
// sdlc.config.json
"skills": {
  "sources": [
    { "name": "acme-team", "source": "gitea:https://git.acme.local/team/sdlc-skills" }
  ]
}
```

- `source` 的寫法、私有 repo 的 token（`CODEX_SDLC_TOKEN_<主機>`）都跟 `update.source` 完全一樣。schema 與 agent-lint 檢查 14 會把兩條 pattern 綁在一起。
- skill 裝到 `.agents/skills/<名稱>/`，跟著專案進 git，團隊成員 pull 就拿到。裝了 Claude Code 那半的專案，同一份也會寫到 `.claude/skills/<名稱>/`（agent-lint 檢查 16 要求兩邊一致）。
- **每個來源有一份自己的基準線**：`bdd-docs/.sdlc/skill-sources/<來源名>.json`，記來源網址、版本、這個來源擁有的每一個檔與 sha256。
  - 工作流升級只看工作流的基準線，skill 更新只看自己那份。5.5.1 那個 bug 不會換個樣子回來，靠的就是這一點。
  - **這份要 commit。** 隊友 pull 到 skill 檔卻沒拿到這份，他那邊的 `skills update` 會把那些 skill 當成「專案裡已有同名、不是這個來源裝的」而不裝。
  - 同一個資料夾裡的 `<來源名>.check.json` 是檢查結果的快取，跟 `update-cache.json` 同一類。

## `sdlc.ps1 skills`

| 子指令 | 做什麼 |
|---|---|
| `skills check [-IfDue]` | 每個來源問一次發佈頁，跟已裝的版本比，結果寫進快取。`-IfDue` 照 `update.check` 的頻率；`update.check = never` 時一條連線都沒有。 |
| `skills update [-Only <來源>] [-Preview] [-Yes]` | 抓最新版 → 驗 sha256 → 驗 `min-workflow-version` → 列計畫 → 同意才寫。這是使用者明確要求的動作，所以 `never` 也會連網。 |
| `skills pack -Source <skill repo> [-OutDir]` | 給維護 skill 包的人用，見上面。 |

`doctor` 多一段 `skills`：每個來源已裝的版本、最新版、有沒有新版、設定錯誤。它只讀快取，不連網。

`skills update` 的計畫每個來源各一份，分成下面幾類：

- **新增／更新**：來源有、本地沒有，或本地跟基準線一樣（沒改過）。
- **你改過的**：本地跟基準線不一樣，先備份到 `bdd-docs/.sdlc/backup-skills/<來源>-<舊版>-<時間>/` 再覆蓋。
- **來源拿掉的**：基準線有、新版沒有，備份後刪除。
- **不裝的（撞名）**：一個檔都不寫，計畫裡講出原因。三種情況：
  - 跟工作流內建的 skill 同名：內建優先。
  - 跟另一個來源的 skill 同名：先裝的優先。兩個來源同一次新裝同一個名稱時，設定檔裡排前面的拿到。
  - 專案裡已經有同名資料夾，又不歸這個來源管（是使用者自己的）。
- **整個來源從設定拿掉了**：它擁有的檔備份後刪除，基準線也拿掉。設定檔是唯一的真相。
- **這次不動**：連不到（`unreachable`）、包不合格（`invalid-pack`：sha256 不對、路徑不合法、frontmatter 不對）、要更新的工作流（`needs-newer-workflow`）。只有那個來源不動，其他來源照常。

`-Json` 的 `data.sources[]` 裡，每個來源附 `pack`，指向驗過的新版放在哪（下載快取目錄）。extension 拿它開差異比對。

## 工作流升級這一側

- 5.5.1 起，基準線只記發佈物的檔，`update` 也只刪退役清單上的檔，所以 skill 來源的檔不會被工作流升級刪掉。
- 例外：新版工作流**新加的內建 skill** 剛好跟已裝的團隊 skill 同名。
  - 內建優先：照「你改過的檔」的方式先備份再覆蓋，並明講「這是 skill 來源 acme-team 的，請那邊改名」。
  - 下一次 `skills update` 會把它列成撞名，並從那個來源的基準線拿掉。

## VS Code extension

- **背景檢查**：跟 `check-update -IfDue` 一起跑 `skills check -IfDue`，不跳通知。跟工作流更新一樣，提示不能變成待辦。
- **「立即檢查更新」**：也一起查 skill 來源，有新版時多一句提示。
- **側欄「狀態」**：多一列「團隊 skill」，沒設來源時不出現。
  - 有新版、還沒裝、或設定裡拿掉了還沒收：點一下更新。
  - 設定寫錯：紅色，點一下開設定檔。
  - 都是最新：列出各來源的版本。
  - 只有設定寫錯算進待辦數字。
- **點「更新」的流程**：
  1. 跑 `skills update -Preview`。
  2. 確認對話框列出新增、更新、你改過的（先備份）、拿掉的、撞名不裝的。
  3. 按「看差異」會逐檔開 VS Code 的差異比對（現在 ↔ 新版），最多 10 個。
  4. 同意才跑 `skills update -Yes`。
- **新增、移除來源**：改 `sdlc.config.json`（schema 有補全與驗證）。
- 這些都要工作流 5.6.0 以上（`MIN_SKILLS_VERSION`）。更舊的專案不叫 `skills`。

## 安全

- 只從設定檔列出的來源抓，token 綁主機（同 `update.source`）。
- 下載回來先驗 manifest 的 sha256。manifest 沒列到的檔、驗不過的檔，整包都不寫。sha256 只證明「沒在途中被改」，**不證明內容可信**，所以確認對話框要能看差異，不能只有檔名。
- 寫入路徑只准落在 `.agents/skills/<名稱>/` 和 `.claude/skills/<名稱>/`。manifest 裡出現 `..`、`\`、`:`、絕對路徑、名稱不合法的資料夾，或包裡有符號連結，整包拒收。
- skill 可以附腳本。這一版不執行任何 skill 裡的東西，只是放進專案；模型會不會跑它，由 Codex 或 Claude Code 自己的權限決定。

## 不做（這一版）

- 不抓 git tag，也不支援共用資料夾（使用者選了 release）。要的話之後在 `source` 多一種寫法。
- 不做「只有某個人可以更新」。
- 不檢查團隊 skill 的描述是不是跟內建 skill 太像（模型可能在該用內建的時候選到團隊的）。先在文件講清楚：團隊 skill 的 `description` 不要跟 ①–⑥ 的觸發詞重疊。

## 驗證

- `test-sdlc.ps1` 的「skill 來源（團隊共用的 skill）」：
  - 裝起來，連升兩次工作流都還在。
  - `-Preview` 一個檔都不寫。
  - 新版的更新、改過的先備份、來源拿掉的刪。
  - 撞名（內建、使用者自己的）。
  - sha 不對、路徑穿越整包拒收。
  - `min-workflow-version` 太高不動。
  - 整個來源從設定拿掉。
  - `check`／`doctor`／`update.check = never`。
  - Claude Code 那半兩邊都寫。
  - `pack` 擋 frontmatter 不對的包。
  - 假的發佈頁沿用測 `fetch` 的那一套（本機 HTTP 伺服器假扮 Gitea）。
- `agent-lint` 檢查 14：`skills.sources[].source` 的 pattern 必須跟 `update.source` 一樣。
- extension：
  - contract 的 parse 測試。
  - 狀態列那一行和確認對話框的內容（`tree.test.ts`）。
  - 真的 `doctor`／`skills check`／`skills update -Preview` 輸出走一次 TS 解析（`integration.test.ts`，來源指向連不到的位址）。
- **沒驗過的**：真的 Gitea／GitLab／GitHub（只跑過假的發佈頁）、私有 repo 的 token，以及真的模型在內建 skill 和團隊 skill 之間怎麼選。
