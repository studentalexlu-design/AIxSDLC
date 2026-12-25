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
