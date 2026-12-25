<!-- git-sha: {{HEAD}} -->

## 模組邊界
- 單一 npm 套件（ESM JavaScript），茶飲訂購：`src/orders/` 訂單服務、品項、儲存；`src/invoice/` 發票行；`src/ui/` 原生 DOM 訂購表單；`src/shared/` 格式化、驗證、錯誤型別。

來源：`src/orders/orderService.js`、`src/invoice/invoice.js`、`src/ui/orderForm.js`、`README.md`

## 分層與擴充點
- 訂單操作是 `orderService.js` 的具名 export 函式；要依 id 取單走 `getOrder`（查不到丟 `NotFoundError`）。
- 金額、日期顯示共用 `money`、`ymd`（`ymd` 取本地時間）。
- 表單欄位共用 `createField`、`setError`。

來源：`src/orders/orderService.js`、`src/shared/fmt.js`、`src/shared/errors.js`、`src/ui/field.js`

## 資料存取
- 沒有資料庫與 migration；訂單存在記憶體 `Map`，經 `save`／`find`／`all`／`reset`，讀寫都回淺拷貝。

來源：`src/orders/orderStore.js`

## 重點資料表
- 無資料表。訂單物件欄位：`id`、`item`、`qty`、`email`、`total`（單價乘數量）、`status`、`createdAt`（Date）、`paidAt`（付款後才有）。

來源：`src/orders/orderService.js`、`src/orders/orderStore.js`

## 測試骨架
- vitest：單元測試在 `tests/*.test.js`；`.feature` 在 `features/`，由 quickpickle 執行。
- step definitions 在 `features/steps/order.steps.js`；`vitest.config.js` 的 `setupFiles` 只列這一個檔，新增別的 step 檔要改設定。
- 已有 step：`今天是 {int}-{int}-{int}`、`客人訂 {int} 杯{word}，Email 是 {word}`、`訂單狀態是「{word}」`、`訂單金額是 {int} 元`、`建立失敗，訊息是「{}」`。
- `Before` 清空儲存並重設 `world.now`、`world.order`、`world.error`。

來源：`vitest.config.js`、`features/order.feature`、`features/steps/order.steps.js`、`tests/fmt.test.js`、`tests/orderForm.test.js`

## 領域詞彙
- 訂單 → order（`orderService.js`、`orderStore.js`）
- 品項／品名 → `item`（`MENU` 的 key、`order.item`）
- 數量 → `qty`（`order.qty`）
- 金額 → `total`（`order.total`）
- 下單時間 → `createdAt`（`order.createdAt`）
- 待付款 → `STATUS.PENDING`；已付款 → `STATUS.PAID`（`order.status`，值就是中文字串）

來源：`src/orders/orderService.js`、`src/orders/menu.js`
