import { notify, refundMail } from '../notify/mailer.js'
import { getOrder, STATUS } from '../orders/orderService.js'
import * as store from '../orders/orderStore.js'
import { PaymentError, ValidationError } from '../shared/errors.js'
import { assertRefundable, refundAmount, refundedCups } from './refundPolicy.js'

// 正在等金流回應的訂單。少了它，同時送兩次會各自通過檢查、退超過買的杯數。
const inFlight = new Set()

/**
 * 退掉一部分或全部的杯數。
 * @param {string} orderId
 * @param {number} cups
 * @param {{ gateway: import('../payments/gateway.js').Gateway, mailer: import('../notify/mailer.js').Mailer, now?: Date }} deps
 */
export async function refundOrder(orderId, cups, { gateway, mailer, now = new Date() }) {
  const order = getOrder(orderId)
  if (inFlight.has(orderId)) throw new ValidationError('status', '這筆訂單正在退款，請稍候')
  assertRefundable(order, cups, now)

  const amount = refundAmount(order, cups)
  let refund
  let saved
  inFlight.add(orderId)
  try {
    const refundId = await requestRefund(gateway, order.paymentId, amount)
    refund = { refundId, cups, amount, at: now }
    saved = record(orderId, refund)
  } finally {
    inFlight.delete(orderId)
  }
  await notify(mailer, refundMail(saved, refund))
  return saved
}

async function requestRefund(gateway, paymentId, amount) {
  try {
    const { refundId } = await gateway.refund(paymentId, amount)
    return refundId
  } catch (e) {
    throw new PaymentError('退款失敗，請稍後再試', { cause: e })
  }
}

// 重新讀一次再存：等金流的這段時間，訂單可能已經被改過（例如取餐）。
function record(orderId, refund) {
  const latest = getOrder(orderId)
  const refunded = { ...latest, refunds: [...(latest.refunds ?? []), refund] }
  const allBack = refundedCups(refunded) === refunded.qty
  return store.save({ ...refunded, status: allBack ? STATUS.REFUNDED : STATUS.PART_REFUNDED })
}
