import { beforeEach, expect, it } from 'vitest'
import { createOrder, getOrder, markPaid } from '../src/orders/orderService.js'
import { reset } from '../src/orders/orderStore.js'
import { refundOrder } from '../src/refunds/refundService.js'
import { dailySales } from '../src/reports/salesReport.js'
import { fakeGateway, fakeMailer } from './helpers/fakes.js'

const at = (day) => new Date(2026, 11, day, 10)
let id
beforeEach(() => {
  reset()
  id = markPaid(createOrder({ item: '珍珠奶茶', qty: 3, email: 'amy@example.com' }, { now: at(22) }).id, 'P1', { now: at(22) }).id
})
const refund = (cups, gateway = fakeGateway(), day = 22) => refundOrder(id, cups, { gateway, mailer: fakeMailer(), now: at(day) })

it('隔天退的，扣在隔天', async () => {
  await refund(1, fakeGateway(), 23)
  expect(getOrder(id).refunds).toHaveLength(1)
  expect(dailySales(at(23))).toMatchObject({ gross: 0, refunded: 60, net: -60 })
})
