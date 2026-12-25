import { money, ymd } from '../shared/fmt.js'

/** 發票上的一行："珍珠奶茶 x2　NT$120　2026/12/22" */
export function invoiceLine(order) {
  return `${order.item} x${order.qty}　${money(order.total)}　${ymd(order.createdAt)}`
}
