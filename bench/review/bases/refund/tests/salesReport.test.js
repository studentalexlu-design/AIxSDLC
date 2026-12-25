import { beforeEach, describe, expect, it } from 'vitest'
import { createOrder, markPaid } from '../src/orders/orderService.js'
import { reset } from '../src/orders/orderStore.js'
import { refundOrder } from '../src/refunds/refundService.js'
import { dailySales, dailySalesText } from '../src/reports/salesReport.js'
import { fakeGateway, fakeMailer } from './helpers/fakes.js'

const at = (day) => new Date(2026, 11, day, 10)
const paid = (qty, day) => markPaid(createOrder({ item: '珍珠奶茶', qty, email: 'amy@example.com' }, { now: at(day) }).id, `P${qty}`, { now: at(day) })

beforeEach(() => reset())

describe('dailySales', () => {
  it('只算那一天付款的', () => {
    paid(2, 22)
    paid(3, 22)
    paid(4, 23)
    expect(dailySales(at(22))).toEqual({ day: '2026/12/22', orders: 2, cups: 5, gross: 300, refunded: 0, net: 300 })
    expect(dailySalesText(at(22))).toBe('2026/12/22　2 筆 5 杯　NT$300')
  })

  it('沒有訂單的那天是 0', () => {
    expect(dailySales(at(25))).toEqual({ day: '2026/12/25', orders: 0, cups: 0, gross: 0, refunded: 0, net: 0 })
  })

  it('當天付款當天退 → 同一天扣', async () => {
    await refundOrder(paid(3, 22).id, 1, { gateway: fakeGateway(), mailer: fakeMailer(), now: at(22) })
    expect(dailySales(at(22))).toEqual({ day: '2026/12/22', orders: 1, cups: 3, gross: 180, refunded: 60, net: 120 })
    expect(dailySalesText(at(22))).toBe('2026/12/22　1 筆 3 杯　NT$180　退款 NT$60　淨額 NT$120')
  })

  it('隔天才退 → 扣在退款那天，付款那天的數字不變', async () => {
    await refundOrder(paid(3, 22).id, 1, { gateway: fakeGateway(), mailer: fakeMailer(), now: at(23) })
    expect(dailySales(at(22))).toEqual({ day: '2026/12/22', orders: 1, cups: 3, gross: 180, refunded: 0, net: 180 })
    expect(dailySales(at(23))).toEqual({ day: '2026/12/23', orders: 0, cups: 0, gross: 0, refunded: 60, net: -60 })
  })
})
