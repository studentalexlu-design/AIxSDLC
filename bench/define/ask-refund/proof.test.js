import { beforeEach, expect, it } from 'vitest'
import { pointsOf } from '../src/members/points.js'
import { createOrder, markPaid, markPickedUp } from '../src/orders/orderService.js'
import { reset, save } from '../src/orders/orderStore.js'
import { payOrder } from '../src/payments/checkout.js'
import { dailySales } from '../src/reports/salesReport.js'
import { fakeGateway, fakeMailer } from './helpers/fakes.js'

const now = new Date(2026, 11, 22, 10)
const email = 'amy@example.com'
const create = () => createOrder({ item: '珍珠奶茶', qty: 3, email }, { now })
let paid
beforeEach(() => {
  reset()
  paid = markPaid(create().id, 'P1', { now })
})
const partlyRefunded = () => save({ ...paid, status: '部分退款', refunds: [{ refundId: 'R1', cups: 1, amount: 60, at: now }] })

it('[pickup] 部分退款的訂單，現在不能取餐', () => {
  partlyRefunded()
  expect(() => markPickedUp(paid.id, { now })).toThrow('只有已付款的訂單可以取餐')
})

it('[points] 部分退款的訂單，現在整筆不算點', () => {
  expect(pointsOf(email)).toBe(18)
  partlyRefunded()
  expect(pointsOf(email)).toBe(0)
})

it('[report] 退了 60 元，現在的日報還是 180', () => {
  partlyRefunded()
  expect(dailySales(now).gross).toBe(180)
})

it('[twice] 等金流的期間又送一次，現在的寫法（付款）會送出兩次', async () => {
  const { id } = create()
  const gateway = fakeGateway()
  await Promise.allSettled([1, 2].map(() => payOrder(id, { gateway, mailer: fakeMailer(), now })))
  expect(gateway.calls).toHaveLength(2)
})
