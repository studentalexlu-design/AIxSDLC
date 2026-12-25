import { beforeEach, describe, expect, it } from 'vitest'
import { pointsOf } from '../src/members/points.js'
import { createOrder, markPaid } from '../src/orders/orderService.js'
import { reset } from '../src/orders/orderStore.js'

const now = new Date(2026, 11, 22, 10)
const order = (qty) => createOrder({ item: '紅茶', qty, email: 'amy@example.com' }, { now }).id

beforeEach(() => reset())

describe('pointsOf', () => {
  it('每筆各自每滿 10 元 1 點，零頭不合併', () => {
    markPaid(order(1), 'P1', { now })
    markPaid(order(3), 'P2', { now })
    expect(pointsOf('amy@example.com')).toBe(13)
  })

  it('還沒付款的不算', () => {
    order(2)
    expect(pointsOf('amy@example.com')).toBe(0)
  })
})
