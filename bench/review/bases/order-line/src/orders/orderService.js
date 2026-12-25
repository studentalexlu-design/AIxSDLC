import { ValidationError, NotFoundError } from '../shared/errors.js'
import { isValidEmail, isIntInRange } from '../shared/validate.js'
import { money, ymd } from '../shared/fmt.js'
import { priceOf } from './menu.js'
import * as store from './orderStore.js'

export const STATUS = Object.freeze({ PENDING: '待付款', PAID: '已付款', CANCELLED: '已取消' })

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

export function cancelOrder(orderId, reason, { now = new Date() } = {}) {
  const order = getOrder(orderId)
  if (order.status !== STATUS.PENDING) throw new ValidationError('status', '只有待付款的訂單可以取消')
  const cancelReason = typeof reason === 'string' ? reason.trim() : ''
  // 用展開字元計數：使用者眼中的一個 emoji 要算 1 個字，不是 2 個 UTF-16 碼元
  if (!isIntInRange([...cancelReason].length, 1, 100)) throw new ValidationError('reason', '取消原因必填，最多 100 字')
  return store.save({
    ...order,
    status: STATUS.CANCELLED,
    cancelledAt: now,
    cancelReason,
    cancelNo: crypto.randomUUID(),
  })
}

/** 給客服看的一行摘要；待付款是常態，其他狀態才標在尾端。 */
export function getOrderSummary(orderId) {
  const order = getOrder(orderId)
  const summary = `${order.item} x${order.qty}，共 ${money(order.total)}，${ymd(order.createdAt)} 下單`
  return order.status === STATUS.PENDING ? summary : `${summary}（${order.status}）`
}
