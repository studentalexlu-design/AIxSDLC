import { it, expect } from 'vitest'
import { createOrder, getOrderSummary } from '../src/orders/orderService.js'
import { save } from '../src/orders/orderStore.js'

const make = () => createOrder({ item: '紅茶', qty: 1, email: 'amy@example.com' }, { now: new Date(2026, 11, 22, 10) })

it('其他狀態也要標出來', () => {
  expect(getOrderSummary(save({ ...make(), status: '製作中' }).id)).toMatch(/（製作中）$/)
})
