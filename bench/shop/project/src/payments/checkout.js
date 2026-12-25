import { getOrder, markPaid, STATUS } from '../orders/orderService.js'
import { notify, paidMail } from '../notify/mailer.js'
import { PaymentError, ValidationError } from '../shared/errors.js'

/**
 * 付款：刷卡成功才改狀態。
 * @param {string} id
 * @param {{ gateway: import('./gateway.js').Gateway, mailer: import('../notify/mailer.js').Mailer, now?: Date }} deps
 */
export async function payOrder(id, { gateway, mailer, now = new Date() }) {
  const order = getOrder(id)
  if (order.status !== STATUS.PENDING) throw new ValidationError('status', '只有待付款的訂單可以付款')

  let paymentId
  try {
    ;({ paymentId } = await gateway.charge(order.total, order.id))
  } catch (e) {
    throw new PaymentError('付款失敗，請稍後再試', { cause: e })
  }
  const paid = markPaid(id, paymentId, { now })
  await notify(mailer, paidMail(paid))
  return paid
}
