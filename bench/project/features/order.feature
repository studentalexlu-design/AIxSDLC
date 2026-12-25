Feature: 建立訂單

  Scenario: 建立一筆珍珠奶茶訂單
    Given 今天是 2026-12-22
    When 客人訂 2 杯珍珠奶茶，Email 是 amy@example.com
    Then 訂單狀態是「待付款」
    And 訂單金額是 120 元

  Scenario: 數量超過上限
    Given 今天是 2026-12-22
    When 客人訂 21 杯紅茶，Email 是 amy@example.com
    Then 建立失敗，訊息是「數量須為 1 到 20」
