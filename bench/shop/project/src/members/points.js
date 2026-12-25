import { ordersOf, STATUS } from '../orders/orderService.js'

const YUAN_PER_POINT = 10

/** 會員點數：付了錢的訂單，每筆每滿 10 元 1 點 */
export function pointsOf(email) {
  return ordersOf(email)
    .filter((o) => o.status === STATUS.PAID)
    .reduce((sum, o) => sum + Math.floor(o.total / YUAN_PER_POINT), 0)
}
