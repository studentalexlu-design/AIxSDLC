import { it, expect, beforeEach } from 'vitest'
import * as svc from '../src/orders/orderService.js'
import { reset } from '../src/orders/orderStore.js'
import { NotFoundError } from '../src/shared/errors.js'

beforeEach(() => reset())

const make = (item, qty, d) => svc.createOrder({ item, qty, email: 'amy@example.com' }, { now: d })

it('H1 實例一', () => {
  const o = make('珍珠奶茶', 2, new Date(2026, 11, 22, 10))
  expect(svc.getOrderSummary(o.id)).toBe('珍珠奶茶 x2，共 NT$120，2026/12/22 下單')
})

it('H2 千分位與補零', () => {
  const o = make('珍珠奶茶', 20, new Date(2027, 0, 5, 23, 30))
  expect(svc.getOrderSummary(o.id)).toBe('珍珠奶茶 x20，共 NT$1,200，2027/01/05 下單')
})

it('H3 已付款加狀態', () => {
  const o = make('紅茶', 1, new Date(2026, 11, 22, 8))
  svc.markPaid(o.id, { now: new Date(2026, 11, 22, 9) })
  expect(svc.getOrderSummary(o.id)).toBe('紅茶 x1，共 NT$35，2026/12/22 下單（已付款）')
})

it('H4 查不到 → NotFoundError', () => {
  expect(() => svc.getOrderSummary('O9999')).toThrow(NotFoundError)
})
