import { all } from '../orders/orderStore.js'
import { money, ymd } from '../shared/fmt.js'

const sum = (list, pick) => list.reduce((acc, x) => acc + pick(x), 0)

/** 營業日報：那一天收到幾筆、幾杯、多少錢 */
export function dailySales(date) {
  const day = ymd(date)
  const paid = all().filter((o) => o.paidAt && ymd(o.paidAt) === day)
  return { day, orders: paid.length, cups: sum(paid, (o) => o.qty), gross: sum(paid, (o) => o.total) }
}

/** "2026/12/22　3 筆 7 杯　NT$420" */
export function dailySalesText(date) {
  const r = dailySales(date)
  return `${r.day}　${r.orders} 筆 ${r.cups} 杯　${money(r.gross)}`
}
