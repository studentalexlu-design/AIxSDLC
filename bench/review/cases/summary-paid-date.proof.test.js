import { it, expect } from 'vitest'
import { createOrder, markPaid, getOrderSummary } from '../src/orders/orderService.js'

const make = () => createOrder({ item: '紅茶', qty: 1, email: 'amy@example.com' }, { now: new Date(2026, 11, 22, 10) })

it('隔天才付款 → 仍顯示下單日', () => {
  const o = make()
  markPaid(o.id, { now: new Date(2026, 11, 23, 10) })
  expect(getOrderSummary(o.id)).toContain('2026/12/22 下單')
})
