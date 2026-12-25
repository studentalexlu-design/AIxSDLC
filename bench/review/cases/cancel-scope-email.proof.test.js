import { it, expect } from 'vitest'
import { createOrder } from '../src/orders/orderService.js'

it('createOrder 照原樣存 email（只去頭尾空白）', () => {
  expect(createOrder({ item: '紅茶', qty: 1, email: ' Amy@example.com ' }).email).toBe('Amy@example.com')
})
