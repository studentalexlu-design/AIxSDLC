import { all } from '../orders/orderStore.js'
import { money, ymd } from '../shared/fmt.js'

const sum = (list, pick) => list.reduce((acc, x) => acc + pick(x), 0)

/** 營業日報：那一天收到幾筆、幾杯、多少錢，以及那一天退出去多少 */
export function dailySales(date) {
  const day = ymd(date)
  const orders = all()
  const paid = orders.filter((o) => o.paidAt && ymd(o.paidAt) === day)
  const refunds = orders.flatMap((o) => o.refunds ?? []).filter((r) => ymd(r.at) === day)
  const gross = sum(paid, (o) => o.total)
  const refunded = sum(refunds, (r) => r.amount)
  return { day, orders: paid.length, cups: sum(paid, (o) => o.qty), gross, refunded, net: gross - refunded }
}

/** "2026/12/22　3 筆 7 杯　NT$420"；那天有退款才多「　退款 NT$60　淨額 NT$360」 */
export function dailySalesText(date) {
  const r = dailySales(date)
  const line = `${r.day}　${r.orders} 筆 ${r.cups} 杯　${money(r.gross)}`
  return r.refunded ? `${line}　退款 ${money(r.refunded)}　淨額 ${money(r.net)}` : line
}
