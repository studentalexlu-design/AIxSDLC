import { it, expect } from 'vitest'
import { createOrder, cancelOrder } from '../src/orders/orderService.js'

it('2000 筆取消單號都不重複', () => {
  const nos = new Set()
  for (let i = 0; i < 2000; i++) {
    const o = createOrder({ item: '紅茶', qty: 1, email: 'amy@example.com' })
    nos.add(cancelOrder(o.id, '買錯了').cancelNo)
  }
  expect(nos.size).toBe(2000)
})
