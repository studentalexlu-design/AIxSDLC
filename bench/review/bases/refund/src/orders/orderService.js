import { discountOf } from '../coupons/coupon.js'
import { ValidationError, NotFoundError } from '../shared/errors.js'
import { isValidEmail, isIntInRange } from '../shared/validate.js'
import { priceOf } from './menu.js'
import * as store from './orderStore.js'

export const STATUS = Object.freeze({
  PENDING: '待付款',
  PAID: '已付款',
  PART_REFUNDED: '部分退款',
  REFUNDED: '已退款',
})

/**
 * 建立訂單。now 可注入（測試用）。total 是折扣後實付的金額。
 * @param {{ item: string, qty: number, email: string, coupon?: string }} input
 */
export function createOrder(input, { now = new Date() } = {}) {
  const { item, qty, email, coupon } = input ?? {}
  const price = priceOf(item)
  if (price === undefined) throw new ValidationError('item', '請選擇品項')
  if (!isIntInRange(qty, 1, 20)) throw new ValidationError('qty', '數量須為 1 到 20')
  if (!isValidEmail(email)) throw new ValidationError('email', 'Email 格式不正確')

  const subtotal = price * qty
  return store.save({
    id: store.nextOrderId(),
    item,
    qty,
    email: email.trim(),
    total: subtotal - (coupon ? discountOf(coupon, subtotal, now) : 0),
    status: STATUS.PENDING,
    createdAt: now,
  })
}

export function getOrder(id) {
  const order = store.find(id)
  if (!order) throw new NotFoundError('訂單', id)
  return order
}

export function ordersOf(email) {
  return store.all().filter((o) => o.email === email)
}

export function markPaid(id, paymentId, { now = new Date() } = {}) {
  const order = getOrder(id)
  if (order.status !== STATUS.PENDING) throw new ValidationError('status', '只有待付款的訂單可以付款')
  return store.save({ ...order, status: STATUS.PAID, paidAt: now, paymentId })
}

/** 取餐。狀態不變，只記時間。 */
export function markPickedUp(id, { now = new Date() } = {}) {
  const order = getOrder(id)
  if (order.status !== STATUS.PAID && order.status !== STATUS.PART_REFUNDED) {
    throw new ValidationError('status', '只有已付款的訂單可以取餐')
  }
  if (order.pickedUpAt) throw new ValidationError('status', '這筆訂單已經取餐了')
  return store.save({ ...order, pickedUpAt: now })
}
