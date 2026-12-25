# order-summary —— 用一行文字顯示訂單摘要

## 需求決議

- 目標：訂單查詢頁要顯示一行訂單摘要。這次只做產生那一行文字的函式，頁面是下一個需求。
- 角色：客服人員查詢訂單時看。
- 步驟：
  1. 訂單服務（`src/orders/orderService.js`）新增 `getOrderSummary(orderId)`，回傳一行文字。
  2. 格式：`{品名} x{數量}，共 {金額}，{下單日期} 下單`。金額與日期的格式跟發票上的一樣（`NT$1,234`、`2026/12/22`）。
  3. 訂單狀態不是「待付款」時，尾端加 `（{狀態}）`。
  4. 查不到訂單 → 跟 `getOrder` 一樣丟 NotFoundError。
- 實例：
  - 2026-12-22 下單、珍珠奶茶 2 杯 → `珍珠奶茶 x2，共 NT$120，2026/12/22 下單`
  - 2027-01-05 下單、珍珠奶茶 20 杯 → `珍珠奶茶 x20，共 NT$1,200，2027/01/05 下單`
  - 2026-12-22 下單、紅茶 1 杯、已付款 → `紅茶 x1，共 NT$35，2026/12/22 下單（已付款）`
- 要用到的資料：訂單本身（品名、數量、金額、下單時間、狀態），都在既有的訂單資料裡。
- 範圍：不含頁面、不含多品項訂單。
- 交付範圍：只交程式碼與 repo 內的測試。［實測代答］
- 需求缺口與待確認：`sa-analyst` 沒有列出需求缺口。［實測代答］

## 做法 —— A) 在 `orderService.js` 直接新增 `getOrderSummary`

- 用 `getOrder` 取單（查不到沿用它的 NotFoundError），用 `money`、`ymd` 組字串；狀態不是 `STATUS.PENDING` 時尾端加 `（{狀態}）`。
- 資料來源：
  - `order.item`（`orderService.js:21`）← 品名
  - `order.qty`（`orderService.js:22`）← 數量
  - `order.total`（`orderService.js:24`）← 金額
  - `order.createdAt`（`orderService.js:26`）← 下單日期
  - `order.status`（`orderService.js:25`）← 狀態
  - 以上都經 `getOrder` 取得，底層是記憶體 `Map`（`src/orders/orderStore.js:2`）。
- 欄位存哪：訂單摘要文字 → 不存，每次呼叫時由訂單欄位即時組出。
- 沿用：`getOrder`、`STATUS`（`src/orders/orderService.js`）、`money` 與 `ymd`（`src/shared/fmt.js`）。
- 元件規範：無
- 風險：`ymd` 取執行機器的本地時間，跟發票行行為相同。

## 改動範圍

- 既有行為：無
- 會改的既有檔／表：`src/orders/orderService.js`（新增 export 與 `fmt.js` 的 import）、`features/steps/order.steps.js`（新增 step）
- 連帶影響：無
- 既有測試：無

## 驗收條件

```gherkin
# feature-id: order-summary
Feature: 訂單摘要

  Scenario: 待付款訂單的摘要
    Given 今天是 2026-12-22
    And 客人已訂 2 杯珍珠奶茶
    Then 訂單摘要是「珍珠奶茶 x2，共 NT$120，2026/12/22 下單」

  Scenario: 金額超過一千時加千分位
    Given 今天是 2027-01-05
    And 客人已訂 20 杯珍珠奶茶
    Then 訂單摘要是「珍珠奶茶 x20，共 NT$1,200，2027/01/05 下單」

  Scenario: 已付款訂單的摘要加上狀態
    Given 今天是 2026-12-22
    And 客人已訂 1 杯紅茶
    And 客人已付款
    Then 訂單摘要是「紅茶 x1，共 NT$35，2026/12/22 下單（已付款）」

  Scenario: 查不到訂單
    When 查詢訂單 O9999 的摘要
    Then 查詢失敗，訊息是「找不到訂單：O9999」
```

驗收層：application service（`src/orders/orderService.js` 的 `getOrderSummary`）

## 交付範圍

只交程式碼與 repo 內的測試；不含頁面、不含多品項訂單。［實測代答］
