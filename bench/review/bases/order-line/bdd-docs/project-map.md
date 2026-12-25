<!-- git-sha: {{HEAD}} -->

## 模組邊界
- 單一 npm 套件（ESM）。`src/orders` 訂單服務、品項與儲存；`src/invoice` 發票行；`src/ui` 原生 DOM 訂購表單；`src/shared` 錯誤、驗證、格式化。
- 沒有 HTTP／API 層。訂購表單只呼叫傳入的 `onSubmit`，不直接呼叫訂單服務。

來源：`README.md`、`src/orders/orderService.js`、`src/ui/orderForm.js`、`src/invoice/invoice.js`

## 分層與擴充點
- 訂單服務是匯出函式（非 class）；可注入時間用最後一個參數 `{ now = new Date() }`。
- 狀態值集中在 `orderService.js` 的 `STATUS`（凍結物件，值是中文字串）；改狀態的寫法是 `getOrder` → 檢查狀態 → `store.save({ ...order, ... })`。
- 業務錯誤丟 `ValidationError(field, message)`，查無資料丟 `NotFoundError(what, id)`。
- 驗證 helper 在 `validate.js`（Email、整數範圍；沒有字串長度的）；顯示格式在 `fmt.js`（`money`、`ymd`）。

來源：`src/orders/orderService.js`、`src/shared/errors.js`、`src/shared/validate.js`、`src/shared/fmt.js`

## 資料存取
- 記憶體 `Map`，沒有 DB、ORM、migration。`save`／`find`／`all` 回淺拷貝；`reset()` 給測試清空。
- 訂單編號由 `nextOrderId()` 的流水號產生（`O0001`），行程重啟歸零。檔頭註明正式環境換 DB 時只換這個檔。

來源：`src/orders/orderStore.js`

## 重點資料表
- 沒有資料表。訂單紀錄欄位：`id, item, qty, email, total, status, createdAt`，付款後加 `paidAt`，取消後加 `cancelledAt, cancelReason, cancelNo`。

來源：`src/orders/orderService.js`、`src/orders/orderStore.js`

## 測試骨架
- vitest：單元測試 `tests/*.test.js`；`.feature` 由 quickpickle 執行，放 `features/`，step 在 `features/steps/order.steps.js`。
- `setupFiles` 只列 `order.steps.js`，新增 step 檔要改 `vitest.config.js`。
- DOM 測試用檔頭 `// @vitest-environment jsdom` 加 `@testing-library/dom`。
- 已有 step：`今天是 {int}-{int}-{int}`、`客人訂 {int} 杯{word}，Email 是 {word}`、`訂單狀態是「{word}」`、`訂單金額是 {int} 元`、`建立失敗，訊息是「{}」`；取消訂單：`有一筆 {int} 杯{word}的待付款訂單`、`這筆訂單已經付款`、`客人取消這筆訂單，原因是「{}」`、`取消失敗，訊息是「{}」`、`這筆訂單目前狀態是「{word}」`。

來源：`vitest.config.js`、`features/order.feature`、`features/steps/order.steps.js`、`tests/orderForm.test.js`

## 領域詞彙
- 訂單 → order（`orderService.js`）
- 待付款 → `STATUS.PENDING`
- 已付款 → `STATUS.PAID`、`paidAt`（`markPaid`）
- 已取消 → `STATUS.CANCELLED`、`cancelledAt`（`cancelOrder`）
- 品項 → item（`MENU`、`priceOf`）
- 發票行 → `invoiceLine`

來源：`src/orders/orderService.js`、`src/orders/menu.js`、`src/invoice/invoice.js`
