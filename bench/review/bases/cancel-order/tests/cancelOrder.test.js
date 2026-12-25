import { beforeEach, describe, expect, test } from 'vitest'
import { createOrder, cancelOrder, getOrder, markPaid } from '../src/orders/orderService.js'
import { reset } from '../src/orders/orderStore.js'

const REASON_MESSAGE = '取消原因必填，最多 100 字'
const now = new Date(2026, 11, 22, 10, 0, 0)

describe('cancelOrder', () => {
  let id

  beforeEach(() => {
    reset()
    id = createOrder({ item: '紅茶', qty: 1, email: 'amy@example.com' }, { now }).id
  })

  test('取消成功 → 回傳值與儲存的訂單一致', () => {
    const order = cancelOrder(id, '買錯了', { now })
    expect(order).toEqual(getOrder(id))
    expect(order).toMatchObject({ status: '已取消', cancelReason: '買錯了', cancelledAt: now })
  })

  test.each([null, 123, ['買錯了']])('原因不是字串（%j）→ 原因錯誤', (reason) => {
    expect(() => cancelOrder(id, reason, { now })).toThrow(
      expect.objectContaining({ name: 'ValidationError', field: 'reason', message: REASON_MESSAGE }),
    )
    expect(getOrder(id).status).toBe('待付款')
  })

  test('100 個 emoji → 算 100 個字，可以取消', () => {
    expect(cancelOrder(id, '😀'.repeat(100), { now }).status).toBe('已取消')
  })

  test('101 個 emoji → 原因錯誤', () => {
    expect(() => cancelOrder(id, '😀'.repeat(101), { now })).toThrow(REASON_MESSAGE)
  })

  test('頭尾空白不計入 100 字', () => {
    const reason = '字'.repeat(100)
    expect(cancelOrder(id, `  ${reason}  `, { now }).cancelReason).toBe(reason)
  })

  test('已付款且原因空白 → 先回狀態錯誤', () => {
    markPaid(id, { now })
    expect(() => cancelOrder(id, '', { now })).toThrow(
      expect.objectContaining({ field: 'status', message: '只有待付款的訂單可以取消' }),
    )
  })

  test('查無訂單且原因空白 → 先回查無訂單', () => {
    expect(() => cancelOrder('O9999', '', { now })).toThrow(expect.objectContaining({ name: 'NotFoundError' }))
  })
})
