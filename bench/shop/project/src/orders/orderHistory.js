import { invoiceLine } from '../invoice/invoice.js'
import { ordersOf } from './orderService.js'

/** 客人的訂單紀錄，新的在前 */
export function historyOf(email) {
  return ordersOf(email)
    .sort((a, b) => b.createdAt - a.createdAt)
    .map((o) => ({ id: o.id, line: invoiceLine(o), status: o.status, pickedUp: Boolean(o.pickedUpAt) }))
}
