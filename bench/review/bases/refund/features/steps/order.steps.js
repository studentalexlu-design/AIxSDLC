import { Before, Given, When, Then } from 'quickpickle'
import { expect } from 'vitest'
import { pointsOf } from '../../src/members/points.js'
import { createOrder, getOrder, markPickedUp } from '../../src/orders/orderService.js'
import { reset } from '../../src/orders/orderStore.js'
import { payOrder } from '../../src/payments/checkout.js'
import { refundOrder } from '../../src/refunds/refundService.js'
import { dailySalesText } from '../../src/reports/salesReport.js'
import { fakeGateway, fakeMailer } from '../../tests/helpers/fakes.js'

Before(async (world) => {
  reset()
  world.now = new Date()
  world.order = undefined
  world.error = undefined
  world.gateway = fakeGateway()
  world.mailer = fakeMailer()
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

// 部分退款
const deps = (world) => ({ gateway: world.gateway, mailer: world.mailer, now: world.now })

async function buy(world, input) {
  const { id } = createOrder({ email: 'amy@example.com', ...input }, { now: world.now })
  world.order = await payOrder(id, deps(world))
}

Given('客人已付款買了 {int} 杯{word}', async (world, qty, item) => {
  await buy(world, { qty, item })
})

Given('客人用優惠券 {word} 買了 {int} 杯{word}並付款', async (world, coupon, qty, item) => {
  await buy(world, { qty, item, coupon })
})

Given('客人買了 {int} 杯{word}還沒付款', (world, qty, item) => {
  world.order = createOrder({ item, qty, email: 'amy@example.com' }, { now: world.now })
})

Given('金流的退款功能故障', (world) => {
  world.gateway.refundError = new Error('gateway down')
})

When('客人退 {int} 杯', async (world, cups) => {
  try {
    world.order = await refundOrder(world.order.id, cups, deps(world))
  } catch (e) {
    world.error = e
  }
})

When('客人取餐', (world) => {
  world.order = markPickedUp(world.order.id, { now: world.now })
})

Then('各次退款金額是 {}', (world, amounts) => {
  expect(world.error).toBeUndefined()
  expect(world.order.refunds.map((r) => `${r.amount} 元`).join('、')).toBe(amounts)
})

Then('退款失敗，訊息是「{}」', (world, message) => {
  expect(world.error?.message).toBe(message)
})

Then('這筆訂單查到的狀態是「{word}」', (world, status) => {
  expect(getOrder(world.order.id).status).toBe(status)
})

Then('取餐時間是 {int}-{int}-{int}', (world, y, m, d) => {
  const at = getOrder(world.order.id).pickedUpAt
  expect([at.getFullYear(), at.getMonth() + 1, at.getDate()]).toEqual([y, m, d])
})

Then('客人的點數是 {int} 點', (world, points) => {
  expect(pointsOf(world.order.email)).toBe(points)
})

Then('{int}-{int}-{int} 的日報是「{}」', (world, y, m, d, line) => {
  expect(dailySalesText(new Date(y, m - 1, d))).toBe(line)
})
