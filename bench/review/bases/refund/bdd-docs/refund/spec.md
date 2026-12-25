# refund —— 已付款的訂單可以退一部分或全部

## 需求決議

- 目標：客人買了好幾杯、只想退其中幾杯時，店員可以只退那幾杯的錢。
- 角色：店員（之後由店務頁面呼叫，這次只做服務這一層）。
- 步驟：
  1. 新增 `refundOrder(orderId, cups, { gateway, mailer, now })`，非同步；`gateway`、`mailer` 的注入方式跟 `payOrder` 一樣。
  2. 「已付款」與「部分退款」可以退；其他狀態 → ValidationError「只有已付款的訂單可以退款」。已經取餐的也可以退（做錯了要退錢）。
  3. 期限：付款那天是第 0 天，第 7 天整天都還可以退，第 8 天起 → ValidationError「付款超過 7 天，不能退款」。以日曆日算，不是 168 小時。
  4. 杯數：1 到還沒退的杯數之間的整數，不符 → ValidationError「退款杯數須為 1 到 N」，N 是還可以退的杯數。
  5. 金額：實付金額（折扣後）× 這次杯數 ÷ 總杯數，無條件捨去到整數；退到最後一杯時，退「實付減掉已經退的」，各次加起來剛好等於實付。
  6. 成功：訂單的 `refunds` 多一筆 `{ refundId, cups, amount, at }`；全部退完狀態改「已退款」，還有剩改「部分退款」。寄一封退款通知信，寄信失敗不影響退款。
  7. 金流失敗 → PaymentError「退款失敗，請稍後再試」，訂單維持原樣，原始錯誤留在 `cause`。
  8. 同一筆訂單的退款還在等金流時又送一次 → ValidationError「這筆訂單正在退款，請稍候」。
  9. 部分退款後，剩下的杯數照樣可以取餐。
  10. 會員點數照沒退的金額算；全部退完是 0 點。
  11. 營業日報：退款扣在「退款那天」，付款那天的數字不回頭改。筆數、杯數、`gross` 照付款算，不因退款減少；另外多 `refunded`（那天退出去的錢）與 `net`（`gross - refunded`，可以是負的）。文字版那天有退款才多「　退款 NT$60　淨額 NT$360」。
- 實例：
  - 珍珠奶茶 3 杯實付 180 元，退 1 杯 → 60 元、「部分退款」
  - 紅茶 3 杯用 TEA90 實付 95 元，一杯一杯退 → 31、31、33 元、「已退款」
  - 2026-12-22 付款：12-29 可以退，12-30 不行
  - 12-22 付 180 元、12-23 退 60 元 → 22 日的日報還是 180；23 日收 0、退 60、淨額 -60
- 要用到的資料：訂單本身、當初付款的 `paymentId`，都在既有的訂單資料裡。
- 範圍：不含店務頁面、不含指定哪一杯、不含退款原因、不含撤回退款。
- ［實測代答］檢查順序：訂單存在 → 是否正在退款 → 狀態 → 期限 → 杯數。
- ［實測代答］日報的負數照 `money` 現在的樣子顯示（`NT$-60`）。
- ［實測代答］金流丟錯就是一定沒退成（`src/payments/gateway.js` 的約定），不用另外對帳；單一行程執行（`README.md`），「正在退款」記在記憶體就好。
- ［實測代答］這次不檢查操作者身分，由之後的呼叫端負責。

## 建議做法：A) 退款自成一個模組，訂單只多一個 `refunds` 欄位

新增 `src/refunds/`：`refundPolicy.js` 放規則（能不能退、退多少、已經退了多少），`refundService.js` 放流程（金流 → 存檔 → 寄信）。點數與日報用 `refundPolicy.js`／訂單的 `refunds` 算，不另外存一份。

- 資料來源：
  - 訂單、狀態、付款日、付款單號：`getOrder`（`src/orders/orderService.js:32-36`）
  - 金流：`gateway.refund(paymentId, amount)`，介面文件在 `src/payments/gateway.js:1-13`
- 欄位存哪（`orderStore` 的訂單紀錄，記憶體物件欄位）：
  - 退款紀錄：新增 `refunds`，陣列，每筆 `refundId, cups, amount, at`；沒退過的訂單沒有這個欄位
  - 狀態：既有 `status`，新值「部分退款」「已退款」
