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

it('退 1 杯之後，剩下的可以取餐', async () => {
  await refund(1)
  markPickedUp(id, { now: at(22) })
  expect(getOrder(id).pickedUpAt).toEqual(at(22))
})
