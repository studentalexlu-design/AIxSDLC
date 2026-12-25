<!-- git-sha: {{HEAD}} -->

## 模組邊界
- 單一 npm 套件（原生 ES module）：`src/orders`（菜單、訂單服務、儲存）、`src/ui`（原生 DOM 訂購表單）、`src/invoice`（發票行）、`src/shared`（格式化、驗證、錯誤型別）。
- `renderOrderForm` 與 `createOrder` 之間目前沒有 production 接線，只有測試呼叫。

來源：`src/ui/orderForm.js`、`src/orders/orderService.js`、`src/invoice/invoice.js`、`README.md`

## 分層與擴充點
- 表單欄位一律用 `createField(label, control)`／`setError(fieldEl, message)`（label、`role="alert"`、`aria-invalid`、`aria-describedby`）。
- 表單 `noValidate = true`，驗證在 submit handler 組 `errors` 物件，鍵名對應 `fields`。
- 驗證函式放 `validate.js`；顯示格式放 `fmt.js`（`ymd` 回本地時間 `YYYY/MM/DD`）。
- 時間由參數注入（`createOrder` 的 `now`）。

來源：`src/ui/field.js`、`src/ui/orderForm.js`、`src/shared/validate.js`、`src/shared/fmt.js`、`src/orders/orderService.js`

## 資料存取
- 無 DB、無 migration；`orderStore.js` 是記憶體 Map。

來源：`src/orders/orderStore.js`

## 重點資料表
- 無資料表。訂單物件欄位：id、item、qty、email、total、status、createdAt、paidAt。

來源：`src/orders/orderService.js`

## 測試骨架
- vitest 5 ＋ quickpickle；`.feature` 在 `features/`，單元／元件測試在 `tests/*.test.js`。
- step 定義靠 `vitest.config.js` 的 `setupFiles` 逐檔列出（目前只有 `features/steps/order.steps.js`）；新增 steps 檔要加進去。
- UI 測試：檔頭 `// @vitest-environment jsdom` ＋ `@testing-library/dom`。
- 既有 step：`今天是 {int}-{int}-{int}`（設 `world.now`）、`客人訂 {int} 杯{word}，Email 是 {word}`、`訂單狀態是「{word}」`、`訂單金額是 {int} 元`、`建立失敗，訊息是「{}」`。

來源：`vitest.config.js`、`features/steps/order.steps.js`、`features/order.feature`、`tests/orderForm.test.js`

## 領域詞彙
- `品項 → item`
- `數量 → qty`
- `訂單 → order（createOrder、orderStore）`
- `待付款／已付款 → STATUS.PENDING／STATUS.PAID`
- `訂購表單 → renderOrderForm`

來源：`src/orders/orderService.js`、`src/ui/orderForm.js`
