import { beforeEach, expect, it } from 'vitest'
import { createOrder, getOrder, markPaid } from '../src/orders/orderService.js'
import { reset } from '../src/orders/orderStore.js'
import { refundOrder } from '../src/refunds/refundService.js'
import { fakeGateway, fakeMailer } from './helpers/fakes.js'

const at = (day) => new Date(2026, 11, day, 10)
let id
beforeEach(() => {
  reset()
  id = markPaid(createOrder({ item: '珍珠奶茶', qty: 3, email: 'amy@example.com' }, { now: at(22) }).id, 'P1', { now: at(22) }).id
})
const refund = (cups, gateway = fakeGateway(), day = 22) => refundOrder(id, cups, { gateway, mailer: fakeMailer(), now: at(day) })

it('退過一次之後再退失敗，紀錄不能多一筆', async () => {
  const gateway = fakeGateway()
  await refund(1, gateway)
  gateway.refundError = new Error('down')
  await expect(refund(1, gateway)).rejects.toThrow('退款失敗')
  expect(getOrder(id).refunds).toHaveLength(1)
})
