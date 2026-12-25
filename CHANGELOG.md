# 變更紀錄

各版的變更與升級注意事項，新的在上面。升級的做法見 [README](README.md) 的「升級」；`sdlc.ps1 whatsnew` 顯示的是版本檔（`.codex/bdd-workflow/bdd-workflow-version.json`）裡同一版的說明。

## 從 v5.7.2 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。不是不相容的升級，進行中的需求可以接著做。從瀏覽器下載、用檔案總管解壓的，指令要帶 `-ExecutionPolicy Bypass -File`：

```powershell
pwsh -ExecutionPolicy Bypass -File <新版目錄>/.codex/scripts/sdlc.ps1 update -Target <專案路徑>
```

**下載的 zip 裝進專案後不必再解除封鎖。** 瀏覽器下載的 zip 用檔案總管解壓，每個檔都帶著「來自網際網路」的標記，以前會跟著裝進專案，PowerShell 就不執行（「並未數位簽章」）。每升級一次就要自己解鎖一次；沒解鎖的話，代理要跑的 `gherkin-check`、`delivery-check` 等檢查全部被擋。

- `install`、`update`、`fetch`、`managed-hooks` 會拿掉這套工具檔的標記，以前裝的、這次內容沒變的也一起。你自己的檔不碰；`-Preview` 一個檔都不動。
- 第一步跑的是剛解壓、還帶著標記的那一支，程式幫不上忙，所以文件與訊息裡的安裝、升級指令都改成上面那種寫法。它只對那一次執行有效，不改系統設定。裝好之後的指令都不用加。
- 對 Codex 或 Claude Code 說「用 `<zip 路徑>` 升級」，要給發佈頁附的 `codex-sdlc-<版本>.zip`。給成「下載整個 repo」的 zip 時，以前只回 `no-version-file`，現在直接講要抓哪一個。

**`update` 只列比專案現在新的說明。** 以前會把同一個小版號的每一條都印出來：從 5.7.1 升到 5.7.2，也會看到 5.7.0 那條「要重新信任 hooks」，跟新版的「不必」互相矛盾；跨小版號時則相反，跳過的那幾版一條都沒列。現在跳過的每一版都列，最多 5 條，其餘講還有幾條。另外多一行「hooks.json：這次會換／不變」，是拿檔案比出來的，要不要重新信任以它為準。`-Json` 的 `data.notes[]` 多了 `version`，並新增 `data.notesOmitted`。

