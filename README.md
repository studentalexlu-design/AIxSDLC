# AIxSDLC

讓 **Codex** 或 **Claude Code** 照一套 SDLC 把需求做完：先問清楚你要什麼，你核准規格後才寫程式；先寫測試再實作，由另一個代理獨立審核；交付時說清楚改了什麼、怎麼驗的、還剩哪些風險。

在專案裡開一個新對話，用一句話說你要什麼就好：

```text
我要讓客戶可以取消訂單
```

每個需求開一個新對話。兩種工具可以在同一個 repo 混用，產出都在 `bdd-docs/`，兩邊接得上。

## 流程

| 步驟    | 誰做                               | 做什麼                                                                   |
| ------- | ---------------------------------- | ------------------------------------------------------------------------ |
| ① 需求 | orchestrator（你正在對話的這一個） | 找出你沒說、又不能替你決定的事，用具體例子問你，每題附建議               |
| ② 分析 | `sa-analyst`                     | 查程式與資料表，提出 2–4 個做法                                         |
| ③ 定案 | **你**                       | 核准 `spec.md`：做法、Gherkin 驗收條件、改動範圍、資料表設計、交付範圍 |
| ④ 實作 | `implementer`                    | 先寫測試再寫程式，跑到全綠                                               |
| ⑤ 審核 | `reviewer`                       | 在獨立的 context 審；沒過就回 ④，修正輪有上限                           |
| ⑥ 交付 | orchestrator                       | 先通過 `delivery-check`，再回報改了什麼、怎麼驗的、殘留風險            |

- **一定要你回覆的只有兩次**：① 的問題（沒有缺口就沒有）和 ③ 的核准。
- **核准前不動程式**。你核准的改動範圍就是實作的邊界，要超出會先回來問你。
- **驗收條件會變成自動化測試**：Gherkin 落成 `.feature` 交給 QA，交付前由腳本核對每一條都在最新的全套測試裡通過。
- **規則由 hooks 與腳本把關**，不靠模型自律：委派時夾帶機密、產出文件殘留敏感資料、寫入違反團隊規範、build 失敗，都會直接被擋。
- 修 bug、已經知道要改哪一段、整個新系統等情境各有走法，見 [使用範例](docs/usage-examples.md)。

## 安裝

需要 Codex（已驗證 0.154）或 Claude Code（已驗證 2.1.330）、PowerShell 7（`pwsh`）與 git；要查 live DB 時，另需唯讀的 DB MCP server。

1. 把發佈物解壓到專案以外的目錄，再裝進專案。只用 Codex 選 `codex-sdlc-{版本}.zip`，有人用 Claude Code 就選 `codex-sdlc-{版本}-claude.zip`。

   ```powershell
   pwsh -ExecutionPolicy Bypass -File <解壓目錄>/.codex/scripts/sdlc.ps1 install -Target <專案路徑>
   ```

   `-ExecutionPolicy Bypass` 只對這一次有效：瀏覽器下載的檔帶著「來自網際網路」的標記，少了它會看到「並未數位簽章」而不執行。裝進專案的檔會拿掉標記，之後的指令都不用加。

   專案已經有 `AGENTS.md` 時不會覆蓋，新版寫成 `AGENTS.md.new`，要自己合併（合併後要在 28 KiB 以內）。
2. **用 Codex 一定要信任 hooks**，否則所有檢查都不會跑，也不會提示：

   ```powershell
   pwsh .codex/scripts/sdlc.ps1 trust-hooks
   ```

   Claude Code 只要第一次在專案開啟時信任資料夾。
3. 檢查：`pwsh .codex/scripts/sdlc.ps1 doctor`（用 Codex 的加 `-CheckHookTrust`）。

組織政策不允許專案 hooks、前後端分成兩個 repo 等情況，見 [參考手冊](docs/reference.md#安裝)。

## 升級

```powershell
pwsh -ExecutionPolicy Bypass -File <新版目錄>/.codex/scripts/sdlc.ps1 update -Target <專案路徑>   # 加 -Preview 只列計畫
```

也可以直接在對話裡說「把 AIxSDLC 升級到最新版」。細節見 [參考手冊](docs/reference.md#升級)。

## 文件

| 文件                                           | 內容                                                                             |
| ---------------------------------------------- | -------------------------------------------------------------------------------- |
| [使用範例](docs/usage-examples.md)              | 各種開發情境怎麼開口、接下來會怎麼走                                             |
| [參考手冊](docs/reference.md)                   | 安裝細節、產出、設定、團隊規範、團隊共用的 skill、組織政策、驗證 hooks、疑難排解 |
| [VS Code extension](vscode-extension/README.md) | 設定面板、狀態列與 Problems 標示（選用）                                         |
| [維護者須知](docs/maintainers.md)               | 給維護這套工作流的人                                                             |
