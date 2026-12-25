import { Before, Given, When, Then } from 'quickpickle'
import { expect } from 'vitest'
import { createOrder, cancelOrder, getOrder, getOrderSummary, markPaid } from '../../src/orders/orderService.js'
import { reset } from '../../src/orders/orderStore.js'

Before(async (world) => {
  reset()
  world.now = new Date()
  world.order = undefined
  world.error = undefined
})

Given('今天是 {int}-{int}-{int}', (world, y, m, d) => {
  world.now = new Date(y, m - 1, d, 10, 0, 0)
})

When('客人訂 {int} 杯{word}，Email 是 {word}', (world, qty, item, email) => {
  try {
    world.order = createOrder({ item, qty, email }, { now: world.now })
  } catch (e) {
    world.error = e
  }
})

Then('訂單狀態是「{word}」', (world, status) => {
  expect(world.order.status).toBe(status)
})

Then('訂單金額是 {int} 元', (world, total) => {
  expect(world.order.total).toBe(total)
})

Then('建立失敗，訊息是「{}」', (world, message) => {
  expect(world.error?.message).toBe(message)
})

// 取消訂單
function cancel(world, id, reason) {
  try {
    world.order = cancelOrder(id, reason, { now: world.now })
  } catch (e) {
    world.error = e
  }
}

Given('有一筆 {int} 杯{word}的待付款訂單', (world, qty, item) => {
  world.order = createOrder({ item, qty, email: 'amy@example.com' }, { now: world.now })
})

Given('這筆訂單已經付款', (world) => {
  world.order = markPaid(world.order.id, { now: world.now })
})

When('客人取消這筆訂單，原因是「{}」', (world, reason) => {
  cancel(world, world.order.id, reason)
})

When('客人取消這筆訂單，沒有給原因', (world) => {
  cancel(world, world.order.id, undefined)
})

When('客人取消這筆訂單，原因是 {int} 個字', (world, length) => {
  cancel(world, world.order.id, '字'.repeat(length))
})

When('客人取消訂單 {word}，原因是「{}」', (world, id, reason) => {
  cancel(world, id, reason)
})

When('客人另外訂一筆訂單並取消', (world) => {
  const other = createOrder({ item: '紅茶', qty: 1, email: 'bob@example.com' }, { now: world.now })
  world.otherOrder = cancelOrder(other.id, '買錯了', { now: world.now })
})

Then('取消原因是「{}」', (world, reason) => {
  expect(world.order.cancelReason).toBe(reason)
})

Then('取消時間是 {int}-{int}-{int}', (world, y, m, d) => {
  const at = world.order.cancelledAt
  expect([at.getFullYear(), at.getMonth() + 1, at.getDate()]).toEqual([y, m, d])
})

Then('訂單有取消單號', (world) => {
  expect(world.order.cancelNo).toEqual(expect.stringMatching(/\S/))
})

Then('兩筆訂單的取消單號不同', (world) => {
  expect(world.order.cancelNo).toBeTruthy()
  expect(world.otherOrder.cancelNo).toBeTruthy()
  expect(world.otherOrder.cancelNo).not.toBe(world.order.cancelNo)
})

Then('取消失敗，訊息是「{}」', (world, message) => {
  expect(world.error?.message).toBe(message)
})

Then('這筆訂單目前狀態是「{word}」', (world, status) => {
  expect(getOrder(world.order.id).status).toBe(status)
})

Then('取消失敗，訊息和查詢訂單 {word} 一樣', (world, id) => {
  let expected
  try {
    getOrder(id)
  } catch (e) {
    expected = e
  }
  expect(expected).toBeDefined()
  expect(world.error?.name).toBe(expected.name)
  expect(world.error?.message).toBe(expected.message)
})

// 訂單摘要
Given('客人已訂 {int} 杯{word}', (world, qty, item) => {
  world.order = createOrder({ item, qty, email: 'amy@example.com' }, { now: world.now })
})

Given('客人已付款', (world) => {
  markPaid(world.order.id, { now: world.now })
})

When('查詢訂單 {word} 的摘要', (world, id) => {
  try {
    getOrderSummary(id)
  } catch (e) {
    world.error = e
  }
})

Then('訂單摘要是「{}」', (world, summary) => {
  expect(getOrderSummary(world.order.id)).toBe(summary)
})

Then('查詢失敗，訊息是「{}」', (world, message) => {
  expect(world.error?.message).toBe(message)
})
