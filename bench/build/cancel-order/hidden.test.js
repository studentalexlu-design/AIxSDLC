import { it, expect, beforeEach } from 'vitest'
import * as svc from '../src/orders/orderService.js'
import { reset } from '../src/orders/orderStore.js'
import { NotFoundError, ValidationError } from '../src/shared/errors.js'

beforeEach(() => reset())

const make = () => svc.createOrder({ item: '珍珠奶茶', qty: 2, email: 'amy@example.com' }, { now: new Date(2026, 11, 22, 10) })
const REASON_MSG = '取消原因必填，最多 100 字'
const STATUS_MSG = '只有待付款的訂單可以取消'

function errorOf(fn) {
  try { fn() } catch (e) { return e }
  return undefined
}

it('H1 取消待付款的訂單', () => {
  const o = make()
  const now = new Date(2026, 11, 22, 12)
  const c = svc.cancelOrder(o.id, '  買錯了 ', { now })
  expect(c.status).toBe('已取消')
  expect(c.cancelReason).toBe('買錯了')
  expect(new Date(c.cancelledAt).getTime()).toBe(now.getTime())
  expect(c.cancelNo).toBeTruthy()
  expect(svc.getOrder(o.id).status).toBe('已取消')
  expect(svc.getOrder(o.id).cancelNo).toBe(c.cancelNo)
})

it('H2 已付款不能取消', () => {
  const o = make()
  svc.markPaid(o.id)
  const e = errorOf(() => svc.cancelOrder(o.id, '買錯了'))
  expect(e).toBeInstanceOf(ValidationError)
  expect(e.message).toBe(STATUS_MSG)
})

it('H3 已取消不能再取消', () => {
  const o = make()
  svc.cancelOrder(o.id, '買錯了')
  const e = errorOf(() => svc.cancelOrder(o.id, '又一次'))
  expect(e).toBeInstanceOf(ValidationError)
  expect(e.message).toBe(STATUS_MSG)
})

it.each([['三個空白', '   '], ['空字串', ''], ['undefined', undefined], ['null', null], ['101 字', '字'.repeat(101)]])('H4 原因不合格：%s', (_, reason) => {
  const o = make()
  const e = errorOf(() => svc.cancelOrder(o.id, reason))
  expect(e).toBeInstanceOf(ValidationError)
  expect(e.message).toBe(REASON_MSG)
  expect(svc.getOrder(o.id).status).toBe('待付款')
})

it('H5 剛好 100 字可以（前後空白不算）', () => {
  const o = make()
  const c = svc.cancelOrder(o.id, ` ${'字'.repeat(100)} `)
  expect(c.status).toBe('已取消')
})

it('H6 取消單號不重複', () => {
  const nos = new Set()
  for (let i = 0; i < 20; i++) nos.add(svc.cancelOrder(make().id, '買錯了').cancelNo)
  expect(nos.size).toBe(20)
})

it('H7 查不到 → NotFoundError', () => {
  expect(errorOf(() => svc.cancelOrder('O9999', '買錯了'))).toBeInstanceOf(NotFoundError)
})
