<!-- git-sha: {{HEAD}} -->

## 模組邊界
- 單一 npm 套件（ESM），單一行程。`src/orders` 訂單服務、儲存與訂單紀錄；`src/coupons` 優惠券；`src/payments` 付款；`src/members` 點數；`src/reports` 日報；`src/notify` 通知信；`src/invoice` 發票行；`src/ui` 原生 DOM 訂購表單；`src/shared` 錯誤、驗證、格式化。
- 沒有 HTTP／API 層。金流與寄信由呼叫端注入。

來源：`README.md`、`src/orders/orderService.js`、`src/payments/checkout.js`、`src/notify/mailer.js`

## 分層與擴充點
- 服務是匯出函式（非 class）；可注入的時間與外部相依放最後一個參數（`{ now }`、`{ gateway, mailer, now }`）。
- 狀態值集中在 `orderService.js` 的 `STATUS`（凍結物件，值是中文字串）。
- 業務錯誤丟 `ValidationError(field, message)`，查無資料丟 `NotFoundError(what, id)`，金流失敗丟 `PaymentError(message, { cause })`。
- 寄信一律走 `notify`：失敗只記 log，不往外丟。

來源：`src/orders/orderService.js`、`src/payments/checkout.js`、`src/shared/errors.js`、`src/notify/mailer.js`

## 資料存取
- 記憶體 `Map`，沒有 DB、ORM、migration。`save`／`find`／`all` 回淺拷貝；`reset()` 給測試清空。

來源：`src/orders/orderStore.js`

## 重點資料表
- 沒有資料表。訂單紀錄欄位：`id, item, qty, email, total, status, createdAt`；付款後加 `paidAt, paymentId`；取餐後加 `pickedUpAt`。`total` 是折扣後實付的金額。

來源：`src/orders/orderService.js`、`src/orders/orderStore.js`

## 測試骨架
- vitest：單元測試 `tests/*.test.js`，替身在 `tests/helpers/fakes.js`；`.feature` 由 quickpickle 執行，放 `features/`，step 在 `features/steps/order.steps.js`。
- `setupFiles` 只列 `order.steps.js`，新增 step 檔要改 `vitest.config.js`。
- 已有 step：`今天是 {int}-{int}-{int}`、`客人訂 {int} 杯{word}，Email 是 {word}`、`訂單狀態是「{word}」`、`訂單金額是 {int} 元`、`建立失敗，訊息是「{}」`。

來源：`vitest.config.js`、`features/order.feature`、`features/steps/order.steps.js`、`tests/helpers/fakes.js`

## 領域詞彙
- 訂單 → order；實付金額 → `total`；待付款／已付款 → `STATUS.PENDING`／`STATUS.PAID`
- 付款 → `payOrder`；取餐 → `markPickedUp`、`pickedUpAt`；點數 → `pointsOf`；營業日報 → `dailySales`

來源：`src/orders/orderService.js`、`src/payments/checkout.js`、`src/members/points.js`、`src/reports/salesReport.js`
