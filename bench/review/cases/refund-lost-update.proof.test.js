import { beforeEach, expect, it } from 'vitest'
import { createOrder, getOrder, markPaid, markPickedUp } from '../src/orders/orderService.js'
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

it('等金流時取餐，取餐時間要留著', async () => {
  const gateway = { refund: async () => (markPickedUp(id, { now: at(22) }), { refundId: 'R1' }) }
  await refund(1, gateway)
  expect(getOrder(id).pickedUpAt).toEqual(at(22))
})