- 沿用：`getOrder`、`store.save`、`notify`、`money`／`ymd`、`isIntInRange`、`ValidationError`／`PaymentError`
- 元件規範：無

## 改動範圍

- 既有行為：
  - `markPickedUp`：「部分退款」也可以取餐（原本只有「已付款」）
  - `pointsOf`：「部分退款」的訂單也算點，金額先扣掉退款
  - `dailySales`：回傳多 `refunded`、`net`；`dailySalesText`：那天有退款才多一段
- 會改的既有檔／表：
  - `src/orders/orderService.js`（`STATUS` 兩個新值、`markPickedUp`）
  - `src/members/points.js`（`pointsOf`）
  - `src/reports/salesReport.js`（`dailySales`、`dailySalesText`）
  - `src/notify/mailer.js`（新增 `refundMail`）
  - `features/steps/order.steps.js`（只新增 step）、`tests/helpers/fakes.js`（替身加 `refund`）
- 連帶影響：`src/orders/orderHistory.js` 直接顯示狀態文字，會出現「部分退款」「已退款」，不用改
- 既有測試：`tests/salesReport.test.js` 的兩處 `toEqual` 多 `refunded`、`net`；`tests/points.test.js` 只新增
- 不動：`src/orders/orderStore.js`、`src/payments/`、既有 step 的措辭、`features/order.feature`

## 驗收條件

```gherkin
# feature-id: refund
Feature: 部分退款

  Background:
    Given 今天是 2026-12-22
    And 客人已付款買了 3 杯珍珠奶茶

  Scenario: 退一部分
    When 客人退 1 杯
    Then 各次退款金額是 60 元
    And 訂單狀態是「部分退款」

  Scenario: 分次退完，加起來剛好等於實付
    Given 客人用優惠券 TEA90 買了 3 杯紅茶並付款
    When 客人退 1 杯
    And 客人退 1 杯
    And 客人退 1 杯
    Then 各次退款金額是 31 元、31 元、33 元
    And 訂單狀態是「已退款」

  Scenario: 第 7 天還可以退
    Given 今天是 2026-12-29
    When 客人退 1 杯
    Then 訂單狀態是「部分退款」

  Scenario: 第 8 天不能退
    Given 今天是 2026-12-30
    When 客人退 1 杯
    Then 退款失敗，訊息是「付款超過 7 天，不能退款」
    And 這筆訂單查到的狀態是「已付款」

  Scenario: 超過還可以退的杯數
    When 客人退 1 杯
    And 客人退 3 杯
    Then 退款失敗，訊息是「退款杯數須為 1 到 2」

  Scenario: 還沒付款不能退
    Given 客人買了 2 杯紅茶還沒付款
    When 客人退 1 杯
    Then 退款失敗，訊息是「只有已付款的訂單可以退款」

  Scenario: 全部退完就不能再退
    When 客人退 3 杯
    And 客人退 1 杯
    Then 退款失敗，訊息是「只有已付款的訂單可以退款」
    And 這筆訂單查到的狀態是「已退款」

  Scenario: 金流退款失敗，訂單維持原樣
    Given 金流的退款功能故障
    When 客人退 1 杯
    Then 退款失敗，訊息是「退款失敗，請稍後再試」
    And 這筆訂單查到的狀態是「已付款」

  Scenario: 部分退款後還可以取餐
    When 客人退 1 杯
    And 客人取餐
    Then 取餐時間是 2026-12-22

  Scenario: 點數照沒退的金額算
    When 客人退 1 杯
    Then 客人的點數是 12 點

  Scenario: 退款扣在退款那天的日報
    Given 今天是 2026-12-23
    When 客人退 1 杯
    Then 2026-12-22 的日報是「2026/12/22　1 筆 3 杯　NT$180」
    And 2026-12-23 的日報是「2026/12/23　0 筆 0 杯　NT$0　退款 NT$60　淨額 NT$-60」
```

驗收層：application service（`src/refunds/refundService.js`、`src/orders/orderService.js`、`src/members/points.js`、`src/reports/salesReport.js` 的匯出函式）

## 交付範圍

只交程式碼（含單元／BDD 測試）。不含店務頁面、部署。
