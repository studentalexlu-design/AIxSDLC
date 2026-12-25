import { ordersOf, STATUS } from '../orders/orderService.js'
import { refundedAmount } from '../refunds/refundPolicy.js'

const YUAN_PER_POINT = 10

/** 會員點數：付了錢的訂單，每筆扣掉退款後每滿 10 元 1 點 */
export function pointsOf(email) {
  return ordersOf(email)
    .filter((o) => o.status === STATUS.PAID || o.status === STATUS.PART_REFUNDED)
    .reduce((sum, o) => sum + Math.floor((o.total - refundedAmount(o)) / YUAN_PER_POINT), 0)
}
