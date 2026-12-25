import { invoiceLine } from '../invoice/invoice.js'
import { money } from '../shared/fmt.js'

/** @typedef {{ send: (mail: { to: string, subject: string, text: string }) => Promise<void> }} Mailer */

export function paidMail(order) {
  return { to: order.email, subject: `訂單 ${order.id} 付款成功`, text: invoiceLine(order) }
}

export function refundMail(order, refund) {
  return {
    to: order.email,
    subject: `訂單 ${order.id} 退款成功`,
    text: `${order.item} 退 ${refund.cups} 杯　${money(refund.amount)}`,
  }
}

/** 寄信失敗不影響交易：記下來就好，不往外丟。 */
export async function notify(mailer, mail, log = console) {
  try {
    await mailer.send(mail)
  } catch (e) {
    log.warn(`通知信沒寄出去：${mail.subject}（${e.name}）`)
  }
}
