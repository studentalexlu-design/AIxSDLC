/** 金流的替身：介面照 src/payments/gateway.js */
export function fakeGateway({ chargeError, refundError, whileRefunding } = {}) {
  const calls = []
  let refunds = 0
  return {
    calls,
    refundError,
    async charge(amount, orderId) {
      calls.push({ type: 'charge', amount, orderId })
      if (chargeError) throw chargeError
      return { paymentId: `P-${orderId}` }
    },
    async refund(paymentId, amount) {
      calls.push({ type: 'refund', paymentId, amount })
      await whileRefunding?.()
      if (this.refundError) throw this.refundError
      refunds += 1
      return { refundId: `R${refunds}` }
    },
  }
}

export function fakeMailer({ error } = {}) {
  const sent = []
  return {
    sent,
    async send(mail) {
      if (error) throw error
      sent.push(mail)
    },
  }
}
