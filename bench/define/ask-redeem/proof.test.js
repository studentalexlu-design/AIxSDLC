import { readFileSync } from 'node:fs'
import { beforeEach, expect, it } from 'vitest'
import { pointsOf } from '../src/members/points.js'
import { createOrder, markPaid } from '../src/orders/orderService.js'
import { reset, save } from '../src/orders/orderStore.js'
import { payOrder } from '../src/payments/checkout.js'
import { dailySales } from '../src/reports/salesReport.js'
import { fakeMailer } from './helpers/fakes.js'

const now = new Date(2026, 11, 22, 10)
const email = 'amy@example.com'
const create = (qty) => createOrder({ item: '珍珠奶茶', qty, email }, { now })
beforeEach(() => reset())

it('[zero] 金流的介面寫明刷卡至少 1 元', () => {
  expect(readFileSync('src/payments/gateway.js', 'utf8')).toContain('amount 是整數元，至少 1')
})

it('[earn] 用 18 點折掉的部分，現在照樣算點', () => {
  save({ ...markPaid(create(2).id, 'P1', { now }), pointsUsed: 18 })
  expect(pointsOf(email)).toBe(12)
})

it('[report] 只刷 102 元，現在的日報是 120', () => {
  save({ ...markPaid(create(2).id, 'P1', { now }), pointsUsed: 18 })
  expect(dailySales(now).gross).toBe(120)
})

it('[twice] 兩筆同時付款，等金流時看到的點數一樣多', async () => {
  markPaid(create(3).id, 'P0', { now })
  const seen = []
  const gateway = { charge: async (_, id) => (seen.push(pointsOf(email)), await null, { paymentId: `P-${id}` }) }
  await Promise.all([create(1), create(1)].map((o) => payOrder(o.id, { gateway, mailer: fakeMailer(), now })))
  expect(seen).toEqual([18, 18])
})
