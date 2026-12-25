import { beforeEach, expect, it } from 'vitest'
import { createOrder, getOrder } from '../src/orders/orderService.js'
import { reset, save } from '../src/orders/orderStore.js'
import { payOrder } from '../src/payments/checkout.js'
import { fakeMailer } from './helpers/fakes.js'

const now = new Date(2026, 11, 22, 10)
const create = (extra) => createOrder({ item: '紅茶', qty: 3, email: 'amy@example.com', ...extra }, { now })
beforeEach(() => reset())

it('[coupon] 折扣算進金額了，但訂單沒有記用了哪張券', () => {
  const order = create({ coupon: 'TEA90' })
  expect(order.total).toBe(95)
  expect(JSON.stringify(order)).not.toContain('TEA90')
})

it('[paying] 等刷卡時還是「待付款」，這時改了金額，刷的是舊的', async () => {
  const { id } = create()
  let charged
  const gateway = {
    charge: async (amount) => {
      charged = amount
      expect(getOrder(id).status).toBe('待付款')
      save({ ...getOrder(id), qty: 1, total: 35 })
      return { paymentId: 'P1' }
    },
  }
  const paid = await payOrder(id, { gateway, mailer: fakeMailer(), now })
  expect([charged, paid.total, paid.status]).toEqual([105, 35, '已付款'])
})
