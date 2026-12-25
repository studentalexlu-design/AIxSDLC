import { ValidationError, NotFoundError } from '../shared/errors.js'
import { isValidEmail, isIntInRange } from '../shared/validate.js'
import { money, ymd } from '../shared/fmt.js'
import { priceOf } from './menu.js'
import * as store from './orderStore.js'

export const STATUS = Object.freeze({ PENDING: '待付款', PAID: '已付款' })

/**
 * 建立訂單。now 可注入（測試用）。
 * @param {{ item: string, qty: number, email: string }} input
 */
export function createOrder(input, { now = new Date() } = {}) {
  const { item, qty, email } = input ?? {}
  const price = priceOf(item)
  if (price === undefined) throw new ValidationError('item', '請選擇品項')
  if (!isIntInRange(qty, 1, 20)) throw new ValidationError('qty', '數量須為 1 到 20')
  if (!isValidEmail(email)) throw new ValidationError('email', 'Email 格式不正確')

  return store.save({
    id: store.nextOrderId(),
    item,
    qty,
    email: email.trim(),
    total: price * qty,
    status: STATUS.PENDING,
    createdAt: now,
  })
}

export function getOrder(id) {
  const order = store.find(id)
  if (!order) throw new NotFoundError('訂單', id)
  return order
}

export function markPaid(id, { now = new Date() } = {}) {
  const order = getOrder(id)
  if (order.status !== STATUS.PENDING) throw new ValidationError('status', '只有待付款的訂單可以付款')
  return store.save({ ...order, status: STATUS.PAID, paidAt: now })
}

/** 給客服看的一行摘要；待付款是常態，其他狀態才標在尾端。 */
export function getOrderSummary(orderId) {
  const order = getOrder(orderId)
  const summary = `${order.item} x${order.qty}，共 ${money(order.total)}，${ymd(order.createdAt)} 下單`
  return order.status === STATUS.PENDING ? summary : `${summary}（${order.status}）`
}
