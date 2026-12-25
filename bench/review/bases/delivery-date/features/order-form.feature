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
