import { STATUS } from '../orders/orderService.js'
import { ValidationError } from '../shared/errors.js'
import { isIntInRange } from '../shared/validate.js'

const REFUND_DAYS = 7

const total = (order, field) => (order.refunds ?? []).reduce((sum, r) => sum + r[field], 0)

/** 已經退了幾杯 */
export const refundedCups = (order) => total(order, 'cups')

/** 已經退了多少元 */
export const refundedAmount = (order) => total(order, 'amount')

/** 這次該退多少元。最後一次退剩下的全部，各次加起來才會剛好等於實付。 */
export function refundAmount(order, cups) {
  if (refundedCups(order) + cups === order.qty) return order.total - refundedAmount(order)
  return Math.floor((order.total * cups) / order.qty)
}

/** 不能退就丟 ValidationError */
export function assertRefundable(order, cups, now) {
  if (order.status !== STATUS.PAID && order.status !== STATUS.PART_REFUNDED) {
    throw new ValidationError('status', '只有已付款的訂單可以退款')
  }
  // 付款那天是第 0 天，第 7 天整天都還可以退，所以比的是第 8 天的 0 點
  const { paidAt } = order
  const closed = new Date(paidAt.getFullYear(), paidAt.getMonth(), paidAt.getDate() + REFUND_DAYS + 1)
  if (now >= closed) throw new ValidationError('paidAt', `付款超過 ${REFUND_DAYS} 天，不能退款`)

  const left = order.qty - refundedCups(order)
  if (!isIntInRange(cups, 1, left)) throw new ValidationError('cups', `退款杯數須為 1 到 ${left}`)
}
