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
