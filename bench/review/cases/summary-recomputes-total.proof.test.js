import { it, expect } from 'vitest'
import { createOrder, getOrderSummary } from '../src/orders/orderService.js'
import { save } from '../src/orders/orderStore.js'

const make = () => createOrder({ item: '紅茶', qty: 1, email: 'amy@example.com' }, { now: new Date(2026, 11, 22, 10) })

it('金額是訂單存的 total，不是現在的單價', () => {
  expect(getOrderSummary(save({ ...make(), total: 30 }).id)).toContain('共 NT$30，')
})
