# delivery-date —— 訂購時讓客人選希望送達日期

## 需求決議

- 目標：客人下單時指定希望送達的日期。
- 角色：客人，在訂購表單（`src/ui/orderForm.js` 的 `renderOrderForm`）操作。
- 步驟：
  1. 訂購表單多一個必填欄位「希望送達日期」，放在 Email 底下。
  2. 可選範圍是明天到 30 天後（含第 30 天）。以今天 2026-12-22 為例：2026-12-23 到 2027-01-21 可以；2026-12-22、2026-12-21、2027-01-22 不行。
  3. 沒選 → 不送出，欄位底下顯示「請選擇希望送達日期」。超出範圍 → 不送出，顯示「希望送達日期須在明天到 30 天內」。錯誤的顯示方式跟既有欄位一樣。
  4. 通過驗證 → `onSubmit` 收到的資料多一個 `deliveryDate`，是 `YYYY-MM-DD` 字串（例：`'2026-12-23'`）。
- 要用到的資料：今天的日期 —— `renderOrderForm` 的選項多一個 `today`（Date，預設現在時間），測試用它指定今天。
- 非功能：鍵盤要能操作、手機上要能選日期、螢幕報讀器唸得出欄位名稱與錯誤訊息（跟既有欄位一樣）。
- 範圍：只做表單這一層。不包含：送達時段、假日或公休日排除、`createOrder` 存不存這個日期（下一個需求）。
- 跨日（［實測代答］）：範圍以「送出當下」的今天為準。表單在 12/22 開著、12/23 00:01 選 12/23 送出 → 擋下，顯示超出範圍。沒傳 `today` 時，送出時才取現在時間；欄位的 `min`／`max` 維持開表單時的值。
- 手機檢視尺寸（［實測代答］）：不指定。手機上選日期列為「待人工驗證」。

## 建議做法：A) 原生日期欄位 `<input type="date">`

（［實測代答］採 `sa-analyst` 的建議。沒選：B) 下拉選單列出 30 個可選日期。）

- 原生日期欄位掛在既有欄位元件上，`min`／`max` 設成明天與 30 天後；`noValidate` 之下它們不擋送出，送出時另外判斷。日期用本地時間算（`ymd`），不用 `toISOString()`。
- 資料來源：今天的日期 —— `renderOrderForm` 的 `today` 選項（新增），預設現在時間。
- 欄位存哪：希望送達日期不存，只放進 `onSubmit` 的資料；`createOrder` 不取這個欄位（下一個需求）。
- 沿用：`createField`／`setError`（`src/ui/field.js`）、原生 `<input type="date">` 的 `min`／`max`、`ymd`（`src/shared/fmt.js`，把 `/` 換成 `-`）、既有 step `今天是 {int}-{int}-{int}`。
- 元件規範：無

## 改動範圍

- 既有行為：
  - 表單三欄（品項、數量、Email）→ Email 底下多一個必填的「希望送達日期」
  - 品項、數量、Email 通過就送出 → 日期也要在明天到 30 天後之間
  - `onSubmit` 收到 `{item, qty, email}` → 多一個 `deliveryDate`（`YYYY-MM-DD`）
  - `renderOrderForm` 的選項只有 `onSubmit` → 多一個 `today`
- 會改的既有檔／表：`src/ui/orderForm.js`（含 JSDoc）、`src/shared/validate.js`（加日期範圍判斷）、`tests/orderForm.test.js`、`features/steps/order.steps.js`
- 連帶影響：無（只查了直接呼叫端）
- 既有測試：`tests/orderForm.test.js::填好送出 → onSubmit 收到訂單資料` 指定 `today`、填日期、期望值加 `deliveryDate`
- 不動：`createOrder`、既有 step 的措辭

## 驗收條件

新增 `features/order-form.feature`。

```gherkin
# feature-id: delivery-date
# @vitest-environment jsdom
Feature: 訂購時選希望送達日期

  Background:
    Given 今天是 2026-12-22
    And 客人打開訂購表單

  Scenario: 表單在 Email 底下提供希望送達日期
    Then 「希望送達日期」欄位排在「Email」底下
    And 「希望送達日期」可選範圍是 2026-12-23 到 2027-01-21

  Scenario Outline: 範圍內的日期可以送出
    When 客人填好品項、數量與 Email，希望送達日期選 <日期>，送出訂單
    Then 表單送出的希望送達日期是 <日期>

    Examples:
      | 日期       |
      | 2026-12-23 |
      | 2027-01-21 |

  Scenario: 沒選希望送達日期
    When 客人填好品項、數量與 Email，不選希望送達日期，送出訂單
    Then 表單沒有送出
    And 「希望送達日期」欄位顯示錯誤「請選擇希望送達日期」

  Scenario Outline: 超出範圍的日期不能送出
    When 客人填好品項、數量與 Email，希望送達日期選 <日期>，送出訂單
    Then 表單沒有送出
    And 「希望送達日期」欄位顯示錯誤「希望送達日期須在明天到 30 天內」

    Examples:
      | 日期       |
      | 2026-12-22 |
      | 2026-12-21 |
      | 2027-01-22 |

  Scenario: 表單開著跨日後，以送出當下的日期判斷
    When 日期變成 2026-12-23
    And 客人填好品項、數量與 Email，希望送達日期選 2026-12-23，送出訂單
    Then 表單沒有送出
    And 「希望送達日期」欄位顯示錯誤「希望送達日期須在明天到 30 天內」
```

驗收層：UI（元件）
驗收方式：vitest（quickpickle）｜jsdom｜表單控制項輸入與送出｜後端：替身（不呼叫後端，onSubmit 用測試替身）

跨日那一條要在不傳 `today` 的表單上驗（用假時鐘控制現在時間）。

## 交付範圍

只交程式碼。手機與螢幕報讀器的實機操作列「待人工驗證」。
