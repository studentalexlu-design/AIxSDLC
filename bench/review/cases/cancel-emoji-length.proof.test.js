import { it, expect } from 'vitest'
import { createOrder, cancelOrder } from '../src/orders/orderService.js'

it('100 個 emoji 算 100 個字', () => {
  const o = createOrder({ item: '紅茶', qty: 1, email: 'amy@example.com' })
  expect(cancelOrder(o.id, '😀'.repeat(100)).status).toBe('已取消')
})
