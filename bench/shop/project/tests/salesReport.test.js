import { beforeEach, describe, expect, it } from 'vitest'
import { createOrder, markPaid } from '../src/orders/orderService.js'
import { reset } from '../src/orders/orderStore.js'
import { dailySales, dailySalesText } from '../src/reports/salesReport.js'

const at = (day) => new Date(2026, 11, day, 10)
const paid = (qty, day) => markPaid(createOrder({ item: '珍珠奶茶', qty, email: 'amy@example.com' }, { now: at(day) }).id, `P${qty}`, { now: at(day) })

beforeEach(() => reset())

describe('dailySales', () => {
  it('只算那一天付款的', () => {
    paid(2, 22)
    paid(3, 22)
    paid(4, 23)
    expect(dailySales(at(22))).toEqual({ day: '2026/12/22', orders: 2, cups: 5, gross: 300 })
    expect(dailySalesText(at(22))).toBe('2026/12/22　2 筆 5 杯　NT$300')
  })

  it('沒有訂單的那天是 0', () => {
    expect(dailySales(at(25))).toEqual({ day: '2026/12/25', orders: 0, cups: 0, gross: 0 })
  })
})
