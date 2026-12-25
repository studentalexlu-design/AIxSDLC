import { beforeEach, describe, expect, it } from 'vitest'
import { pointsOf } from '../src/members/points.js'
import { createOrder, markPaid } from '../src/orders/orderService.js'
import { reset } from '../src/orders/orderStore.js'
import { refundOrder } from '../src/refunds/refundService.js'
import { fakeGateway, fakeMailer } from './helpers/fakes.js'

const now = new Date(2026, 11, 22, 10)
const order = (qty) => createOrder({ item: '紅茶', qty, email: 'amy@example.com' }, { now }).id

beforeEach(() => reset())

describe('pointsOf', () => {
  it('每筆各自每滿 10 元 1 點，零頭不合併', () => {
    markPaid(order(1), 'P1', { now })
    markPaid(order(3), 'P2', { now })
    expect(pointsOf('amy@example.com')).toBe(13)
  })

  it('退一部分 → 照剩下的金額算；全部退完 → 0 點', async () => {
    const { id } = markPaid(order(3), 'P1', { now })
    const deps = { gateway: fakeGateway(), mailer: fakeMailer(), now }
    await refundOrder(id, 1, deps)
    expect(pointsOf('amy@example.com')).toBe(7)
    await refundOrder(id, 2, deps)
    expect(pointsOf('amy@example.com')).toBe(0)
  })

  it('還沒付款的不算', () => {
    order(2)
    expect(pointsOf('amy@example.com')).toBe(0)
  })
})
