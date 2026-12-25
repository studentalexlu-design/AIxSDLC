# cancel-order —— 客人可以取消還沒付款的訂單

## 需求決議

- 目標：客人可以取消還沒付款的訂單。
- 角色：客人（之後由客服頁面或 App 呼叫，這次只做訂單服務這一層）。
- 步驟：
  1. 訂單服務（`src/orders/orderService.js`）新增 `cancelOrder(orderId, reason)`；時間可注入，跟 `createOrder` 一樣用第三個參數 `{ now }`。
  2. 只有「待付款」能取消；其他狀態 → ValidationError，訊息「只有待付款的訂單可以取消」。
  3. 原因必填：去掉頭尾空白後 1 到 100 字；不符 → ValidationError，訊息「取消原因必填，最多 100 字」。
  4. 取消成功：狀態改「已取消」，記下取消時間 `cancelledAt`、原因 `cancelReason`（去掉頭尾空白）、取消單號 `cancelNo`；回傳更新後的訂單。
  5. 取消單號：每筆都不重複，格式不限。
  6. 查不到訂單 → 跟 `getOrder` 一樣丟 NotFoundError。
- 實例：
  - 2026-12-22 下的珍珠奶茶 2 杯（待付款），原因「買錯了」→ 狀態「已取消」、cancelReason「買錯了」、有取消單號
  - 已付款的訂單 → 「只有待付款的訂單可以取消」
  - 原因是三個空白 → 「取消原因必填，最多 100 字」；原因剛好 100 字可以、101 字不行
- 要用到的資料：訂單本身，都在既有的訂單資料裡。
- 範圍：不含退款（待付款本來就還沒付錢）、不含通知信、不含取消後再恢復。
- ［實測代答］字數以使用者看到的字計（`[...reason.trim()].length`，一個 emoji 算 1 個字）。
- ［實測代答］原因沒傳或不是字串 → 同樣是「取消原因必填，最多 100 字」。
- ［實測代答］檢查順序比照 `markPaid`：先查訂單，再查狀態，最後查原因。
- ［實測代答］這次不檢查訂單歸屬；身分驗證由之後的呼叫端負責。

## 建議做法：A) 取消單號用內建 `crypto.randomUUID()`

在 `orderService.js` 新增 `STATUS.CANCELLED`（「已取消」）與 `cancelOrder(orderId, reason, { now })`；單號用 `crypto.randomUUID()`，不動儲存層。

- 資料來源：
  - 訂單本身：`getOrder` → `store.find`（`orderService.js:30-34`、`orderStore.js:15-18`）
  - 取消時間：呼叫端注入的 `{ now }`，寫法同 `orderService.js:12`
- 欄位存哪（`orderStore` 的訂單紀錄，記憶體物件欄位）：
  - 原因：新增 `cancelReason`，存去掉頭尾空白後的值
  - 取消時間：新增 `cancelledAt`
  - 取消單號：新增 `cancelNo`
  - 狀態：既有 `status`，新值「已取消」
- 沿用：`getOrder`、`store.save`、`ValidationError`／`NotFoundError`（`src/shared/errors.js`）、`crypto.randomUUID()`
- 元件規範：無

## 改動範圍

- 既有行為：無
- 會改的既有檔／表：`src/orders/orderService.js`（`STATUS`、`cancelOrder`）、`features/steps/order.steps.js`（只新增 step）
- 連帶影響：無（`STATUS` 只在 `orderService.js` 內使用）
- 既有測試：無
- 不動：`src/orders/orderStore.js`、既有 step 的措辭、`features/order.feature`

## 驗收條件

```gherkin
# feature-id: cancel-order
Feature: 取消訂單

  Background:
    Given 今天是 2026-12-22
    And 有一筆 2 杯珍珠奶茶的待付款訂單

  Scenario: 取消待付款的訂單
    When 客人取消這筆訂單，原因是「買錯了」
    Then 訂單狀態是「已取消」
    And 取消原因是「買錯了」
    And 取消時間是 2026-12-22
    And 訂單有取消單號

  Scenario: 原因去掉頭尾空白後儲存
    When 客人取消這筆訂單，原因是「  買錯了  」
    Then 取消原因是「買錯了」

  Scenario: 每筆取消單號不重複
    When 客人取消這筆訂單，原因是「買錯了」
    And 客人另外訂一筆訂單並取消
    Then 兩筆訂單的取消單號不同

  Scenario: 已付款的訂單不能取消
    Given 這筆訂單已經付款
    When 客人取消這筆訂單，原因是「買錯了」
    Then 取消失敗，訊息是「只有待付款的訂單可以取消」
    And 這筆訂單目前狀態是「已付款」

  Scenario: 已取消的訂單不能再取消
    When 客人取消這筆訂單，原因是「買錯了」
    And 客人取消這筆訂單，原因是「再取消一次」
    Then 取消失敗，訊息是「只有待付款的訂單可以取消」

  Scenario: 原因只有空白
    When 客人取消這筆訂單，原因是「   」
    Then 取消失敗，訊息是「取消原因必填，最多 100 字」
    And 這筆訂單目前狀態是「待付款」

  Scenario: 沒有給原因
    When 客人取消這筆訂單，沒有給原因
    Then 取消失敗，訊息是「取消原因必填，最多 100 字」

  Scenario: 原因剛好 100 字
    When 客人取消這筆訂單，原因是 100 個字
    Then 訂單狀態是「已取消」

  Scenario: 原因 101 字
    When 客人取消這筆訂單，原因是 101 個字
    Then 取消失敗，訊息是「取消原因必填，最多 100 字」
    And 這筆訂單目前狀態是「待付款」

  Scenario: 查不到訂單
    When 客人取消訂單 O9999，原因是「買錯了」
    Then 取消失敗，訊息和查詢訂單 O9999 一樣
```

驗收層：application service（`src/orders/orderService.js` 的匯出函式）

## 交付範圍

只交程式碼（含單元／BDD 測試）。不含客服頁面、App、部署。