**驗到哪裡**：在 Windows 11、執行原則 RemoteSigned 下，照「下載 → 檔案總管解壓 → 安裝／升級」走過，升級前 5 支腳本全被擋，升級後都能跑。**沒在用群組原則鎖住執行原則的電腦上跑過**：那裡 `-ExecutionPolicy Bypass` 照文件應該無效，要先解除封鎖，做法在[疑難排解](docs/reference.md#疑難排解)。

## 從 v5.7.1 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。不是不相容的升級，進行中的需求可以接著做。

**③ 全選建議，就能一次核准。** 需求有沒談到的事時，它有時先照建議把驗收條件寫好，有時寫「等你回答後補上」。後者就算你每題都選建議，補完還得再核准一次 —— 真模型實測 12 次裡有 5 次。`spec-authoring` 現在規定：

- **沒定案、但給得出建議的事，先照建議寫進 `spec.md`** 的做法、改動範圍與驗收條件，標「［假設］」，每個各問一題。每題都選建議也核准了，就直接開始實作。
- **你選了別的**，照舊改完再問一次核准，不會替你決定。
- **它自己補的驗收條件**（需求沒談到，但從談定的規則推得出答案）不另開一題，會點名是哪一條、為什麼補。推不出答案的照樣問你。

**你會看到的**：回答之前，`spec.md` 的「需求決議」可能有標「［假設］」的行。那是它建議、還沒經過你同意的值，你答了就換成你的答案。

**驗到哪裡**（真的模型，Claude Code ＋ sonnet）：

| 看什麼 | 5.7.1 | 第一版寫法 | 這一版 |
| --- | --- | --- | --- |
| 全選建議還要再核准一次 | 5／12 | 0／12 | 0／6 |
| 沒談到的事，停下來問你時看得到 | 36／36 | 36／36 | 24／24 |
| 寫進去了、題目裡卻沒提 | 3／36 | 4／36 | 1／24 |

這一版只重跑第一版漏掉的那兩題。同兩題比，每次 0.52 → 0.56 美元、162 → 170 秒；次數少，只能說沒有明顯變貴。只量到第一次停下來問你為止：你回答之後的來回、Codex 上的表現都沒有量。

## 從 v5.7.0 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。不是不相容的升級，進行中的需求可以接著做。

**補 `gherkin-check` 的漏洞：還沒 commit 的情境被刪掉或改字，以前沒有人會發現。** 這套流程不 commit，它卻只拿這次的 `.feature` 跟 git HEAD 比 —— 情境少了一條，測試照樣全綠。真模型實測（這次的改動刪掉上一個需求的一條情境）：`reviewer` 3 次都沒抓到，⑥ 也沒提。現在 ④⑤⑥ 都會擋：

- **上一個需求**做完、還沒 commit 的情境。拿那個需求自己 `spec.md` 交付過的區塊比；同一批實測專案重跑，3／3 抓到，正確的那題沒有誤擋。
- **同一塊功能前幾次迭代**加的、還沒 commit 的情境。
- **`Background` 被改**，commit 過的也看。它是每一條情境的前提；搬進每一條情境裡不算改。
- 沒有 `.feature` 的需求（bug 修復、重構）由 `delivery-check` 查，問題代碼 `other-feature-changed`。

**被擋的時候**：這次誤改的就還原。真的要改、改名或刪，把**原本的標題**寫進 `spec.md`「改動範圍」的「既有測試」那一行（`Background` 寫「{檔名} 的 Background」）。你或 QA 自己改的也會被擋，因為分不出是誰改的 —— commit 那個檔就不再比。

**少掉的誤擋**：commit 過的情境，以前就算使用者核准刪除也一直擋，現在寫進「既有測試」就放行；第二次迭代改過寫法的情境，做到第三次不再被當成改了措辭。

**看不到的**：QA 自己加、還沒 commit 的情境或步驟；還沒 commit 的整個 `.feature` 被刪掉；上一個需求的單元測試或程式被改壞、測試照樣綠。

**驗到哪裡**：上一個需求那一種在真模型留下的專案上驗過；第二次迭代與 `Background` 只有 fixture 測試，沒有用真的模型跑過。

## 從 v5.6.1 升上來

**升級動作：跑 `update -TrustHooks`。** 這一版 `hooks.json` 改了，要重新信任一次；沒帶 `-TrustHooks` 就事後跑 `sdlc.ps1 trust-hooks`（或在專案裡開一次 `codex`，「Hooks need review」選 Trust all）。已經開著的 Codex 對話要重開。**沒重新信任之前，委派檢查不會跑，也不會提示** —— 用 `sdlc.ps1 doctor -CheckHookTrust` 確認。用 managed hooks 的公司，管理員要用這一版重產 `managed-hooks` 再派送。不是不相容的升級，進行中的需求可以接著做。只用 Claude Code 的專案不必重新信任。

**Codex 的新版多代理工具（V2）**。Codex 用哪一版由模型決定，`gpt-5.6-sol` 起多半是 V2，而委派檢查以前只照 V1 寫，在 V2 上有四個沒有症狀的洞：

- 修正輪改走 `followup_task` 就繞過了輪數上限。現在一樣檢查。
- `spawn_agent` 沒寫 `fork_turns: "none"`，整段主對話會複製給子代理：`reviewer` 不再獨立，還多付一份錢。現在會擋，並告訴它怎麼改。
- V2 不理會 `config.toml` 的 `max_depth`，子代理可以再委派。現在由 `handoff-lint` 擋。
- hook 收到的訊息是密文時，每一次合法的委派都被擋。現在改從 `task_name`（`{mode}_{feature-id}`）認；修正輪要先跑一次 `handoff-lint -SelfCheck`。密文時查不到長度與禁用內容，放行時會講明。

另外 `wait_agent` 一次等 10 分鐘（使用者插話會提早醒），不再每 30 秒空等一回合。

**DLP**：

- 保留給文件用的網域與 IP 放行：`example.com`／`.org`／`.net`、`.example`／`.test`／`.invalid`／`.localhost`、`192.0.2.x`、`198.51.100.x`、`203.0.113.x`。以前範例 email 被擋，核准過的 Gherkin 要改掉才過得了關。
- 擋下時寫明第幾行、哪一類、換成什麼。
- **補上漏抓**：email、IP、身分證字號、內網主機名緊貼中文時（`信箱amy@contoso.com的`）以前抓不到；handoff 裡的密碼也是。**升級後，舊產出裡漏掉的真資料會開始被擋**，commit 前與 ⑥ 的檢查也會。

**先找現成的**：`sa-analyst` 排做法前先找 repo 已有的、框架內建的、已裝的套件，每個做法寫明「沿用：」什麼；`reviewer` 把「有現成的卻另寫一份」列必修。真模型實測 18 次，重寫既有 helper 從 3/9 降到 0/9；程式碼量、成本、時間沒有明顯變化。

**驗到哪裡**：V2 與 V1 在 Codex 0.162.1、0.179.0 上用假模型走過。登入的 Codex 上訊息是明文還是密文還沒驗，`sdlc.ps1 lab` 的 `-Report` 會印出來。

## 從 v5.6.0 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。這不是不相容的升級，工作流的任何功能都不受影響。

發佈物瘦身。VS Code extension 的 vsix 內附一整份發佈物，大到傳不上發佈頁；其中約四分之一是只給維護者用的檔：

- **不再出貨 `.codex/scripts/tests/`（整套 fixture 測試）與 `.codex/scripts/pack.ps1`。** 消費端專案沒有人跑它們；`pack.ps1` 在消費端專案跑還會拿那個專案的 git 歷史算退役清單，算出來是錯的。
- vsix 只帶相依套件執行時會載入的那一份（jsonc-parser 的 ESM 版與說明檔不帶，授權檔留著）。
- 結果：vsix 約 830 KB → 600 KB，zip 也小了約 200 KB。

**這次 `update` 的計畫會把這二十幾個檔列成「這一版刪掉的檔」**，是預期的；改過的照常先備份到 `bdd-docs/.sdlc/backup-{舊版}/`。

## 從 v5.5.1 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。這不是不相容的升級：沒設 skill 來源的專案，行為跟 5.5.1 一模一樣。

新功能：**團隊共用的 skill（skill 來源）**。同一批 skill 要發到好幾個專案、好幾個人時，不用再手動複製。

- 團隊把 skill 包發到 GitHub／GitLab／Gitea 的 release（`sdlc.ps1 skills pack -Source <skill repo>` 產生 zip 與 sha256 清單）。
- 專案在 `sdlc.config.json` 的 `skills.sources` 列出來源，寫法與 token 跟 `update.source` 一樣。
- `sdlc.ps1 skills check` 看有沒有新版，`skills update` 列計畫（新增、更新、你改過的先備份、來源拿掉的、撞名不裝的），同意才寫。
- **每個來源一份自己的基準線**（`bdd-docs/.sdlc/skill-sources/<來源>.json`，要 commit），工作流升級不會碰這些 skill。
- 跟內建 skill 同名的不裝（內建優先）；跟另一個來源同名的，先裝的優先；專案裡已經有、不歸這個來源管的同名資料夾也不裝。
- `doctor` 多一段 `skills`（只讀快取，不連網）。
- VS Code extension：背景跟著更新檢查一起查；狀態區多一列「團隊 skill」；點一下列出計畫、可以逐檔看差異，同意才寫。新指令「Codex SDLC：更新團隊 skill」。

用法見 [docs/reference.md](docs/reference.md) 的「團隊共用的 skill」，設計見 [docs/skill-sources.md](docs/skill-sources.md)。

## 從 v5.5.0 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。這不是不相容的升級。

修一個會刪掉使用者檔案的 bug。自己放進 `.agents/` 或 `.codex/` 的檔（例如團隊自己的 skill、自己的 agent toml），以前第一次升級沒事，**第二次升級就被當成「這一版刪掉的檔」刪掉**。檔案有備份在 `bdd-docs/.sdlc/backup-{舊版}/`，但確認對話框寫的是「這一版刪掉的檔」，很難看出那是自己的檔。

原因是 `update` 收尾時掃整個 `.codex/`、`.agents/` 重建基準線（`bdd-docs/.sdlc/installed-manifest.json`），把使用者的檔記成了工具檔；下一次升級的新版裡沒有它們，就判成刪除。

這一版：

- **基準線只記發佈物自己的檔**，跟 `install` 一樣。
- **發佈物的 manifest 多一張退役清單（`retired`）**：以前出貨過、這一版拿掉的檔，由 `pack` 從 git 歷史算出來（Claude Code 那半照產生規則推回去）。`update` 只刪清單上的檔。舊版已經誤記進基準線的使用者檔，升到這一版的那一次就不刪，計畫裡另外列成「你自己的檔」（`-Json` 的 `data.kept`，extension 的確認對話框也會顯示），之後也不再記在基準線上。沒有退役清單的發佈物（5.5.0 以前打的、沒有 manifest 的）照舊的刪法。
- **`install -Adopt`** 也只接管這一版有的、或以前出貨過的檔。
- **`pack`** 要在完整的 git repo 裡跑（不是 git repo、或是淺層 clone 就不出貨）：退役清單漏列的檔，在已安裝的專案裡就永遠刪不掉。

**已經被刪掉的檔**：從 `bdd-docs/.sdlc/backup-{當時的舊版}/` 複製回原位置。

## 從 v5.4.0 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。這不是不相容的升級，進行中的需求不受影響。

**改過 `AGENTS.md` 的人注意**：`update` 照常把你那份備份到 `bdd-docs/.sdlc/backup-{舊版}/`，再換成新版。把自己的改動搬回來時，**不要搬回開頭的 `AGENT-CORE` 區塊**（`<!-- AGENT-CORE:BEGIN` 到 `<!-- AGENT-CORE:END -->`）—— 這一版起 `doctor` 會對它報 `orchestrator-has-core`。用 `install` 裝進既有專案、合併 `AGENTS.md.new` 時也一樣。

`AGENTS.md` 只剩 46 bytes 就碰到 28 KiB 的上限（檢查 15），下一條規則放不進去；而且每個子代理 spawn 時都收到整份。這一版把它從 28,626 降到 23,325 bytes（以 CRLF 計）：

- **orchestrator 不再內嵌 `AGENT-CORE`。** 那段是寫給子代理的（缺輸入就回 `blocked`、不准問使用者），放在 orchestrator 身上跟「你的呼叫者是人」那一節互相矛盾，還得多寫一句來化解；子代理也因此每次讀到兩份核心。核心只留在 3 個子代理的 toml，`AGENTS.md` 的「委派」那一節留一行子代理會回的 `STATUS`。
- **`agent-lint` 檢查 1** 改成只比 3 個子代理之間的核心，另外擋兩件事：
  - `AGENTS.md` 又放回核心（`orchestrator-has-core`）。
  - `STATUS` 那一行沒寫，或跟核心對不上（`orchestrator-status-missing`、`orchestrator-status-drift`）。
- **檔內去重**：委派、①、③、⑤、產出物、工具邊界、失敗處理、路徑這幾節裡，同一條規則寫了兩次的只留一處。規則本身沒變。
- **① ③ 的細節改由那一步本來就要讀的 skill 承載**：
  - ① 的細節 `requirement-gap-analysis` 本來就有，skill 沒改。
  - skill `spec-authoring` 1.7.0 新增「③ 拿它去問」：每一題怎麼問、`spec.md` 的骨架、被註解掉的舊規則、核准後有變怎麼辦。「資料表設計」補上改欄位細節與改結構的差別，改結構要交回 `sa-analyst`。
  - `AGENTS.md` 留下觸發點、③ 的六題，以及漏了沒有任何檢查擋得到的幾條：實例與數字的來源、舉不出實例就是沒有缺口、不得自己挑 5 題、答完先落檔再找一次、「需要豁免」原樣呈上、被註解掉的舊規則要併進 ③ 問、核准的是落檔那一版、驗收層那一行。
- **文件**：README 改成精簡的簡介。各種開發情境與範例問法整理在 [`docs/usage-examples.md`](docs/usage-examples.md)；README 原本的安裝細節、產出、設定、組織政策、lab、疑難排解原文搬到 [`docs/reference.md`](docs/reference.md)。
- 沒做：① ③ 改由 skill 承載之後，還沒用真模型跑過。理由與代價見 `docs/design-rationale.md`。

## 從 v5.3.1 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。這不是不相容的升級，進行中的需求不受影響。

新增一個分支：**使用者已經講了改哪裡（檔、方法、IDE 選取的那段）和改成什麼，而且行為會變。** 以前這種改動照樣走完整的 ①–⑥：

- ① 的缺口和 ③ 的定案分兩次問，使用者要回來兩次。
- ② 要不要委派，看 orchestrator 判斷檔夠不夠少；判成委派就多一次冷啟動。
- orchestrator 自己查的時候，同一條規則的其他路徑（他指定的是 API，批次和後台也會改同一個狀態）與會受影響的既有測試，沒有任何一步去找。前者會讓改動只改到 N 處裡的 1 處；後者會讓 `implementer` 到 ④ 才發現要改舊測試、停下來問人。

這一版：

- **skill `pinpoint-change`**（`AGENTS.md` 在 bug 分支後面多一個分支指向它）：
  - ② orchestrator 自己查：只讀他指定的那段，要讀第 4 個檔就改委派 `sa-analyst`。
  - ① 的缺口先用建議值寫進 `spec.md`、標［假設］，跟 ③ 在同一個確認點問完。答案會改變「改在哪裡、改不改」的缺口照舊先問。
  - 平行路徑每一處由使用者決定要不要一起改；要改的各有一條 scenario，不改的寫進「不動」。
  - `sa-analyst` 才會做的幾件事（影響、欄位存哪、MUST、元件規範、註解掉的舊規則）各寫了補法；補不了的（要動 schema、要新增輸入欄位或設定、超過上限）改委派 `sa-analyst`。
  - 不寫程式碼草稿：沒編譯、沒跑過的草稿，使用者核准了就成了一份錯的合約。
- **`AGENTS.md` ② 的「要看的檔屈指可數 → 自己查」也改照這份的「② 自己查」**：以前那條路同樣不找平行路徑與既有測試。位置是 orchestrator 自己挑的，① 照常先問。
- **`impact-scope.ps1 -Usages {名字} [-Writes {欄位}]`**：已經知道要改哪個方法時，列出用到它的每一行。每筆是檔:行、所在的方法（`in`）與那一行，不必開檔：
  - `declarations`：同名的宣告。介面之外不只一個實作，就是平行路徑。
  - `callers`：直接呼叫端。`tests`：測試檔裡的引用（`in` 就是測試名）。
  - `writes`：其他寫入同一個欄位的地方 —— 賦值（含 `+=`、`??=`）、setter（`setStatus(…)`／`SetStatus(…)`）、EF Core 的 `SetProperty(o => o.Status, …)`、SQL 的 `UPDATE … SET` 與 `INSERT` 的欄位清單。SQL 在 `.sql`、MyBatis mapper，**也在程式的字串裡**（Dapper、ADO.NET、JDBC、JPQL 的寫法），而且連蛇形的欄位名一起找（`CancelledAt` 也找 `cancelled_at`）。比較（`==`、`!=`、`WHERE`）、欄位初始值、註解、測試裡準備資料都不算。
  - 每份最多 20 筆（`-Limit`），超過標 `truncated` —— 那已經不是一個人看得完的範圍。找不到的（反射、字串組出來的名字、repo 外的 SP、ORM 用物件寫入）寫在輸出的 `not-searched`。
  - `sa-analyst` 查「連帶影響」也改用它。
  - 在一個實際的訂單專案上試跑過：使用者指定改「取消訂單」時，逾期未付的背景工作也會把訂單改成已取消，那句 `UPDATE` 寫在 repository 的 C# 字串裡。只認 `.sql` 的話它正好被漏掉；`in` 讓它跟正在改的那個方法分得開。
- **skill `spec-authoring`**：自己查時「連帶影響」「既有測試」取 `-Usages` 的輸出；改動範圍可以寫到方法（`path（方法）`）。
- `AGENTS.md` 為了放下新分支騰了位置：「屈指可數」那條的理由、「超過 4 個做法照收」的理由搬進 `docs/design-rationale.md`；失敗處理裡重複的 bug 入口縮成一行。規則本身沒變。
- 沒做：改動範圍的機械檢查（`scope-check`）。這套流程不 commit，`git diff` 會混進上一個需求還沒 commit 的改動，要先設計基準快照，見 `docs/pinpoint-plan.md` 的第二版。新規則沒用真模型跑過。

## 從 v5.3.0 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。

使用者的回報：一次需求跑完沒有 `bdd-docs/project-map.md`。追下去是 `sa-analyst` 連續讀不到專案檔，orchestrator 就自己做了限定範圍的唯讀盤點、寫進 `analysis.md`，一路交付；`delivery-check` 也沒擋。

沒有地圖本身是對的 —— 只有 `sa-analyst` 寫它。錯的是 orchestrator **默默接手 ②**：

- 它的盤點少了只有 `sa-analyst` 會做的幾件事：資料來源與「欄位存哪」逐項對到來源、讀 `guidelines/`、分辨被註解掉的舊規則。③ 的選項照樣看起來完整，使用者核准的卻是一份沒對過的分析。
- 它寫進 `analysis.md` 的東西，下一個 `sa-analyst` 會當成「上次已經查過的」採信。

這一版：

- **`AGENTS.md`**：`sa-analyst` 讀不到檔也要先讀 skill `sa-result-handling`；② 不自己接手，降級由使用者選。
- **skill `sa-result-handling` 多一節「它讀不到檔、指令跑不起來」**：
  - 錯誤原樣講給使用者：哪個工具、哪個 path、第一行錯誤。
  - 寫不出「這次跟上次差在哪」（例如他改了沙箱或權限設定）就不重新 spawn —— 換一份 handoff 撞到的是同一面牆。
  - 問使用者：修好環境再重跑 ②（建議）／由 orchestrator 縮小範圍代做，選項裡明講少了哪幾件／暫停。
  - 選了代做：分析只寫進 `spec.md`，**不寫 `analysis.md`、`project-map.md`**；⑥ 的殘留風險加一行「② 由 orchestrator 代做：{少了的那幾件}」。
- **`delivery-check` 刻意不擋「沒有 `project-map.md`」**：② 可以合法跳過（改動很小、只看兩三個檔）；地圖少一次，下一次成功的 ② 會補上；擋了，orchestrator 在 ⑥ 只能自己寫地圖（把沒查證的東西寫進每個需求都採信的檔），或重跑同一個讀不到檔的 `sa-analyst`。
- 沒做：`sa-analyst` 讀不到檔的根因 —— 那次的錯誤訊息還沒拿到；新規則沒用真模型跑過。

## 從 v5.2.1 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任；用 `-claude.zip` 的話，`.claude/settings.json` 會補一條唯讀腳本（`guideline-must.ps1`）的免確認規則，其他設定不動。

使用者的回報：公司規範加進 `guidelines/` 之後常常沒被照做，交付後問「為什麼沒照」，agent 又指得出是哪一條。認得出來，代表缺的不是知識，是**在對的時間逐條對照**那一步 —— 規範只在動手前讀一次，寫到後面就被沖淡，開發時沒有任何一步把規則和程式碼擺在一起看。另外有幾種讓規範整條失效、而且症狀為零的寫法。

- **逐條對照（新腳本 `guideline-must.ps1`）**：列出每一份規範的條文與編號（`coding.md#M1`、`#S1`…，照位置編，不用自己維護）。
  - `reviewer` 在 `review.md` 寫「## 規範核對」：每一條 MUST 一行 —— 符合／不適用 —— 理由／違反 —— 發現 N；`sql.md`、`api.md`、`frontend.md` 整份無關可以寫一行。違反 SHOULD 的 [建議] 寫出編號。
  - `implementer` 回報前（修正輪也一樣）照它逐條自查這次的 diff；旁邊的舊程式碼不合規時照規範寫，不照它。
  - ⑥ `delivery-check` 第 7 項：每一條適用的 MUST 都有判定，[建議] 引用的 SHOULD 編號都寫進了交付 —— 使用者在交付時就看得到這一版沒照哪幾條。
- **頂層其他檔名的 `.md` 改成每次讀**（例：`guidelines/security.md`）。以前只有固定檔名會被讀，團隊照公司文件取的檔名靜默地沒有人讀，只有跑 `doctor` 才知道。**`guidelines/` 裡不是規範的 `.md`（筆記）請搬走或併進 `README.md`** —— 現在每次委派都會讀。
- **`sa-analyst` 在 ② 也讀 `coding.md`（與其他檔名）的 `## MUST`**：照 MUST 才做得出來的改動算進做法的改動範圍（不然 ④ 夾在「範圍外不准改」與「MUST 一定要守」之間）；做法要碰的既有程式碼本身違反 MUST 時，「規範」那一行標成「符合（既有 {path:line} 違反 X，新程式碼照規範）」，③ 先讓使用者看到。
- **`agent-lint` 檢查 8（`doctor`、`install` 會跑）多報三種寫了也不生效的**：docx／pdf 這類不是 `.md` 的檔與子目錄裡的 `.md`（`components/` 以外）；寫在「這裡不管的事」底下的規範；標【強制】卻不在 `## MUST` 底下的。
- **範例規範檔**：「這裡不管的事」移到 `## MUST` 前面 —— 原本在最後一節，接在檔尾的新規範就落進「不管的事」。範例檔是你的、升級不覆蓋，**已經裝好的專案跑一次 `doctor`**，看有沒有規範落在那一節。
- **`reviewer`**：「界線」那條改成跟「專案規範」一致（違反 MUST 是 [必修]、違反 SHOULD 是 [建議]）—— 原本寫「只報違反 MUST」，跟 SHOULD 要報 [建議] 互相矛盾。
- **skill `review-learning`**：交付之後才發現某條規範沒被照做（「為什麼沒照規範」）也會觸發 —— 先查那條卡在哪一層（不在清單上、寫錯地方、是 SHOULD、審核判錯、`rules.json` 只是 `warn`），再提議怎麼補；公司明定一定要守、又判得出來的，提議 `block`。
- **`guidelines-guide.md`**：讀取對照表改正（`api.md` 的讀者原本漏了 implementer、reviewer）；連結指向的內容 agent 不會去讀；`warn` 只提醒、擋不住；「交給 linter」的前提是 build 會跑它 —— 工作流本身不跑 linter。
- **進行中的需求**：有 `guidelines/` 而 `review.md` 是升級前寫的，⑥ 會報「沒有規範核對」，交回 `reviewer` 重審一次。審核之後改了規範檔、編號移了，也是重審一次就好。
- 沒做：沒用真模型跑過前後對照；`update` 照舊不跑 lint（`doctor`、`install` 才跑）。

## 從 v5.2.0 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。`spec.md` 只有一個 Gherkin 區塊的需求行為不變。

修 `gherkin-check`。`spec.md` 同一次驗收分成兩個區塊、各自一行驗收層（後端 HTTP API 一個、前端瀏覽器 UI 一個），各落一份 `.feature` 時，它以前假設整份 spec 只有一組驗收：

- **兩份 `.feature` 都被要求含全部情境**：同一次迭代的區塊被併起來比，各自報另一層的「缺漏」。→ 每份 `.feature` 只比它對到的區塊（靠情境標題對）。
- **驗收層取整段的最後一行**：後端的 HTTP 測試被要 Chromium 的通過證據。區塊順序反過來時更糟 —— UI 那一份讀到 HTTP API，瀏覽器的檢查整個關掉（假綠燈；原本被上一條的誤報蓋住）。→ 每個區塊讀自己底下那一行（區塊結尾到下一個區塊開頭）。
- **過期拿全部結果檔裡最舊的比**：前端的 JUnit 明明最新，也被後端較早的 TRX 拖成過期。→ 只拿對到這份 `.feature` 情境的結果檔比；過期時講明要重跑的是哪一份。
- **刻意沒放寬**：改過的檔照樣看整個工作區。後端改了，接真實後端的 UI 測試就不算數；前端改了通常不影響後端，但共用的契約、型別分不出來 —— 前後端都做完後，兩套都重跑一次。
- **新規則**（skill `spec-authoring`）：情境標題不跨區塊重複；同一個行為兩層都驗，標題寫出層別（「取消訂單（API）」「取消訂單（畫面）」）。重複了 `gherkin-check` 直接報 spec 的問題，回 ③。
- **`delivery-check`** 叫 `gherkin-check` 時帶新的 `-AllFeatures`：每個區塊都要有一份 `.feature` 涵蓋（少落一層的那一份，逐份比是比不出來的）。不含這次任何情境的 `.feature`（前幾次迭代另外一份的）這時只驗既有的沒動、沒有略過、測試通過與不過期 —— 以前它也會被要求含這次的情境。
- **`implementer`**：好幾個區塊時每一份 `.feature` 都要過，結果檔帶它那一套的；兩層都改完，兩套都重跑。

## 從 v5.1.0 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任；進行中的需求不受影響（`spec.md` 沒有「欄位存哪」一節的，`reviewer` 跳過那一項）。

以前 ② 只把**讀進來**的資料逐項對到來源（「資料從哪來」）；① 明寫「畫面上讓人輸入的不用看」。**輸入與設定的欄位存到哪，沒有人逐項對過** —— 漏一欄，④ 只能回 `blocked`、再跑一趟 ② 與 ③，或那一欄靜默地沒存而測試全綠。

- **`sa-analyst` 新規則「存到哪」**：這次新增或改到的輸入、設定欄位（畫面、API request、匯入檔、後台設定），以及自己算出來要顯示或輸出的值，排做法之前逐項寫出存到哪，回傳多一節「欄位存哪」。不動 schema 的需求也做 —— 最危險的漏欄位正是它判定「不用動 schema」的那一次。
  - 存到哪：既有 `表.欄位`、新增（見 `data-model.md`）、設定 key、session／cache。**不存要寫理由。**
  - 欄位清單只取自需求決議、需求決議指的畫面或樣本、既有畫面／API 的程式碼；三處都沒有寫「無畫面依據」，**不自己想像畫面**。
  - 定不了的分兩級：存不存、跟著哪個實體存 → 「待確認」＋「需求缺口：」（算進那 5 條）；長度、可空這類細節 → `data-model.md` 表格裡標「待確認」，照舊。
  - 跟「資料從哪來」共用同一次 `impact-scope.ps1`，一項只出現在一節。
- **`data-model.md` 交出前倒過來對一次**（skill `er-modeling` 規則 3）：「欄位存哪」寫新增的都要有一欄；新欄位除了鍵與稽核欄位，都要對得到一項。
- **`spec.md`** 的建議做法多謄「欄位存哪」一節（skill `spec-authoring`）；③ 確認資料表時連同它一起貼出來。
- **① 的「要用到的資料」** 也列輸入、設定與自己算出來的欄位（不用問從哪來），② 的清單從這裡取。
- **`reviewer` 第 6 項**：「欄位存哪」寫了存到某欄或設定 key 的，寫入端查不到真的寫進去 → [必修]。
- 沒做：沒用真模型跑過前後對照（`demo-cases/teashop-points` 可以拿來跑）。

## 從 v5.0.0 升上來

**升級動作：跑 `update` 就好。** Codex 這邊 `hooks.json` 沒有改，不必重新信任，規則也沒變（只換了位置與說法，見第一條）。這一版起發佈物有兩份：`codex-sdlc-5.1.0.zip` 只有 Codex 那半，跟以前一模一樣；`codex-sdlc-5.1.0-claude.zip` 多了 Claude Code 那半，下面講的 `.claude/`、`CLAUDE.md`、`.claude/settings.json` 都只在用這一份時才會碰。裝過 Claude Code 那半的專案之後也要用 `-claude.zip` 升級 —— 拿只有 Codex 的那一份會被擋下（`needs-claude-release`），`fetch` 會替這種專案挑對的那一份。VS Code extension 不再隨發佈物附 vsix（`pack -WithExtension` 才產生）。你把自己的內容合進過 `AGENTS.md` 的話，`update` 會先備份再覆蓋，照備份把你的那幾段合回去。

這一版起，**只有 Claude Code 的人也能跑完整條流程**；同一個 repo 裡可以有人用 Codex、有人用 Claude Code，`bdd-docs/` 的產出兩邊接得上。

- **規則只有一份。** Claude Code 讀的子代理（`.claude/agents/`）與 skills（`.claude/skills/`）由 `.codex/agents/*.toml` 與 `.agents/skills/` 產生 —— 規則照舊改在那兩處。`AGENTS.md` 裡綁 Codex 的說法改成兩邊都適用的（交回原本那個子代理、問使用者、用完就關），Codex 專用的規則（`send_input`、`close_agent`、編號格式、信任 hooks）收到最後一節「Codex 專用」；Claude Code 專用的在 `.codex/bdd-workflow/claude-code.md`。
- **用 `-claude.zip` 時，`install`／`update` 會碰你的兩個檔，只碰其中一段：**
  - `CLAUDE.md`：末尾加一段受管理的區塊，匯入 `AGENTS.md` 與 Claude Code 專用那一節（Claude Code 有 `CLAUDE.md` 時不讀 `AGENTS.md`）。沒有 `CLAUDE.md` 就建一份只有這一段的。
  - `.claude/settings.json`：加四支 hook（`handoff-lint`、`dlp-gate`、`guideline-gate`、`build-check`）與唯讀腳本的免確認規則，你原有的設定不動。檔裡有註解時不改它，照 `.codex/bdd-workflow/claude-settings.json` 手動併。
  - 已經有同名的子代理或 skill（例如你自己的 `reviewer`）→ 不覆蓋、列出來；Claude Code 會用你的那一份，改名後再升級一次。
  - `CLAUDE.md` 是連結（例如 `ln -s AGENTS.md CLAUDE.md`）→ 不改它（寫進去會改到 `AGENTS.md`），講出來：換成一般的檔、寫那兩行匯入。
- **寫檔 gate 少兩種假阻斷**（Claude Code 才會碰到）：Edit／Write 只認 `file_path`，內容裡的引號字串不再被當成寫過的檔；PowerShell 工具跟 Bash 一樣，只算 120 秒內真的寫過的檔。
- **`handoff-lint`** 認得 Claude Code 的委派（`Agent`）與交回（`SendMessage`：帶 `mode:` 是 handoff，沒帶是追問），規則跟 Codex 一樣。擋下時的修法說「交回使用者裁定」，不再寫死 `Codex user confirmation`。
- **`agent-lint` 檢查 16**：`claude-settings.json` 的 hook 擋不擋得住；已安裝的專案裡，Claude Code 那半跟來源對不上（產生的檔、`CLAUDE.md` 那一段、settings 的 hook）也報，修法是 `sdlc.ps1 apply`。
- **拿掉 skill `pdf`。** 那是一份通用的 PDF 產生與排版 skill（reportlab、渲染成圖檢查），流程裡只有 `sa-analyst` 提過一句「規格是 PDF 時用它」，讀規格用不到它的內容；名字又最容易跟使用者自己的 skill 撞名（Claude Code 個人層的 skill 會蓋過專案層的）。`update` 會把它刪掉（改過的先備份）。PDF 規格照 `sa-analyst` 原本的規則：二進位規格一次只解一個，解不開回 `blocked`、說缺什麼工具。
- **防呆**：`install`／`update` 的目標是這套工作流自己的原始碼 repo 時一律拒絕（裝進去會改到維護者的 CLAUDE.md 與 `.claude/`）。
- **`doctor`** 的環境一段只報這台機器上有的那種工具 —— 只用 Claude Code 的機器不會再看到「找不到 codex」。
- 沒做：Claude Code 子代理的 model／effort 調校（一律跟主對話同一個模型）、VS Code extension 的 Claude Code 介面、Claude Code 的管理員部署 hooks。實測紀錄與最該看的幾件在 `docs/claude-code-plan.md`。

## 從 v4.34.1 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。沒走過系統入口的專案（沒有 `bdd-docs/architecture/c2-containers.md`）行為不變，進行中的需求不受影響。大版號換成 5，是因為流程多了系統入口這一層，不是不相容：最低相容版本照舊是 4.2.0，`update` 不會當成破壞性升級。

以前流程的單位只有一個 feature。中大型系統每個 feature 各自排做法，服務邊界與資料歸屬是一個 feature 一個 feature長出來的；需求太大時，① 只會請使用者自己切範圍。

- **新入口：系統入口**（skill `system-design`）。使用者叫用 `$system-design`，或明講新系統、新子系統、要重切服務邊界時才進。orchestrator 不自己判斷規模：Codex 依 description 自動載入這份 skill 時，開頭也會擋下、改回 ① 問。① 起草時看到「≥2 類角色各有主流程」或「≥2 個外部系統」，或缺口排完依賴還超過 5 個、橫跨好幾類角色，只會多問一題要不要改走系統入口。系統入口不取 feature-id。
  - S1 範圍探索、S2 品質屬性：orchestrator 自己做，提問規則同 ①。
  - S3 架構選項：`sa-analyst` 的新 mode `architect` 排 2–4 個 C2 選項，每條品質屬性都要對到。
  - S4 定案：同一個 `sa-analyst` 寫 `c2-containers.md`（Container 表是唯一真相，圖用 Mermaid `flowchart`）與 `adr/`。
  - S5 切 feature：orchestrator 寫 `backlog.md`。第一項是 walking skeleton，橫切的事另列一項，不存進度。
- **產出在 `bdd-docs/architecture/`**：`system-brief.md`、`options.md`、`c2-containers.md`、`adr/NNNN-*.md`、`backlog.md`，格式見 skill `architecture-design`。
- **接回 feature 流程的三個地方**：
  - 從 backlog 開工：說「做 backlog 的 X」，或門口列既有需求時（連 `backlog.md` 一起列）挑了其中一項。`architecture-check -FeatureId X` 列出那一項、依賴做完了沒、適用的 ADR 與 `spec.md` 該寫的那一行。已定的角色與品質屬性不重問（`system-brief.md` 在 ① 的第 0 類就讀，不只「需求很空」那條路）。
  - 架構約束 ②：`sa-analyst` 排做法前讀 c2 與適用的 ADR，每個做法多一行「架構：」。違反的做法照樣列出；一個都守不住某份 ADR 時回 `blocked`。`spec.md` 也多一行「架構：」，`implementer` 照那一行讀 ADR，`reviewer` 照它審，越過 container 邊界判必修。
  - 架構變更回流：任何回報（`sa-analyst`、`implementer`、`reviewer`）有 `架構變更：ADR-NNNN —— …` → orchestrator 先照 skill 的「架構變更」問使用者，不跑一般的修正輪。只動一份 ADR 或 Container 表的一列，在 feature 裡改（新 ADR 取代舊的）；動得更多，回系統入口。
- **已經有架構時再進系統入口是改、不是重寫**：只排變動的部分、被改掉的 ADR 標成取代、已開工的 backlog 項照原 id 留著（`architecture-check -Fresh -Keep {id}`：留下的不算撞名，但一定要還在 backlog 裡）。
- **新腳本 `architecture-check.ps1`**：檢查 c2、ADR、backlog 的結構（id、取代關係、依賴有沒有環、撞名、「程式位置」指到的目錄存在），並推出每項 backlog 的狀態（不帶參數時列出每一項與可以開工的）。`-Files`／`-Containers` 照 Container 表的「程式位置」算出 `spec.md` 的「架構」那一行 —— ② 跳過、bug 修復時沒有 `sa-analyst` 的那一行可抄。
- **`delivery-check` 第 6 項**：有 c2 時核對 `spec.md` 的「架構」那一行。container 與 ADR 要指得到、沒列被取代的 ADR、適用的都列了、沒寫著「違反」、每次迭代都有自己的一行；這次改過的檔落到的 container 都要列（寫「架構：無」也擋得到）；列到的 container「程式位置」還是「—」時，請 orchestrator 補上真的目錄（沒有自己的程式寫「無」）。架構檔也一起做殘留掃描。「這次改過的檔」跟元件規範那一道是同一份：前一個 feature 還沒 commit 的改動也會算進來。
- **沒做的**：既有系統的盤點（`mode: landscape`，repo 之間的 as-is C2）延到下一期。這一版遇到既有程式會明講「沒盤點」。`$system-design` 在 Codex CLI 與 VS Code chat 叫不叫得起 skill，還沒用 `lab` 驗。

## 從 v4.34.0 升上來

**升級動作：跑 `update` 就好。** 只改範例骨架，`hooks.json` 沒有改。

- **範例骨架 `guidelines/sql.md` 的 MUST 加兩條**：
  - 新表與異動的欄位正規化到 3NF。既有表沒動到的欄位不在此限。
  - 反正規化要在 `data-model.md` 的「落地」寫明理由與屬於哪一種（快照、寫明誰維持一致的可推導彙總值、報表／唯讀查詢用的表），沒寫視為違反。快照不違反 3NF，但要標出來，不然看起來跟重複欄位一樣。
- **放在 guidelines 而不是 skill `er-modeling`**：3NF 是團隊的設計標準，不是工作流的格式；skill 在 `.agents/`，升級會被覆蓋；guidelines 的 MUST 違反由 `reviewer` 判必修。
- **已安裝的專案不會收到。** 骨架只在首次 `install` 且專案沒有 `guidelines/` 時放入。要的話把這兩條抄進自己的 `guidelines/sql.md`。

## 從 v4.33.0 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。用 VS Code extension 的話，一併裝這一版附的 vsix。

model／effort 的選項與驗證來自 `codex debug models`，問的是這台實際會跑的那個 Codex。但只用 VS Code Codex chat、沒裝 CLI 的人 `PATH` 上沒有 `codex`。以前他們的設定面板只有 schema 裡的範例，一律顯示「沒對 Codex 驗證」。選了這台 Codex 不認得的模型、或模型不支援的 effort，要等到子代理 spawn 失敗才知道。

- **找 `codex` 的順序統一**：`-CodexPath` ＞ `PATH` ＞ OpenAI VS Code 擴充（`openai.chatgpt`）內附的那一份。
  - `models`、`set` 與 `doctor` 的模型清單、環境檢查都照這個順序找。以前只有 `trust-hooks` 與 `doctor -CheckHookTrust` 會找擴充內附的。
  - 這類使用者的 chat 與子代理就是擴充內附的那一份在跑，用它驗最準。
- **新參數 `-EditorCodexPath`**：
  - VS Code extension 用 `vscode.extensions.getExtension('openai.chatgpt')` 找到 OpenAI 擴充，在它的 `bin/` 底下找 `codex`，再交給 `sdlc.ps1`。比照目錄猜準，Insiders、Cursor、Remote 都對。
  - 舊版 `sdlc.ps1` 不認得這個參數，extension 就不帶。
  - OpenAI 擴充裝上、升級或移除時，會自動重新健檢。
- **新設定 `codexSdlc.codexPath`**（只管這台機器，不是工作流設定）：
  - 上面兩處都找不到、或想指定另一份時才填。
  - 指向不存在的檔時不會帶過去，會在輸出面板講明。
  - 4.10.0 拿掉的同名設定是給背景信任檢查用的。這次是給模型清單用（0.3–0.5 秒、快取 24 小時），背景健檢照舊不問信任狀態。
- **找不到時的提示**：面板、狀態列與 `doctor` 會直接告訴你要設 `codexSdlc.codexPath`，或在終端機加 `-CodexPath`。
- **沒驗的**：擴充內附 `codex` 的實際位置（`bin/` 底下兩層內）是推的，這台機器沒裝 OpenAI 擴充。驗法見 `docs/maintainers.md`。

## 從 v4.32.0 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。沒有 `guidelines/components/` 的專案行為不變。正在跑的需求不受影響：`spec.md` 沒有「元件規範」那一行時，改動也沒碰到任何元件規範，就不會被擋。

團隊對某個元件定好的標準用法（Kafka 的 topic 命名、consumer 冪等、DLQ；Redis 的 key 命名與 TTL…），以前只有兩個地方能放，兩個都不好：

- 寫進 `coding.md`：`sa-analyst` 不讀它，topic、partition key、DLQ 這些在 ② 就該定的設計，拖到 ④ 才有人看到。沒碰到 Kafka 的需求也每次多讀那段。
- 另開 `guidelines/kafka.md`：沒有 agent 讀它（`agent-lint` 檢查 8 擋）。

**新增元件規範 `guidelines/components/*.md`**：一個元件一份，檔頭宣告什麼時候適用（`dependencies`／`paths`／`keywords`，格式見 `.codex/bdd-workflow/guidelines-guide.md` 的「元件規範」）。

- **②** `sa-analyst` 排做法前跑新的 `component-match.ps1`，得到專案已經用到哪幾份。做法新引進的元件，由它對照 `keywords` 判斷。每個做法多一行「元件規範：」，違反 MUST 照樣標「需要豁免」。
- **③** orchestrator 把選定做法的那一行抄進 `spec.md`，**只顯示、不問**。
- **④⑤** `implementer` 與 `reviewer` 只讀那一行列的檔（兩邊同一批）。收尾前各跑一次 `component-match.ps1 -Changed -FeatureId {id}`：改過的檔命中 `paths`、或 manifest 新增的行提到 `dependencies`，那一行卻沒列 → 讀它、照它做，回報「元件規範漏列：」，orchestrator 補進 `spec.md`。
- **⑥ `delivery-check` 新增第 5 項**：同一套比對再擋一次（`component-guideline-unlisted`；列了不存在的檔是 `component-guideline-missing`）。
- **檔頭寫壞了**：`agent-lint` 檢查 8（`component-guideline-invalid`）與 `doctor`（`component-invalid`）都會報；手動驗證用 `component-match.ps1 -Validate`。
- 其他：「這次改了哪些檔」抽成 `lib/workspace-repos.ps1` 的 `Get-WorkspaceChanges`，`delivery-check` 與 `component-match` 共用。
- **限制**：
  - 依賴只認 `.csproj`／`Directory.*.props`／`packages.config`／`pom.xml`／`build.gradle(.kts)`／`package.json`。
  - 只有 `keywords` 的元件規範，機械比對永遠不會命中，只靠 ② 的判斷。
  - 不是 git 的專案判不出改過哪些檔，④⑤⑥ 不比對。

## 從 v4.31.0 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。正在修正輪的需求不受影響，舊格式的 `review.md` 照樣解析。

借 BMAD Method 的審核分流，三件事一起做：

- **[需決定]**：問題會出事，但合理的修法有兩種以上、而且使用者看到的行為不同時（擋下 vs. 自動校正、整筆退回 vs. 部分成功），reviewer 寫 `[需決定]`，附選項與推薦，不寫 `[必修]`。
  - orchestrator 交回 ④ 之前照原文問使用者；`mode: fix` 的 handoff 每項帶一行 `decision: {檔} —— {他選的}`，選擇寫進 `spec.md` 的「需求決議」。
  - **`handoff-lint` 新增 `review-decision-pending`**：`review.md` 有 `[需決定]`、handoff 卻沒帶那個檔的 `decision:` → 擋下。以前要同一個檔修兩輪還在（`review-item-stuck`）才交回使用者，現在第一輪就問。
  - `[需決定]` 跟 `[必修]` 一樣要交代（`dlp-gate`）、記進修正輪的帳、FAIL 時算還開著的問題（`delivery-check`），`learn` 也算進必修那一級。
- **只審這次造成的**：改動之前就在、這次也沒讓它第一次被走到的問題，reviewer 寫進 `review.md` 的「## 既有問題」，不算發現。判成 `[必修]` 的話，implementer 修它就超出使用者核准的範圍。implementer 回報的「既有問題：」同理。
- **`bdd-docs/known-issues.md`**：orchestrator 在 ⑥ 把兩邊的既有問題逐項追加進去，修掉的刪掉那一行；sa-analyst 在 ② 查它，命中要動的檔就寫進做法的風險。
  - **`delivery-check` 新增 `known-issue-missing`**：每一輪審核列的既有問題，都要在 `known-issues.md` 找得到那個檔。`known-issues.md` 也納入殘留掃描。

## 從 v4.30.0 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任；managed hooks 也不必重新派送（只有要在 lab 驗 managed 那一份時，才要用這一版重產）。

fixture 驗得到四支 hook 的邏輯，驗不到 Codex 這一側：有沒有叫、這一版送來的 payload 長怎樣、exit 2 的理由有沒有交到模型手上。

- **新增 `sdlc.ps1 lab -Target <空資料夾>`**：建一個沙盒（假資料、不放公司程式碼）：
  - 裝工作流、`git init`、一條 lab 專用的 block 規則；
  - 一份照順序做五步的 `lab-prompt.md`：apply_patch 與 shell 各寫一次殘留、違反規則、寫 production 程式碼、缺 meta 的委派；
  - 開 `bdd-docs/.cache/lab/capture`。
- **四支 hook 多一段逐字相同的 `Invoke-LabCapture`**：只在有 capture 標記時做事。它把同一份 payload 交給子行程的自己照常跑，記下 exit、stdout／stderr、耗時、抽到的路徑與整份 payload（`bdd-docs/.cache/lab/calls/`），再原樣轉交給 Codex。沒有標記時只多一次 `Test-Path`。
- **`lab -Report`** 逐步對帳：
  - hook 有沒有被叫：檔寫了卻沒被叫，代表 `hooks.json` 的 matcher 漏了那種寫法；
  - exit 對不對；
  - 理由有沒有交到模型手上：transcript 找得到那段理由，或模型照理由改完又寫了一次；
  - payload 欄位跟 0.154.0 實測差在哪、哪支逼近 timeout、跑的是專案 hooks 還是 managed hooks。
  - 全部通過且 Codex 比 `VerifiedCodexVersion` 新時，提示維護者可以推版本。`lab -Remove` 停止記錄。
- **沒有的**：lab 不替你決定在哪台機器跑。組織政策只允許管理員部署的 hooks 時，在公司電腦上另開環境就是繞過政策；請用不受公司管理的 lab 機，或請管理員只在 lab 機部署 managed hooks。

## 從 v4.29.0 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。**組織政策只允許管理員部署的 hooks、管理員又不部署 `managed-hooks` 的人**：升級後跑一次 `sdlc.ps1 git-hooks`。

那種環境 Codex 裡一條 hook 都不會跑。以前唯一的補位是 ⑥ 的 `delivery-check`，而它也是 orchestrator 自己叫的。這個政策管的是 Codex，管不到 git。

- **新增 `sdlc.ps1 git-hooks`**：工作區每個 repo 裝一個 `pre-commit`，放在 git 自己的 hooks 目錄（每份 clone 各一份、不進版控）。commit 前跑新的 `.codex/scripts/commit-check.ps1`：
  - staged 的 `bdd-docs/` 檔跑殘留掃描；
  - 其餘的檔跑 `rules.json` 的 block 規則；
  - 有 production 程式碼就 build（不去抖）。
  - repo 已經有自己的 `pre-commit`、或設了 `core.hooksPath`（husky、公司統一的 hooks）時一個字都不動，給要自己加的那一行。`-Remove` 拿掉。
- **CI 也能跑**：`commit-check -Base origin/main` 查這個分支改過的檔。本機的 `git commit --no-verify` 跳得過，CI 跳不過。
- **委派前的 `handoff-lint` 沒有機械替代**：委派的內容不落地、不經過 git。`git-hooks` 寫 `bdd-docs/.cache/no-codex-hooks`，AGENTS.md 叫 orchestrator 看到它就在每次委派前自己跑 `handoff-lint -SelfCheck`。檢查跟 hook 一樣，修正輪的帳照記，修正輪那一行印在 stdout。**這一道是榮譽制。**
- **`doctor`**：報 `git-hooks` 的狀態（`data.gitHooks`）；政策只允許 managed 時指向 `git-hooks`。
- 其他：`build-check` 多一個 `-Path`。`delivery-check` 的殘留類別以前印成空白，已修正。
- **沒有的**：
  - 審核紀錄「上一份的 [必修] 有沒有交代」與審核快照仍要 Codex hooks。
  - 回饋的時間點從寫檔當下退到 commit 前，錯的東西晚一點才看到。
  - 掃的是工作區的內容；stage 之後又改過的檔會列出來提醒。

## 從 v4.28.0 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。**跑到一半、驗收層是 UI 的需求**：`spec.md` 要補一行「驗收方式」並跟使用者確認，否則 `delivery-check` 不放行（建議先把手上的需求跑完再升）。

UI 一定要有驗收，**而且用什麼驗要在 ③ 就定下來**。以前 spec 只寫「驗收層：UI（瀏覽器）」，用哪個工具、跑哪幾個瀏覽器、什麼尺寸、後端接真的還是替身都沒寫；交了 Vitest 的結果冒充瀏覽器層，也只能靠 reviewer 肉眼發現。

- **`spec.md` 新增「驗收方式」**：驗收層是 UI 時，在它底下寫 `驗收方式：{工具}｜{瀏覽器／project}｜{尺寸或輸入方式}｜後端：{真實／替身（依據）}`，③ 一起確認。寫法見 `gherkin-authoring` 與 README 的「UI 驗收方式」。
- **`gherkin-check` 第 6 項（`delivery-check` 跟著擋）**：
  - 沒寫、少欄、第四欄沒講真實或替身、瀏覽器層寫了元件測試工具、Playwright 沒寫 project → 違規。
  - Playwright：這次迭代的每條 scenario，在宣告的**每一個** project 都要有通過的測試。JUnit 的 `testsuite hostname` 就是 project 名稱（`@playwright/test` 1.65 ＋ playwright-bdd 實測，自訂名稱照寫）。
  - Vitest：對到的測試要出自 Vitest 的 JUnit（根節點 `name="vitest tests"`，vitest 5.1 ＋ quickpickle 實測）。
  - 其他工具（Cypress 等）不擋，OK 訊息會寫「交給 reviewer 對」。
- **角色**：sa-analyst 列出既有工具與 project 名稱；implementer 照驗收方式跑、做不到回 `blocked`；reviewer 對尺寸／輸入與後端那兩欄。
- **沒做的**：不要求 ⑤ 之後重跑、不強制保存 trace／video。結果檔過期本來就由第 5 項擋。
- **限制**：JUnit 看不出測試有沒有真的開頁面；Vitest 改了 `suiteName` 會被誤判成不是 Vitest。

## 從 v4.27.0 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。**只用 VS Code 的 Codex chat、從沒看過「Hooks need review」的人**：升級後跑一次 `sdlc.ps1 trust-hooks`（或在 extension 按「在 Codex 信任 hooks」）—— 你的強制層多半從裝好起就沒跑過。

修使用者回報：**VS Code 的 Codex chat 不會出現「Hooks need review」**，而沒信任的 hook 一條都不跑、也不提示。以前唯一的修法是「在終端機開 codex 按 Trust all」，只用 chat 的人不知道要這樣做。

- **新增 `sdlc.ps1 trust-hooks`**：用 Codex 自己的 app-server 寫信任（0.162.1 實測）。
  - 專案本身沒信任時（`hooks/list` 列不出這個專案的 hooks），先寫 `projects.<專案>.trust_level = "trusted"`。
  - 每一條用 `hooks/list` 回的 `key` 與 `currentHash` 寫 `hooks.state.<key>.trusted_hash`。雜湊不自己算，`config.toml` 也不自己改，跟在終端機按 Trust all 寫的是同一個地方、同一個值。
  - 寫完再問 Codex 一次，每一條都回 `trusted` 才算成功。
  - **只信任這套工作流自己的那幾條**：Codex 列出來的指令要逐字是 `hooks.json` 出貨的寫法、指向 `.codex/scripts` 底下的四支腳本。你自己加的、指令被改過的一條都不碰；在 Codex 裡被停用的不替你打開。
  - 寫之前列出會寫什麼，要你確認（`-Yes` 略過）。
  - 用真的 `codex exec` 接假模型驗過：這樣信任之後，PostToolUse 的 `dlp-gate`／`guideline-gate` 真的跑了；只信任資料夾的對照組一條都沒跑。
- **`install`／`update -TrustHooks`**：裝完、升級完順便信任。`hooks.json` 這次沒換也照跑（已經信任的只問一次）。信任沒成不會讓 install／update 失敗，結果在 `data.trust`。
- **`PATH` 上沒有 `codex`**（只用 VS Code chat 的人）時，`trust-hooks` 與 `doctor -CheckHookTrust` 會再找 OpenAI VS Code 擴充（`openai.chatgpt`）內附的 `codex`。都找不到就要 `-CodexPath`。
- **VS Code extension**：
  - 安裝與升級的確認框寫明會信任 hooks，並帶 `-TrustHooks`（發佈物 4.28.0 以上才帶，舊的 `sdlc.ps1` 不認得這個參數）。
  - 新指令「在 Codex 信任 hooks」（`codexSdlc.trustHooks`）。側欄「hooks 沒在跑」那一條有這顆按鈕。
  - 背景健檢照舊**不**問 Codex 的信任狀態（4.10.0 的決定不變）。改的是「沒在跑」之後終於有按得下去的修法。
- `doctor`、`install` 的提示改成指向 `trust-hooks`。
- **沒驗的**：OpenAI 的 VS Code 擴充是不是讀同一份 `~/.codex/config.toml`、它內附 `codex` 的實際位置。這台機器沒裝那個擴充，要看什麼記在 `docs/maintainers.md`。

## 從 v4.26.0 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。

修兩個使用者回報：**資料庫結構沒經過確認就被做出來**，以及**改既有功能時沒先講要改哪裡就動手**。

- **資料表設計寫成文件，③ 一起確認。** 以前 ② 的做法只列「動到哪幾張表」，表長什麼樣是 ④ 的 `implementer` 自己決定，使用者要到交付才看得到。`contract` 模式寫得出 DDL，但流程裡沒有任何一步會叫它。
  - ② 的做法會動 schema（加表、加欄位、改型別、索引、約束、view／SP、代碼值）時，`sa-analyst` **在同一次分析裡**把每個這種做法的資料表設計寫進 `bdd-docs/{feature-id}/data-model.md`：新增與修改的表、欄位、型別與長度、可空、預設、鍵、索引、關聯圖、既有資料怎麼辦、照哪個慣例（格式見 skill `er-modeling`，整份改寫）。分析做完（`completed`）也寫。
  - ③ 把選定做法那一節的表格貼出來問。你改欄位細節（名稱、型別、長度、可空、預設、索引），orchestrator 照改；改結構（拆表、併表）等於換做法，交回 `sa-analyst` 重排。也可以直接改那個檔，說一聲就好。換了做法，表格跟著換。
  - `spec.md` 只寫一行指向（不抄表格）；你核准的是 `spec.md` 加上它指到的那一節。
  - `implementer` 照那一節建表，不自己設計，要偏離就回 `blocked`；`spec.md` 沒指 `data-model.md` 就不加表、不加欄位。`reviewer` 拿 migration／ORM model 逐欄比，對不上是必修。
  - `contract` 模式只剩 API／event 給外部消費者；DB 物件本身有外部消費者時，契約只寫破壞性變更那一節，表格指回 `data-model.md`。
- **改動範圍先確認，再動手。**
  - `sa-analyst` 多回一節「既有行為會變的」（改前，附檔:行 → 改後）；每個做法多「連帶影響」（要改的方法、SP、表、設定還有誰在用，只查直接呼叫端）與「既有測試」（要改期望值或刪掉的），「動到」分開寫「改」與「新增」。
  - `spec.md` 多一節「改動範圍」（skill `spec-authoring`）：既有行為改前 → 改後、會改的既有檔與表、連帶影響、要改的既有測試、不動。③ 原樣列出來問「範圍這樣對嗎」，不標建議 —— 範圍是工作流自己列的，標了等於自己替自己放行。純重構也寫，重構改的全是既有檔。
  - `implementer` 要改範圍外的既有檔、既有行為或既有測試 → **改之前**回 `partial`，你同意了才補進範圍、交回給它。以前是「比 spec 大很多」才停，小一點的就直接改了。只多一行接線（DI 註冊、路由、import）不算，回報時列出來。
  - `reviewer` 拿 `git diff` 對照「改動範圍」：範圍外的改動是必修，事後在回報裡講了也一樣。
  - **「簡單的事自己做」也一樣**：改的是既有的東西、而你沒講到只剩一種改法（不只一處、哪一處是它找的、會連帶改到別處）→ 先列檔:行、改前 → 改後、連帶影響，問一次再改。判準多了「不動 schema 與對外介面」，範例拿掉「加一個沒有分支的欄位」（那常常就是加一個資料表欄位）。
  - **bug 分支（症狀清楚、原因不明）**：②′ 建好會紅的測試後，接著找原因、提出修法，**但不改程式**；③ 連同修法的改動範圍一起確認；④ 交回同一個 `implementer` 修（`send_input`，不用重新冷啟動）。②′ 沒找到原因時，它在 ④ 改程式之前會先回來問。
- `agent-lint` 檢查 6 多綁一個產物：`data-model.md` 要在 `sa-analyst`、orchestrator、`implementer`、`reviewer` 四方都提到，漏一方就紅（附 fixture 測試）。
- `AGENTS.md` 從 25,094 增加到約 27,300 bytes（以 CRLF 計，門檻 28,672）—— 下一次加規則前要先瘦身。

## 從 v4.25.1 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任（改的是 hook 腳本的內容）。

- **支援「組織政策只允許管理員部署的 hooks」。** 政策設了 `allow_managed_hooks_only` 時，專案的 `hooks.json` 一律被略過，不會出現「Hooks need review」。以前整個強制層靜默不跑，`doctor` 還叫你去按一個不存在的按鈕。
  - **給管理員的部署包**：`sdlc.ps1 managed-hooks -OutDir <資料夾>`（`-ManagedDir` 指定 `windows_managed_dir`，預設 `C:\enterprise\hooks`）產出兩樣東西：
    - 腳本目錄：四支 hook、殘留掃描、`lib/`、`VERSION`；
    - `requirements.toml` 的 `[[hooks.*]]` 片段：從 `hooks.json` 產生，指令帶 `-Managed` 與絕對路徑。

    管理員派送腳本、併入片段後，hooks 由政策直接信任。
  - **沒裝工作流的 repo 一律放行。** managed hooks 對這台機器的每一個 Codex session 都會叫；四支 hook 帶 `-Managed` 時，沒有 `.codex/bdd-workflow/bdd-workflow-version.json` 的 repo 直接放行，不會擋別的 repo 的委派、也不會拿它的檔去 build。
  - **部署之前的最後一道**：`delivery-check` 在交付前補跑殘留掃描（這個 feature 的 `bdd-docs/` 產出）與規範的 `block` 規則（工作區每個 repo 改過或新增的檔）。hooks 有在跑時這兩項本來就是綠的。委派前的 handoff 檢查與審核紀錄的檢查沒有替代，要部署 managed hooks 才回得來。
  - **`doctor` 認得政策**：讀得到 `%ProgramData%\OpenAI\Codex\requirements.toml` 時直接講是政策，指向 `managed-hooks`；`-CheckHookTrust` 認得 managed 的四支，並比對部署的 `VERSION` 與專案版本。雲端下發的政策讀不到。

## 從 v4.25.0 升上來

**升級動作：跑 `update` 就好。** 只改文件，`hooks.json` 沒有改。

- README 改寫為正式、精簡的版本，新增「前後端分離」一節：工作流不規定前後端先後，請於需求開頭指明同一行為先做後端 API、再做畫面；API 另有外部消費者或前後端由不同人員開發時，才先產出 API 規格。
- `guidelines/README.md` 一併精簡；未修改過的會換成新版。

## 從 v4.24.0 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任（改的是 hook 腳本的內容）。repo 索引會自動重建一次（schema 7）。

- **支援「前後端各一個 repo、工作流裝在共同的上層目錄」。** 例如 `workspace/backend`、`workspace/frontend` 各自是 git repo，`AGENTS.md`、`.codex/`、`bdd-docs/` 在 `workspace/`。一份 `spec.md` 可以同時寫後端 API 與畫面，前端替身的來源直接指向 `backend/` 裡的程式碼或 API 文件。`codex` 要在 `workspace/` 啟動。以前這個結構有兩個問題，都不報錯：
  - **後端每改一次就被擋。** 索引的後端指令（`dotnet build`、`mvn compile`）沒說要在哪個目錄跑，`build-check` 在根目錄跑，每次都是「這裡沒有專案檔」（MSB1003）。現在後端不在根目錄時，`commands` 帶 `working-dir`，`build-check` 進那個目錄 build，wrapper（`mvnw`、`gradlew`）也在那裡找。solution 放在 `src/` 底下的單一 repo 也一樣受惠。索引不在時的退化偵測同理，而且認得 `.slnx` 了。
  - **靠 git 的檢查悄悄沒查。** 在根目錄跑 git 不是失敗（根目錄不是 repo），就是看不進巢狀 repo。現在都改成對檔案所在的那個 repo 跑：
    - `gherkin-check` 的「既有 scenario 沒被刪、step 措辭沒被改」——以前這道保護 QA 自動化的檢查直接跳過；
    - `gherkin-check` 的「結果檔比改過的檔新」會看每個 repo，後端改過之後的舊結果檔會被擋；
    - `delivery-check` 找得到巢狀 repo 裡的 `.feature`（以前是 `feature-not-found`，⑥ 交不出去）；
    - `impact-scope` 每個 repo 各 grep 一次（以前根目錄是 repo 時，巢狀 repo 的檔一個都排不進來）；
    - 系統地圖的檔頭每個 repo 各記一個 sha（`<!-- git-sha: backend=… frontend=… -->`），`-StatusOnly` 的 `head_header` 直接給出該寫的那一行。以前整份地圖每次都判待驗證，`sa-analyst` 每次都得重查。舊的單一 sha 檔頭照樣能讀：巢狀 repo 的節判過期、列在 `no_sha`，重查一次後檔頭就換成新寫法。

## 從 v4.23.0 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任（改的是 hook 腳本的內容）。

- **⑥ 交付前有一道總檢查。** 以前 ⑥ 全靠 orchestrator 記得：把好幾輪子代理的回傳拼成殘留風險，沒有任何東西核對；最後一輪修正之後有沒有重跑測試，也沒人看。現在它寫完 `spec.md` 的「交付」一節後跑一次 `delivery-check.ps1`，過了才回報交付：
  - 審核是 PASS；是 FAIL（你在修正輪上限接受了這一版）時，每一項必修都寫進了殘留風險；
  - `gherkin-check` 帶最後的結果檔通過 —— 結果檔比改過的檔舊就擋；
  - 「交付」一節有殘留風險那一行，而且提到每一條 `@manual` 的 scenario、每一項「接受不修」的必修（含早幾輪接受、只留在審核快照裡的）。

  沒過的每一項附修法；收據有界，每一項最多列 5 筆、其餘給數量。「外部來源只用替身驗過」只在 `implementer` 的回傳裡、不在磁碟上，這支看不到，通過時會提醒一句。
- **同一個檔的必修修了兩輪還在，第三輪擋下、交回你決定。** 輪數上限數的是整個迴圈；卡住的往往是其中一項，同一個方向修第三次只是多付一輪。
  - 修過一次還在：`reviewer` 在那一項底下寫「上一輪也是必修：{上一輪的修法為什麼沒擋住}」，`implementer` 換做法，不沿同一個方向再修。
  - 修過兩次還在：`handoff-lint` 擋下那一輪（`review-item-stuck`），orchestrator 問你要換做法、接受不修，還是再修一輪。你選再修，它才會放行。
  - 帳記在 `bdd-docs/{feature-id}/reviews/fix-rounds.json`，可刪（刪了只是不再判這一項）。對應只看檔：同一個檔、不同的問題也算連續，代價是多問你一次。
- **修正：這次迭代標 `@manual` 的 scenario 不再被 `gherkin-check` 判「找不到測試」。** 以前只豁免前幾次迭代的；`implementer` 照規則把 QA 手動測的標 `@manual`，反而被擋。現在不分哪一次都不要求測試（有測試就要通過），而 `delivery-check` 核對它們都以「待人工驗證」寫進了交付。
- **`AGENTS.md` 再瘦身**：「症狀清楚、原因不明」分支搬進新 skill `bug-branch`，「切片與沿用」的寫法搬進 `spec-authoring`；`AGENTS.md` 只留觸發條件與最不能漏的那條（測試紅之前不得把原 spec 交給 `implementer`）。加了上面兩條規則之後，仍從 26,112 降到 24,996 bytes（以 CRLF 計）。
- 三件都借自 [archify](https://github.com/tt-a1i/archify)（`finalize` 一次串起所有關卡、回一份有界的收據；同一個問題修兩次還在就停下回報；`SKILL.md` 只當路由、分支規則觸發才讀）。
- **前端開發**：各 agent 碰到前端時，知道要看什麼、怎麼驗收。
  - `spec.md` 的驗收層可以寫 **UI（元件）** 或 **UI（瀏覽器）**。元件測試要渲染真實元件、透過控制項操作、斷言畫面；跨頁流程、路由與版面在瀏覽器層驗。只測內部方法、mock 掉受測互動、只靠 snapshot，都不算 UI 驗收（skill `gherkin-authoring`）。
  - ① 會依這次流程對照載入、空資料、送出期間、錯誤恢復與檢視尺寸。這只是條件式提醒，不另開問卷（skill `requirement-gap-analysis`）。
  - `sa-analyst` 盤點元件、路由、狀態管理與 API client；`implementer` 沿用既有的工具與框架；`reviewer` 核對狀態、表單、鍵盤與焦點，以及驗收層。
  - 新增範例規範 `guidelines/frontend.md`，是**選用檔**：沒有前端的專案可以刪掉，缺它時 `doctor` 只給提示、不報錯。**已安裝的專案不會自動拿到**（`guidelines/` 升級不碰），要的話從發行包的 `guidelines/frontend.md` 複製一份改寫。
- **工具認得 Node／TypeScript 專案（`package.json`）。** 以前 repo 索引、`build-check`、`doctor` 只認 .NET 和 Java。前端專案的索引永遠是「語言 unknown、沒有指令」，存檔後也沒有任何編譯檢查。
  - **repo 索引**（index schema 升到 6，舊索引會重建一次）：認得套件管理器（npm／pnpm／yarn／bun）。指令優先用專案自己的 script，型別檢查、測試、只跑幾個測試、JUnit 結果檔都給。測試框架分成單元、元件、瀏覽器、BDD 幾類記錄。TS／JS 的 export、元件（`.tsx`、`.vue`、`.svelte`）、class 方法與 Angular／Nest 的 DI 都會進索引；Next／Nuxt／SvelteKit 的頁面算進入點。
  - **前後端放在同一個 repo**（例如 ASP.NET 加 SPA）：後端照舊是主語言，前端的資訊在 `node-packages`，每個 `package.json` 一份，指令要在它的 `working-dir` 下跑。
  - **只認 `package.json`，不數 `.js` 檔。** `wwwroot/lib` 底下的 jquery.js 之類的第三方檔，不會讓 .NET 專案被判成前端，也不會排進 `impact-scope` 的候選。
  - **`build-check` 存檔後跑型別檢查**，每個套件各跑各的。哪一個指令依序決定：
    1. 專案自己的 `typecheck` 類 script；
    2. 沒有的話，用 build script 開頭那段 `tsc`（例如 Vite 範本的 `tsc -b && vite build`），後面的打包不跑；
    3. 再沒有，就跑 `tsc --noEmit`。
    
    以下情況不跑也不擋：tsconfig 是 solution-style（`tsc --noEmit` 在它上面什麼都不查，跑了永遠綠）、依賴沒裝、改的是測試檔或 `.js`。
  - **還沒有 BDD 套件時建議加哪個**：跟著專案已經在用的 runner 走。瀏覽器層用 Playwright 的就加 `playwright-bdd`；元件層用 Vitest 的加 `quickpickle`，用 Jest 的加 `jest-cucumber`；都沒有才加 `@cucumber/cucumber`。
  - **`gherkin-check` 對得上 JS runner 的測試名稱。** 各家都會把 feature 名稱接在 scenario 前面，例如 `訂單取消 › 取消已付款的訂單`。以前一律判「找不到測試」，前端的驗收條件永遠過不了 `gherkin-check`。五家 runner 的名稱格式都是實際跑過抄下來的。
  - **`doctor`** 對前端專案會查 Node.js、lockfile 指定的套件管理器，以及依賴裝了沒；以前只說一句「build-check 空轉」。
  - `guideline-gate` 本來就依 `applies-to` 的 glob 判斷規則套用在哪些檔，不分語言，要擋前端寫法照樣寫規則就好。附的範例規則只寫了 .NET 和 Java 的。

## 從 v4.22.0 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。

- **③ 先寫好 `spec.md` 再問確認。** 以前是先在對話裡確認做法與驗收條件、之後才補齊 `spec.md` —— 你核准的是對話裡那一版，落檔時被改寫了也沒人再看一眼。現在 `spec.md` 在確認之前就寫好，確認時附 path 與 Gherkin 全文；**你核准的就是落檔的那一版**，核准後只修字。
- **③ 多問一件事：交付範圍。** 做法碰到 repo 以外（外部服務、環境、部署）時，會問要做到哪：
  - 只交程式碼（用替身驗證）；
  - 含整合驗證（哪個環境）；
  - 含部署。

  沒問就自己決定不做，也算越權。③ 核准過的範圍，之後碰那個環境前不再重問。
- **`AGENTS.md` 有三段搬進 skill**：`spec.md` 的寫法（`spec-authoring`）、`sa-analyst` 回 `blocked`／`partial` 之後怎麼接（`sa-result-handling`）、調校（`sdlc-tuning`）。`AGENTS.md` 只留「先讀 skill」與最不能漏的那條（Gherkin 底下的「驗收層」、live DB 要先批准），從 28,527 降到 26,112 bytes，給之後的規則留空間。

## 從 v4.21.0 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。

- **交付時的剩餘風險寫進 `spec.md`。** 以前 ⑥ 只在對話裡講，對話一關就沒了 —— 之後接上真的外部 API、或修這塊的 bug 時，沒有人知道當初哪裡沒驗到。現在 ⑥ 在 `spec.md` 尾端加一節 `## 交付 —— {日期}`，寫怎麼驗的與剩餘風險（沒有就寫「無」）：
  - 只用替身驗過的外部來源，以及替身照的是文件、樣本還是猜的；
  - 標 `@manual`、要人工驗證的 scenario（`implementer` 現在會逐條回報）；
  - 沒修的必修：`reviewer` 接受不修的（現在會出現在它的回傳裡，以前只寫在 `review.md`），以及你接受的 FAIL。

  之後修這塊的 bug，回查原需求時會連「交付」一起讀；`sa-analyst` 讀到既有需求的「交付」，做法碰到同一處就寫進那個做法的風險。
- **系統地圖的來源寫錯時，那一節不再一直被採信。** `project-map.md` 每一節靠「來源」判斷過期了沒；來源指到不存在的 path（只寫檔名、拼錯、大小寫不符）時，git 回的結果跟「沒變」一模一樣，那一節就永遠被當成最新的。現在找不到的來源列在 `missing`、那一節判為過期，`sa-analyst` 重查時把來源改對。
- 兩件都借自 [LLM Wiki](https://github.com/nashsu/llm_wiki)（好答案要歸檔、健檢裡的死連結）。`AGENTS.md` 在 ⑥ 加了一段（仍在 28 KiB 門檻內）。

## 從 v4.20.0 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任（改的是 hook 腳本的內容）。

- **上一輪的 [必修] 不能無聲消失。** reviewer 每輪整份覆寫 `review.md`：上一輪的某項必修這一輪沒再提，就分不出是修好了還是忘了看，而 PASS 正是從那裡漏出去的。現在 `dlp-gate` 會拿上一份 `review.md` 來比，上一份的每一項 [必修]，新的這份必須二選一：
  - 照樣列成 [必修]（同一個檔即可，行號與措辭可以變）；
  - 或寫進新的一節「上一輪必修的交代」：`- {檔:行} —— {問題}：已修 —— {證據}`，或 `：接受不修 —— {理由}`。證據與理由不能空。

  少一項就擋下那次寫入並列出是哪幾項。`bdd-docs/.dlp-disabled` 存在、或 hooks 沒信任時不檢查。
- **逐條通過擴大到整份 `.feature`。** 4.20 只驗這次迭代的 scenario；這次改了共用的 step，讓前幾次的 scenario 不再產生測試時，全套照樣綠。`gherkin-check -TestResults` 現在也驗前幾次迭代的 scenario：沒有測試或沒通過都是必修。
  - 所以結果檔要是**全套**測試跑出來的，不能只跑這次那幾條。
  - QA 手動測、本來就沒有自動化的 scenario，標 `@manual` 就不要求有測試。
- 兩件都借自 [REA](https://github.com/morluto/rea)（closure history、完成範圍包含相依的部分）。`AGENTS.md` 沒有加任何規則。
- README（根目錄、VS Code extension、`guidelines/`）與 `guidelines-guide.md` 改寫為正式、精簡的版本；未修改過的 `guidelines/README.md` 於 `update` 時換成新版。

## 從 v4.19.0 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。

- **一條驗收條件要「有測試、測試通過、而且是現在這份程式碼跑出來的」才算完成。** `gherkin-check` 帶 `-TestResults`（TRX 或 JUnit XML）時多驗兩件事，任一不符都是必修：
  - **每一條 scenario 都有通過的測試。** 以前只看結果檔裡 skipped 的總數 —— 某條 scenario 根本沒產生測試（step 沒繫結、`.feature` 沒編進測試專案）時，`dotnet test` 照樣報全部通過。標題與 test 名稱只比字母和數字，Reqnroll 的方法名、xUnit 的原標題、Scenario Outline 的每一列都對得上；「取消訂單」不會拿「取消訂單並退款」的測試充數。
  - **結果檔不能是舊的。** 要比 `.feature` 與 git 工作區裡改過或新增的檔新（`bdd-docs/` 與建置輸出除外）。先跑測試、後改程式留下的結果檔會被擋下來。
  - `implementer` 跑 `gherkin-check` 一律帶最後一次測試的結果檔；`reviewer` 看到它通過就採信綠燈，不重跑測試。
  - 在 Reqnroll 2.2.1（MSTest／xUnit／NUnit）上實跑驗過。Cucumber／JUnit 只用手寫的結果檔驗過 —— 對不上時的症狀是「結果檔裡找不到這條 scenario 的測試」，請回報。
- 想法借自 [REA](https://github.com/morluto/rea) 的 obligation ledger。`AGENTS.md` 沒有加任何規則（只改了標題的版本號）。
- **`guidelines/` 的使用說明搬進 `.codex/bdd-workflow/guidelines-guide.md`，以後跟著 `update` 走。** 以前說明寫在 `guidelines/README.md`，而 `guidelines/` 是你的、升級不碰 —— 所以 4.19.0 加的「從審核歸納規範」到不了任何已安裝的專案，之後改的說明也一樣。
  - `guidelines/README.md` 縮成一頁指標。你那份**跟某一版原廠一字不差**（沒改過）時，`update`／`install` 會換成新版；**改過就一個字都不動**，`doctor` 會提一次說明搬去哪（`readme-custom`，info）。
  - 規範檔（`api.md`、`sql.md`、`coding.md`、`testing.md`、`rules.json`）照舊不碰。

## 從 v4.18.0 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任（改的是 hook 腳本的內容）。VS Code extension 換成這一版的 `.vsix`，狀態列才看得到「hooks 沒在跑」。

- **看得見 hooks 沒在跑。** Codex 沒信任 hooks、`hooks.json` 改過待重新審核，或叫不起 `pwsh` 時，強制層一條都不會跑，而且沒有任何提示。以前要知道，只能在終端機跑 `doctor -CheckHookTrust`（要另外叫起 Codex，最久 15 秒），VS Code 裡完全看不到。現在每支 hook 被 Codex 叫的時候會留一個心跳檔（`bdd-docs/.cache/hooks/`），`doctor` 拿它跟 agent 寫的產出比：
  - agent 寫了地圖、分析、現況、審核、DB 證據或契約，之後卻沒有任何一支 hook 跑 → `doctor` 紅「hooks 好像沒在跑」，說去哪裡信任；VS Code 狀態列紅「hooks 沒在跑」。
  - 只讀檔案的修改時間、不叫 Codex，所以 VS Code 的背景健檢每次都會看。agent 寫完那幾種產出後，extension 會在兩分半後再健檢一次。
  - 不會誤報的情況：`spec.md` 不算（你可能在編輯器裡改它）；升級前寫的舊產出不算；剛寫的兩分鐘內不下結論。手動改了那幾種檔也可能讓它喊，訊息裡有說。
  - 在 Codex 0.154.0 與 0.164.0 上用本機的假模型實測過：沒信任時 agent 照樣寫檔、心跳一個都沒有，兩分鐘後 `doctor` 紅（跟 `-CheckHookTrust` 問 Codex 的結果一致）；信任後三支 PostToolUse hook 都留了心跳、`doctor` 報有在跑，審核快照也留了。
- **審核一再抓到的錯，可以往前移成規範。**
  - **每一輪審核都會留一份快照**：`bdd-docs/{feature-id}/reviews/`。`review.md` 每輪整份覆寫，以前 PASS 之後，前幾輪已經修掉的 [必修] 就找不到了。掃出敏感資料的那一份不留。
  - **新指令 `sdlc.ps1 learn`**：列出每個需求、每一輪的審核發現（同一需求內去重，數出現在幾輪）。只讀、一個字都不寫。
  - **新 skill `review-learning`**：在 Codex 裡說「把審核一再抓到的問題整理成規範」，它會把出現在兩個以上需求的同一類問題歸在一起，判得出對錯的起草成 `guidelines/rules.json` 的一條（先 `warn`，寫進去之前驗過規則檔、也掃過一次現有程式碼看有沒有誤判），要判斷的起草成 `guidelines/*.md` 的一行，一類一題問你，你點頭的才寫進去。之後同一類錯在寫檔當下就被 `guideline-gate` 擋下，或 `implementer` 動手前就讀到，不用等到 ⑤ 再多跑一輪。
  - v4.19.0 以前跑的需求沒有快照，`learn` 只看得到最後一輪。
- **`update` 會補上空的 `update.source`。** 發佈物還沒填來源時裝的專案，`sdlc.config.json` 的 `update.source` 是空的，以前之後怎麼升級都一直空著 —— 永遠查不到新版，VS Code 也看不到有新版。現在 `update` 遇到空的就從新發佈物補上；你自己填過的值不動。
- **在 zh-TW（cp950）的 Windows 上，中文輸出不再變亂碼。** `repo-index`、`impact-scope`、`sql-scan`、`dlp-residual-scan`、`pack` 與測試執行器補上其他腳本都有的「標準 I/O」（被程式呼叫時一律 UTF-8）；`gherkin-check` 讀 git 舊版內容時改用 UTF-8 解碼 —— 以前中文的 scenario 標題解出來是亂碼，每一條既有 scenario 都像被刪掉。對維護者：完整測試在這類機器上原本約有 100 條假失敗，`pack` 會因此拒絕出貨。
- `AGENTS.md` 沒有加任何規則（只改了標題的版本號）。

## 從 v4.17.1 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。

- **需求還很空時，會先陪你把主流程寫出來。** 以前 ① 只找「你沒講到的例外」，前提是主流程你已經講完了；需求只有一句「退貨那塊要做一下」時，它不是說「沒發現需求缺口」直接往下，就是請你先自己切小範圍。現在 ① 先看寫不寫得出目標、角色、主流程、要用到的資料與範圍：
  - **寫得出來**：跟以前一樣找缺口。
  - **寫不出來**：先請 `sa-analyst` 看這塊系統現在怎麼做（新的 `mode: survey`），再起草一份主流程給你改。草稿每一行都標明是你說的、系統現況（附檔名與行號），還是假設；只問假設和對不上的地方。最多改三輪，主流程定了才開始找例外。
- **缺口會分輪問。** 答完一輪會再找一次：答案打開了新的前置缺口（例如「能取消，改走退貨」之後才有「運費誰付」），就再問一輪，最多三輪；三輪後還有，會列出剩下的請你決定。以前答完就直接進分析，下一層的缺口沒有地方問。缺口太多（排完依賴仍超過 5 個）時，除了切小範圍、指定先做哪一塊，也可以選「分輪問」。
- **`sa-analyst` 會指出系統裡有、需求沒談到的事**，例如系統有「部分出貨」這個狀態，需求只談到「已出貨」。這些在 ③ 定案時一起問；太多的話，它會建議先回 ① 起草。
- **要用到別的系統的資料、又沒說從哪來時，會先對來源再問你。** 例如「訂單頁加上物流狀態和預計到貨日」：主流程一句話，資料卻在物流商那邊。現在 ① 會列出要用到的每一項資料，請 `sa-analyst` 一項一項對到 repo 裡的來源（表、欄位、既有的 client、設定 key）；對得到的不問，對不到的一次列出來，問你從哪個系統來、誰負責、怎麼拿。建議把 API 文件或一份樣本放進 repo —— 之後的分析、測試替身與審核都照它做。要多新、拿不到時怎麼辦，同一輪一起問。以前沒有任何一步在追資料來源：對不到的不會被列出來，實作就拿替身頂上，測試照樣全綠。
- **交付時會列出只用替身驗過的外部來源**，並寫明替身是照文件、樣本，還是照猜的。要不要接真的驗一次由你決定。
- **新產物 `bdd-docs/{feature-id}/current-state.md`**：只在需求很空、或資料來源不明時才有，記錄這塊系統現在的流程、狀態、規則、角色與資料來源，可以拿去跟同事對焦。
- `AGENTS.md` 多了約 1.2 KB（28,146 bytes，以 CRLF 計），仍在 28 KiB 的檢查門檻內（剩約 0.5 KB）。理由寫在 `docs/design-rationale.md`「例外：需求很空時，先看現況再起草」與「同一版：資料從哪來」。

## 從 v4.17.0 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。

- **確認問題一律編號。** 每題以「第 N 題：」開頭、每個選項以「N-M 」開頭，建議項排第一並標「（建議）」；問之前會提示「可回覆 1-2、2-1，也可直接輸入說明。」所以可以直接回「1-2、2-1」。
- **以前為什麼沒有編號、而且好幾題擠在一題裡。** Codex 的確認工具一次最多 3 題，而需求分析要求一次問完最多 5 題 —— 模型只好把多題用 ①～⑤ 塞進同一題，選項也沒有編號，規則裡從沒要求過。現在超過 3 題就分兩次問、題號接續，仍算同一個確認點。
- 回覆的編號對不上或有歧義時，只重問那一題，不會自己猜。
- **`AGENTS.md` 瘦身到約 26.3 KiB**（原本只差 31 bytes 就碰到 28 KiB 的檢查門檻）。規則都還在，只把解釋性的理由搬進 `docs/design-rationale.md`「v4.17.1 再搬一次」；每次 spawn 也少送約 1.7 KB。

## 從 v4.16.3 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。工作流本身沒有改；VS Code extension 要換成這一版的 `.vsix` 才看得到新的側邊欄。

- **側邊欄分成三塊**：狀態、調校、進階。「進階」放更新、規範、這台機器，預設收合。
- **狀態是一張卡片。** 沒事時只有「一切正常」和兩顆按鈕（健檢、檢查更新）。有事時寫「N 件事要處理」，每一件旁邊就是處理它的按鈕，件數也會顯示在活動列圖示上。新版不算要處理的事，它是卡片下面一顆「升級」膠囊。
- **調校一眼看完。** 每個 agent 一行，左邊的訊號格表示 effort 開多深；點那一行就能改 effort。改了還沒套用的，行尾有 ●，最上面一行是「套用 N 項」，按完會短暫顯示「已套用」。tune 有建議時，那一行有「採用」。
- **顏色收斂。** 正常的項目不再上綠色；只有異常才用紅、黃。待套用、建議和主要按鈕用新的強調色 `codexSdlc.accent`，主題可以覆寫。

## 從 v4.16.2 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。

- **VS Code extension 不再塞在 zip 裡。** 它在發佈頁上是跟 zip 並排的另一個附件 `codex-sdlc-<版本>.vsix`。vsix 本來就內附整份工作流，放進 zip 等於同一份帶兩次；而升級工作流的人多半早就裝好 extension 了。
- **一鍵升級照樣會提示「安裝新版 extension」。** 下載新版時，除了 zip 也會一起下載同版的 `.vsix`。下載不到只是少了這個提示，工作流照常升級。
- `doctor`、`whatsnew`、`install` 裡「怎麼裝 extension」的說明，改成指向發佈頁的 `.vsix` 附件。

給發佈的人：`pack.ps1` 現在產出 `dist/codex-sdlc-<版本>.zip` 與 `dist/codex-sdlc-<版本>.vsix` 兩個檔，**兩個都要上傳成附件**。要像以前一樣讓 zip 帶 `editor/`（給 `install -WithEditor` 用），就加 `-VsixInZip`。

## 從 v4.16 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。

修 4.16.0 的一鍵升級在實際環境卡住的地方：

- **連不到發佈頁，也看得到可以升級。** extension 裡本來就附了一份工作流。現在只要它比專案新，側欄就會顯示「可升級到 X（extension 內附）」，狀態列選單也會有「升級到 X」，點下去不用連網就能升。以前「有新版」只看發佈頁，在內網或離線時，就算裝了新版 extension 也看不到。
- **不會拿到比較舊的版本。** 發佈頁上最新的版本如果比 extension 內附的舊，就不下載，直接用內附的。
- **還在用舊版 extension 的人，會被告知要先換 extension。** 4.16.0 以前的 extension 沒有一鍵升級，點「有新版」只會顯示變更說明。現在那段說明會依你裝的 extension 版本來寫：版本太舊就直接給 `code --install-extension` 的指令。
- **下載失敗時，會講實際原因。** 例如「HTTP 401」，並附上下一步該怎麼做，不再只顯示 `download-failed` 之類的代碼。
- 「立即檢查更新」發現有新版時，通知上會有「升級到 X」按鈕。
- **在 Codex 對話裡也能升級。** 直接說「升級」，Codex 會照新的 skill `sdlc-upgrade` 做：先列出會動哪些檔，等你確認才套用。

給發佈的人：Gitea 或 GitHub 的 release 頁會自動附上 Source code（.zip、.tar.gz），那**不是**發佈物。要把 `pack.ps1` 產出的 `codex-sdlc-<版本>.zip` 上傳成附件，extension 才下載得到。

## 從 v4.15 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。

這應該是最後一次要手動升級。以前 VS Code 只會提示「有新版」，升級得自己去終端機跑；從這一版起可以在 VS Code 裡直接升。

- **一鍵升級**：狀態列選單、側欄的「有新版 X」、`whatsnew` 的通知，都有「升級到 X」。
  - 升級前先列出計畫：哪些檔會改、會加、會刪，hooks 有沒有變。你確認了才動手。
  - 升級完會告訴你備份放在哪裡；hooks 有變的話，提醒你重新信任。
  - 如果發佈物附的 extension 跟你目前裝的版本不同，會提供「安裝新版 extension」，裝完再重新載入。
  - 拿不到新版時會說明原因：發佈頁沒有 `codex-sdlc-<版本>.zip`、連不上、下載失敗、來源寫法不支援，或沒有設定來源。這時也可以改選手上的發佈物來升級。
- **`update -Preview`**：只列計畫，一個檔都不動。終端機裡也能用。
- **降級會標出來**：拿比專案舊的發佈物跑 `update` 時會警告。

給維護這個 repo 的人：`npm test` 現在只跑單元測試（約 12 秒），要跑真的 `sdlc.ps1` 用 `npm run test:integration` 或 `test:all`，`pack.ps1` 跑的是 `test:all`。`run-tests.ps1` 預設平行跑（邏輯核數的一半、最多 4 個 worker），整套從約 22 分鐘降到約 13 分鐘；`-Jobs 1` 會退回依序跑。

## 從 v4.15.0 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。

修 4.15.0 的一個問題：VS Code 裡設定 model 時，看不到這台 Codex 有哪些模型，只有 schema 的範例；狀態列也說「沒對 Codex 驗證」。在終端機跑 `sdlc.ps1 models` 卻是正常的。

- **原因**：extension 在背景叫 `sdlc.ps1` 時沒有 console 視窗，這時 Windows 用系統的舊碼頁（繁中是 950）解讀文字，而 Codex 輸出的是 UTF-8。模型說明裡的 `—`、`“ ”` 被解錯，連帶吃掉引號，整份清單讀不出來。現在一律用 UTF-8 讀 Codex 的輸出。
- **問不到清單時，講清楚是哪一種**：逾時、結束碼不是 0（附上結束碼）、輸出不是 JSON、JSON 裡沒有 models，或版本真的太舊。以前一律說「要 0.154.0 以上」，版本夠新的人也會被叫去升級。

## 從 v4.14 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。

`sdlc.config.json` 是全隊共用的，Codex 卻是各台各裝，而每一版內建的模型清單都不一樣。例如 0.162.1 拿掉了 `gpt-5.2`，多了 `gpt-6-sol`；每個模型能用的 effort 也不同。這一版起，model／effort 能用哪些，一律問**這台實際會跑的 Codex**（`codex debug models`）：

- **新指令 `sdlc.ps1 models`**：列出這台的 Codex 有哪些模型、各支援哪些 effort，以及每個 agent 現在的值在這台會怎樣。
- **`set` 會擋下在這台跑不起來的值**：
  - 這台的 Codex 不認得的模型。
  - agent 實際用的模型不支援的 effort。不擋的話，**子代理會被 Codex 直接拒絕，根本起不來**（實測；頂層對話則是靜默降級）。model 是 `inherit` 時，用主對話的模型判斷：專案或 `~/.codex/config.toml` 的 `model`，沒設就用 Codex 的預設。
- **團隊裡 Codex 版本不一樣時**：`set` 會記下這組值是在哪一版 Codex 上選的（`models-checked-with`）。隊友的 `doctor` 據此告訴他：是他的 Codex 太舊、該升級，還是新版拿掉了那個模型、該換。
- **委派前再判一次**：`handoff-lint` 用 hook 收到的、主對話當下的模型判斷，不是從設定檔推出來的。確定會被拒絕就先擋下，並附上改法。改完直接重新委派即可，不必重開對話（實測：Codex 每次委派都重讀 agent 定義）。
- `doctor` 會把「這台跑不起來」算成問題，VS Code 的狀態列也會變紅。設定面板的 effort 只列出 agent 實際用的模型支援的值，model 的建議清單就是這台 Codex 有的模型。
- 以前每個釘了 model 的 agent 都會被警告「這個 key 沒驗證過」。這一版實測過它確實生效，那句警告拿掉了。
- 找不到 codex（例如只用 IDE 的 Codex 擴充）時，照舊只照 schema 驗，並會說「沒有對 Codex 驗證」。要驗就加 `-CodexPath`。

## 從 v4.13 升上來

**升級動作：跑 `update` 就好。** `hooks.json` 沒有改，不必重新信任。

更新來源不再只認 GitHub。發佈物放在 GitLab 或 Gitea（含自架的）也查得到新版，也能從那裡下載：

- **寫法。** github.com、gitlab.com 直接寫網址。自架的在前面標明是哪一家：`gitea:https://git.example.com/team/codex-sdlc`、`gitlab:https://…`、`github:https://…`（GitHub Enterprise）。光看網域分不出是哪一家，所以要寫明。改法是 `pwsh .codex/scripts/sdlc.ps1 set update.source=gitea:https://…`。VS Code 的 `codexSdlc.releaseSource` 也是同樣的寫法。細節見 README〈升級〉。
- **私有 repo 的 token 放在環境變數 `CODEX_SDLC_TOKEN_<主機>`**，例如 `git.example.com` 用 `CODEX_SDLC_TOKEN_GIT_EXAMPLE_COM`。
  - token 只送往那一台主機。附件轉址到物件儲存時不帶。
  - 不讀 `GITLAB_TOKEN` 這類通用名字，也不寫進任何設定檔：`update.source` 在會進版控的設定檔裡，被改成別的主機，也不會把你的 token 送過去。
- **以前 `https://gitlab.com/…` 會被擋，現在收了。** 沒標明是哪一家的自架網址（`https://git.example.com/…`）照樣擋，訊息會說要怎麼寫。
- **`update` 會順手換掉 4.13 以前收過、現在認不得的 GitHub 寫法。** 例如 `github.com/o/r`、`ssh://git@github.com/o/r.git` 會換成 `https://github.com/o/r`。換不了的原樣留著，`update`、`doctor` 和 VS Code 的設定面板都會提醒；不提醒的話，更新通知會從這一版起悄悄消失。
- 維護者：版本檔的 `source` 寫法認不得時，`pack` 不出貨。

## 從 v4.12 升上來

**要重新信任 hooks。** 升級動作：跑 `update`，然後**在專案裡開一次 `codex`，在「Hooks need review」選 Trust all**，再跑 `doctor -CheckHookTrust` 確認。`hooks.json` 的四條都改了 —— 沒有重新信任之前，強制層一條都不跑，而且不會提示。流程六步、產物路徑、handoff 合約都不變。

這一版讓一個需求更快走完（取捨與量測見 `docs/speedup-plan.md`），hook 與 `AGENTS.md` 的部分用本機的假模型驅動真的 Codex（0.154.0 與 0.162.1）驗過：

- **每次工具呼叫少等約 1–1.5 秒。** hook 不再「Codex 起一個 pwsh、它再起一個 pwsh」，改成直接在 Codex 起的那個裡跑；`dlp-gate` 的殘留掃描也不再另起行程。實測三次工具呼叫 19.1 → 14.5 秒。Codex 讀檔多半也走 shell，所以讀檔也算。
- **`AGENTS.md` 以前有六節從沒被讀到。** Codex 只讀專案 `AGENTS.md` 的前 32 KiB，而 v4.12 的那份將近 40 KB：委派的最後一條、使用者互動（包括「跑 smoke test、碰外部 DB 之前先確認」）、失敗處理、機械強制層、調校與升級、路徑，全部在截斷線之後。這一版縮到約 27.6 KB，規則都還在，理由搬進 `docs/design-rationale.md`。**自己把內容合併進 `AGENTS.md` 的專案**：`doctor` 會在超過 28 KiB 時紅 —— 那段搬到 `~/.codex/AGENTS.md`（另計，不吃這 32 KiB），或在 `~/.codex/config.toml` 調高 `project_doc_max_bytes`。
- **讀舊檔不會再被擋。** 以前 agent 用 shell 讀一個不合團隊新規範的舊檔（例如含 `WITH (NOLOCK)` 的舊 SQL），`guideline-gate` 就擋下來、叫它「現在就改掉」，而且讀到的內容被阻斷訊息蓋掉。現在只掃這次真的寫到的檔。
- **④ 不會再測到舊的 DLL，紅綠迴圈也快很多。** .NET 專案的測試指令不再帶 `--no-build`；`implementer` 在紅綠迴圈只跑這次寫的測試，交付前跑一次全套；`reviewer` 有證據就不重跑全套。改測試檔不再觸發 `build-check`（以前 test-first 的紅燈期間，每個 patch 都在 build 整個 solution）。
- **② 的固定步驟變便宜。** `repo-index -StatusOnly` 一次回地圖每一節過期了沒、跨需求的 DB 證據與舊系統 SQL 清單（`sa-analyst` 以前要自己跑十幾次 git）；目錄樹只走一次（這個 repo 6.6 → 1.9 秒）；索引只重讀變動的檔；`impact-scope` 先用 `git grep` 篩（5.1 → 2.8 秒），候選檔直接帶著它實作了什麼、在哪裡被註冊。`implementer`／`reviewer` 改讀很小的 `index-digest.json`，不再讀近 1 MB 的 `index.json`。**索引會自動重建一次，升級後第一次的 ② 會慢一點。** `.slnx`（.NET 9 起 `dotnet new sln` 的預設）也認得了。
- **少一輪修正：`.feature` 的逐字檢查改成機械的。** 新增 `.codex/scripts/gherkin-check.ps1`：步驟有沒有逐字照抄 `spec.md`、既有的 scenario 與 step 措辭有沒有被刪改、有沒有被略過的 scenario。`implementer` 交付前跑，`reviewer` 拿它當結論，不再逐字人工比對。QA 也可以自己跑：`pwsh .codex/scripts/gherkin-check.ps1 -Feature <檔>`。
- **修正輪交回原本寫程式的那個 `implementer`**（`send_input`），不再每一輪新開一個從頭讀起：它記得自己寫了什麼，每一輪省一次冷啟動。審核仍然每次新開（獨立性就是它存在的理由）。`handoff-lint` 也檢查這種訊息，修正輪上限照樣擋得住；沒帶 `mode:` 的追問只查長度與禁用內容。
- **用完的子代理會被關掉。** Codex 0.162 實測：做完的子代理不會自己關，而且一直佔著同時開啟的名額（5 個），佔滿之後再開會失敗（`agent thread limit reached`）—— v4.12 的流程跑到第一輪修正就可能撞到。現在主對話用完就 `close_agent`，撞到上限時先關，而不是當成工具壞了。
- **修正輪拿得到審核的完整發現。** 以前 reviewer 的必修清單只能由主對話壓進 300 字的委派摘要轉給修正的 `implementer`，項目一多就被挑掉幾項、下一輪再 FAIL。現在 reviewer 把發現全文寫進 `bdd-docs/{feature-id}/review.md`（每次審核整份覆寫），修正輪與下一輪審核都直接讀它。
- `sa-analyst` 讀到上限、回「還沒做完」而且沒有要問你的事時，會自動再跑一次，第二次才問你。

## 從 v4.11 升上來

**非破壞性** —— 流程六步、產物路徑、handoff 合約、hooks 都沒動（不必重新信任）。升級動作：跑 `update`，然後照最後一條處理一次 `project-map.md`。這一版修的是「舊專案裡被註解掉的東西被當成現況」：

- **索引不再收註解掉的東西。** `//services.AddScoped<IFoo, OldFoo>()`、用 `/* */` 包起來的整個舊類別、`#if false` 裡的方法、csproj 裡註解掉的 `<PackageReference>`，以前都會進 `index.json` —— 而 `sa-analyst` 被要求「索引查得到就直接採用、不必開檔」，停用的舊實作因此會被當成現役的擴充點。Java 同一個檔前面有註解掉的舊 `@Service` 類別時，DI 註冊以前會記到舊類別名下，現役的那個反而像沒註冊。索引會自動重建一次，升級後第一次的 ② 會慢一點；註解很多的專案，重建索引約多兩成時間。
- **`impact-scope` 的內容命中只算程式碼。** 只在註解、TODO 或註解掉的舊碼裡提到關鍵字的檔不再加分 —— 它們以前會佔掉前幾名的閱讀名額。
- **`sql-scan` 會標出註解裡的命中。** SP 裡被 `/* */` 或 `--` 拿掉的舊規則照樣報（重構時「是刻意拿掉的嗎」本身是線索），但標 `commented: true`，不算進 `signal-count`／`by_construct`，摘要多一個 `commented_count`。以前只看那一行，看不出它在註解裡。
- **`sa-analyst` 多一條規則**：註解掉的程式碼、TODO、跟程式碼對不上的註解都不是現況，只進「風險與待確認」，而且寫成可以直接問你的問題；③ 定案時會一起問你那段舊規則要不要搬回來。
- 只認字面上的 `#if false`／`#if true`；`#if 某符號` 有沒有編進去要看專案檔，原樣留著，由 `sa-analyst` 判斷。
- **已經在用的專案：把 `bdd-docs/project-map.md` 檔頭那行 `<!-- git-sha: … -->` 刪掉。** 那份地圖可能是從舊索引推出來的，而它的失效檢查只看來源檔有沒有改過 —— 從沒改過的檔推出的錯結論，永遠不會被重查。拿掉那一行，`sa-analyst` 會把整份地圖當成待驗證（只當線索、不當證據），下一次 ② 重查時順手更正。

## 從 v4.10 升上來

**非破壞性** —— 流程六步、產物路徑、handoff 合約、hooks 都沒動（不必重新信任）。升級動作：跑 `update`，並換上這一版附的 vsix（舊的 extension 讀不到新增的那一段，不會壞，只是不顯示）。這一版補的是「開發前就知道缺什麼」，取捨見 `docs/dependency-preflight-plan.md`：

- **`doctor` 多一段「環境」**：git、Codex 的版本、專案用得到的 .NET SDK（照 `global.json`）、JDK、Maven／Gradle。**只說缺什麼、會壞在哪一步、去哪裡裝，不會替你裝。** 缺的算問題 —— doctor 紅，VS Code 的狀態列也紅。
- **升級完 doctor 可能第一次就紅。** 最常見的是 PATH 上找不到 git。那是真的問題：⑤ 檢查既有 scenario 有沒有被刪靠的就是它（怎麼修見 README 的「疑難排解」）。
- **doctor 現在預設會跑一次 `codex --version`**（不連網、毫秒級），用來判「Codex 比實測過的版本舊」。問信任狀態的 `codex app-server` 照舊要加 `-CheckHookTrust` 才會起。
- **Java 專案自帶的 `mvnw`／`gradlew` 現在會被用上**：④ 的 build／test 指令與 build-check 都改用它。以前只有 wrapper、沒裝全域 Maven 的機器上，④ 的測試指令根本跑不起來。索引會自動重建一次，所以升級後第一次的 ② 會慢一點。
- **專案還沒有 BDD 框架時**：④ 要加的套件改成跟著測試框架走（NUnit 專案不再被建議 `Reqnroll.xUnit`），而且 ② 的做法裡會寫明要加什麼、加進哪個測試專案，③ 批准時就看得到。
- **修正**：pwsh 以 .NET global tool 安裝時（`dotnet tool install -g powershell`），`doctor` 的 agent-lint 與 `rules.json` 驗證、`tune` 的 repo-index 訊號以前全部沒跑，只報「沒有跑完」。
- README「需要」補上 git。

## 從 v4.9 升上來

**非破壞性** —— 流程六步、產物路徑、handoff 合約、hooks 都沒動（不必重新信任）。升級動作：跑 `update`，並換上這一版附的 vsix。這一版改的是「怎麼把它裝進下一個專案」：

- **VS Code 裡多了安裝入口。** 活動列的 Codex SDLC 圖示現在**每個工作區都在**；還沒裝工作流的資料夾點進去是「安裝到這個工作區」。它先問發佈物來源有沒有新版，拿不到就用 vsix 內附的那一份（離線可用），拿回來的東西一律逐檔比對 `manifest.json` 的 sha256 才用。已經有的 `AGENTS.md`／`guidelines/` 不覆蓋。
- **工具檔缺了、`AGENTS.md.new` 沒合併，現在都有按得下去的按鈕**（「補回工具檔」＝跑發佈物的 `update`；「比對並合併」＝開左右對照）。以前這些狀態只有一句「請去終端機跑 …」。
- **新的子命令 `sdlc.ps1 fetch`**：找一份可用的發佈物（遠端優先、本機墊底、一律驗 sha、依版本快取）。終端機也能用：`pwsh .codex/scripts/sdlc.ps1 fetch -Json`。
- **`doctor` 不再問 Codex 的信任狀態**（終端機也一樣）。問它要另外叫起一個 `codex app-server` 子行程（最久 15 秒），而修法永遠是同一句「去 codex 裡信任」—— `doctor` 幫不上忙。**要查就明講 `doctor -CheckHookTrust`**，行為跟以前一模一樣。沒查的那一次 `doctor` 會說一句「這次沒查」並告訴你這個參數 —— 因為「doctor 全綠」被讀成「強制層在跑」是這裡最貴的誤會。extension 因此拿掉了 `codexSdlc.codexPath` 與兩個信任相關的指令，多了 `codexSdlc.releaseSource`。
- `install`／`update` 提早失敗時 `-Json` 多了結構化的 `error`（`not-a-release`／`same-path`／`not-managed`／`nothing-to-adopt`）。讀 `-Json` 的人不必再解析句子。

## 從 v4.8 升上來

**非破壞性** —— 流程六步、產物路徑、handoff 合約、hooks 都沒動（不必重新信任）。升級動作：跑 `update`。這一版改的是「改設定」這件事：

- **新的入口 `sdlc.ps1 set`**（見 README 的「設定」）：先依 schema 驗完才寫，`-Apply` 一次套用，`-Preset` 裝完也能換組合。`tune -ApplyProposal` 改成套用**存下來的那份**提議（不重算），可以 `-Only` 只套幾個。
- **設定檔有了 `$schema`**：`update` 會替你的 `sdlc.config.json` 補上第一行，編輯器從此有補全與錯字波浪線（VS Code 不裝 extension 也有）。`guidelines/rules.json` 在你那半，升級不碰 —— 想要同樣的提示，自己在第一個 key 前加一行 `"$schema": "../.codex/bdd-workflow/rules.schema.json",`。
- **effort 的合法值換成 Codex 0.154 模型清單裡的值**：多了 `xhigh`、`max`、`ultra`，拿掉 `minimal`（沒有任何一個模型支援它）。設定檔裡還有 `minimal` 的話，`apply` 會警告 —— 用 `set` 改成別的值。
- **`sdlc.config.json` 不支援註解**（以前就會被 `update` 靜默吃掉，現在講明）。有註解時 `update` 先把原檔備份到 `bdd-docs/.sdlc/backup-4.8.0/` 再警告；把說明搬進 `_note`。
- 新裝的設定檔不再寫 `update.channel`（從來沒有人讀它；舊檔留著不影響）。`update.check` 打錯字（例如 `nevr`）現在 `doctor` 會紅、`check-update` 會講 —— 以前是靜默地照 `daily` 算。
- VS Code extension 換成這一版附的 vsix：活動列多了設定面板、`sdlc.config.json` 上方有「套用」與 tune 建議、`rules.json` 存檔即驗、第一次啟動會打開四步引導。它**需要專案的工作流也是 4.9.0** 才能改設定；還在 4.8 的專案照樣有狀態列，面板只顯示。
- `guideline-gate -Validate -Json` 多了 `rule_problems`（第幾條、哪個欄位）；`problems` 還在。

## 從 v4.7 升上來

**先講最重要的：v4.7 以前的機械強制層，在現行的 Codex（0.154 實測）上沒有在擋。** 不是規則寫錯，是 hook 跟 Codex 之間的四個接縫都鬆了，而且每一個的症狀都是零 —— hook 每次都跑、每次都「完成」。這一版修好它，**升級動作**：跑 `update`（或複製 `.codex/` 與 `AGENTS.md`），然後**在專案裡開一次 codex，信任資料夾、在「Hooks need review」選 Trust all**，再跑 `doctor` 確認 hooks 已信任。流程六步、產物路徑、handoff 合約都不變。

修掉的東西（全部用本機的假模型驅動 Codex 實測過，CLI 與 IDE 的路徑一樣）：

1. **Windows 上四支 hook 沒有一支擋得下來。** Codex 把 hook 包成 `pwsh -Command`，腳本的 `exit 2` 被回報成 1，Codex 當成「hook 失敗」—— 不阻斷，訊息也不交給模型。`hooks.json` 每一條加了 `commandWindows` 把 exit code 傳出去。
2. **agent 寫的檔，三支寫檔後的 gate 幾乎全漏。** `apply_patch` 的路徑在 patch 標頭、沒有引號，gate 只認引號路徑；shell 工具在 Codex 裡叫 `Bash`，matcher 只有 `shell`。實測寫進 `bdd-docs/` 的 email、含 `NOLOCK` 的 `.sql`、改過的 `.cs`，DLP／規範／build 三支全部放行。
3. **「不擋但要喊」的訊息全部被丟掉。** Codex 會丟掉成功結束的 hook 寫的 stderr —— kill switch 還關著、`rules.json` 寫壞、warn 級的規範命中、有新版，這些一句都沒到過任何人眼前。現在改走 Codex 會送進模型的那條管道。
4. **中文 handoff 在 hook 裡被解錯編碼。** 一份 743 字的合法中文 handoff 會被算成 1772 字、而且抓不到 `mode:` —— 前三條修好之後如果不修這條，**每一次委派都會被擋**。所有會被程式呼叫的腳本現在一律用 UTF-8 讀寫。
5. **hooks 要被信任才會跑**（見 README 的「快速開始」）。`doctor` 現在會問 Codex 信任了沒。

順帶：

- **`doctor` 不再誤報「你缺 guidelines/spec.md」。** v4.7 起它每次都這樣報，而且因此永遠是紅的 —— 那不是你的問題，是章節切錯了，不要去建那個檔。
- 剛升級完、更新快取還沒刷新時，不會再跟你說「有新版（你在舊版）」。
- **審核最多修幾輪可以設了**：`sdlc.config.json` 的 `review.maxRounds`（1–5，預設 3，見 README 的「設定」）。`update` 會替舊的設定檔補上這一節、值填 3，行為跟以前一模一樣。
- 新增選用的 VS Code extension（見 README 的「VS Code extension」），以及它需要的：`sdlc.ps1 -Json` 改成結構化輸出（有程式在讀它的人注意：外殼多了 `schema`、`data`、`warnings`，`output` 還在）；`check-update -IfDue`；`dlp-gate -Json`。

殘留一件已知的事：兩支會阻斷的 hook **同時**命中時，Codex 合併後交給模型的訊息偶爾會有一兩個字變成亂碼（約十二次一次）。擋還是有擋，理由也還看得懂；我們這一側送出去的位元組是正確的。

## 從 v4.6 升上來

**非破壞性** —— 流程六步、產物路徑、handoff 合約全部沒動。升級動作：複製 `.codex/`、`.agents/` 與 `AGENTS.md`。

五件事：

1. **bug 有自己的路了。** 症狀清楚但重現步驟講不出來（偶發、只在某環境、只有某筆資料會壞）→ ① 跳過、② 換成「先建一個會紅的測試」，那個測試接著就是驗收條件（轉綠 ＝ 完成），③ 的確認問的是「它紅的是不是你講的那件事」。以前這類需求會走完整流程然後空轉：① 找不到缺口、② 讓 SA 盲讀二十幾個檔、③ 要寫 Gherkin 但還不知道 bug 在哪。新 skill 是 `bug-diagnosis`。**沒有新 mode、沒有新產物路徑** —— 路由鍵是 `spec.md` 驗收條件的形狀（一行「回歸測試：…」）。
2. **① 會給你建議答案了。** 每個缺口的選項會標出一個建議並附一行理由，而且問之前先排依賴、只問前置那一層 —— 後面那串常常會因為前面的答案直接消失（12 個縮到 4 個是常態，而且一個都沒丟）。題數上限仍是 5，仍是一次確認。
3. **③ 多一行「驗收層」。** Gherkin 區塊底下會指定 scenario 繫結在哪個介面。這是寫給 `implementer` 看的：它是冷啟動，看不到你跟 SA 談過什麼，自己挑一層而挑錯正是假綠燈最常見的來源。
4. **修 bug 時會回查當初那份需求。** 迴路紅了之後、動手修之前（②″），它從紅測試 grep `.feature` 裡的 `# feature-id:` 找到當初的 `spec.md`，拿原本談定的 scenario 跟你報的症狀比對：**一樣就代表這不是 bug 是需求變更**，轉去走迭代，省掉整個 ④⑤；不一樣才是真 bug，而原 spec 的「驗收層」直接告訴實作者回歸測試該繫結在哪一層。查不到就往下走，**不會為了找出處多問你一輪**。同時，開新需求時不再是拿 id 去撞目錄名，改成把既有 feature 連同標題列出來讓你認。配套是兩行新格式：`spec.md` 第一行是一句**用你的話**寫的標題，`.feature` 開頭多一行 `# feature-id:` 註解。**舊檔不用手動補** —— 沒有那兩行只是回查不到，流程照跑。
5. **`project-map.md` 多一節「領域詞彙」。** 業務詞對到程式裡的名字，同義詞標「避用」。地圖裡本來只有 step 詞彙有這個待遇，而一般術語漂移的症狀一樣、只是**沒有任何測試看得見**。舊地圖不用手動改，下一次 ② 會自己補上。

**還有一件你會看到、但不用做的事**：`AGENTS.md` 與三個 agent 定義裡的「不要 X」大多改寫成「做 Y」了（四個檔加起來 95 → 13，剩下的是機械層擋得住的硬 guardrail 加幾個「要不要」的誤判）。行為沒變 —— 改的理由是禁令會把被禁的行為拉進 context，反而更容易發生。你自己那份合併過的 `AGENTS.md` 不改也照樣跑。

## 從 v4.5.1 升上來

**非破壞性** —— 流程六步、產物路徑、handoff 合約全部沒動。新增的是包版、升級與 per-agent 調校，**不用它也能照舊跑**。

升級動作：複製 `.codex/` 與 `AGENTS.md`，然後跑一次

```powershell
pwsh .codex/scripts/sdlc.ps1 install -Adopt
```

那一步不覆蓋任何東西，只是把現況記成基準線 —— **之後的升級才分得出哪些檔是你改過的**。以前的做法是「複製新目錄過去」，而它分不出來，所以每次升級都在賭你沒改過 `AGENTS.md`（但 README 從第一天就叫你去改它）。

四件事：

1. **裝跟升有指令了。** `install`／`update` 會先給你一份報告（哪些檔會變、你改過哪幾個、這一版做了什麼、是不是破壞性），確認之後才動手，改過的檔一律先備份。**`guidelines/` 一個字都不會被碰。**
2. **會提醒有新版，但不會自己升。** 一行 stderr，看過就安靜，永遠不會多問你一輪 —— 必經的確認仍然只有兩個。
3. **每個 agent 的 model 與 effort 可以分開設**，寫在 `sdlc.config.json`（**你的**，升級不覆蓋）。預設全部 `inherit` = 不釘，跟現在的行為完全一樣。想讓它幫你看一遍：`sdlc.ps1 tune`。
4. **修掉版本號分岔。** `AGENTS.md` 與 `.codex/config.toml` 的標題停在 v4.3.0，而版本檔已經是 4.5.1 —— 一個會謊報自己版本的東西，讓相容性判斷跟你的升級決定同時建立在錯的數字上。現在由 `agent-lint` 檢查 10 盯著。

## 從 v4.5 升上來

**非破壞性，只改行為不改介面** —— 流程六步、產物路徑、handoff 合約都沒動。升級動作：複製 `.codex/` 與 `.agents/`。

修的是三個**只在第二個需求才發作、而且症狀全部是靜默的**缺陷：

1. **`project-map.md` 的新鮮度以前只看 commit。** 但這套流程沒有任何一步會 commit，所以上一個需求的程式還在工作區時，`HEAD` 沒動過 → 地圖每一節都「看起來沒變」→ 整份被採信，而它是上一次 ② 結束時寫的，那時連上一個需求的實作都還沒發生。現在每節多驗一次工作區（`git status --porcelain`）。最痛的是「已建立的 step 詞彙」那一節：`implementer` 靠它跨需求沿用措辭，拿到舊的就會另造一套 —— 撞名會被測試炸出來，**措辭分岔則完全沒有人會發現**。
2. **同一張表的 DB 盤點，第二個需求會再叫你批准一次。** `evidence/db-*.md` 放在各自的 feature 目錄，而以前沒有任何一方被告知要去看**別的** feature 的。現在 ② 會自己掃 `bdd-docs/*/evidence/db-*.md`，有就直接用。這跟 v4.4 為 `legacy-schema` 修的是同一個病。
3. **兩個 kill switch 以前關掉是完全安靜的。** `bdd-docs/.dlp-disabled` 與 `guidelines/.gate-disabled` 只要還在，現在每次寫檔都會在 stderr 喊一行（不擋你）。
4. **同一塊功能再改一次，以前沒有任何規則。** 兩個訂單相關的需求很容易撞到同一個 `feature-id`，而撞上時 `spec.md` 會被沿用成上一個需求的決議，`.feature` 是覆蓋還是合併也沒人規定。現在：目錄已存在會問你一句（併進本來就要問的那次確認），迭代在 `spec.md` **新增一節** `## 迭代 N`，`.feature` **只增修這次要求的那幾條**，而「既有 scenario 被刪掉或整檔被重寫」成了 ⑤ 的**必修**項 —— 那件事刪了測試照樣全綠，沒有任何自動檢查看得見。
5. **交付時會提醒你下一個需求開新對話。** 只是一句提醒，不擋流程。

## 從 v4.4 升上來

**非破壞性，不做也能跑。** 兩件事：

**1. 團隊規範層** —— `guidelines/`（你的，升級不覆蓋）＋ `.codex/scripts/guideline-gate.ps1`。升級動作：複製 `.codex/`、`.agents/` 與 `AGENTS.md`，然後**選擇性**複製 `guidelines/` 當骨架再換成你們自己的。

沒有 `guidelines/` 就完全沒有差別 —— gate 靜默通過，agent 也不會去找。建了之後，② 排做法時會標出「這個做法違反你們的 MUST」，而寫檔後會擋下 `rules.json` 裡設成 `block` 的語法。

**2. ① 改用具體實例問缺口** —— 題數、輪數、上限 5 個都不變，只是每個選項從標籤（「能，但轉成退貨流程」）換成實例（「自動開一張退貨單，收到退貨後才退款」），門檻題改用邊界問。談定的實例會落進 `spec.md`，③ 的 Gherkin 直接拿那些值來寫。

改的是 `AGENTS.md`、`.agents/skills/requirement-gap-analysis/` 與 `.agents/skills/gherkin-authoring/`。**進行中的需求可以直接續跑** —— 舊的 `spec.md` 只是「需求決議」裡沒有實例，③ 照舊會自己補值。

順帶修掉一個潛在缺陷：`sql-scan.ps1` 對**單行檔**掃不出任何訊號（PowerShell 的 `Get-Content` 在單行檔回的是字串不是陣列，逐行迴圈於是逐**字元**在比對），症狀是安靜地少報 —— 壓成一行的 View／SP 定義正好最常見。

## 從 v4.1 升上來

`db-introspection-scanner` 這個 agent 沒了 —— 改由 orchestrator 自己查 live DB，規則搬進 skill `.agents/skills/db-introspection/`。升級動作：刪掉 `.codex/agents/db-introspection-scanner.toml`、複製新的 skill 目錄，`AGENTS.md` 一併更新。

**對你的差別**：查 DB 之前一樣要你批准，落檔位置一樣是 `bdd-docs/{feature-id}/evidence/db-*.md`，寫檔後的 DLP 掃描一樣會跑。少掉的是**工具層的隔離** —— 以前 orchestrator 根本呼叫不到 DB 工具，現在它可以，只是被規則綁著。所以 **DB 連線請務必用唯讀帳號**：這一版之後，「不能寫」要靠帳號權限保證，而不是靠流程結構。

## 從 v4.0 升上來

只有一件事要做：**把 `AGENTS.md` 複製到你的專案根目錄，並刪掉 `.codex/agents/bdd-orchestrator.toml`。** 產物格式、流程、handoff 合約都沒變，手上跑到一半的需求可以直接接著跑。

改的是 orchestrator 的**啟動方式**：v4.0 要你去 spawn `bdd-orchestrator`，但被 spawn 出來的 agent 拿不到 `agent` 工具，於是它自己委派不出去 —— ② 到 ⑤ 全部卡住，而症狀只是一句「工具不存在」。v4.1 讓最上層對話直接就是 orchestrator，沒有那個 agent 了。

## 從 v3.x 升上來

v4.0.0 是乾淨斷代，**沒有 resume 相容路徑**。移除了整層 tier（`discover`／`t0`–`t3`）、5 道 gate、run 骨架與所有 run 狀態檔，agent 由 12 併為 5。v3 寫出來的 `bdd-docs/runs/` 目錄 v4 讀不懂 —— 升級前先把手上的 run 跑完或放掉。
